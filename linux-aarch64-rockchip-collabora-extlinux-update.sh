#!/bin/bash
# extlinux.conf maintainer for linux-aarch64-rockchip-collabora (U-Boot distro-boot).
#
# The kernel package keeps its boot assets inside /usr/lib/modules:
#   /usr/lib/modules/<kernver>/vmlinuz    kernel Image
#   /usr/lib/modules/<kernver>/dtbs/      DTBs of that kernel
# This hook materializes the VERSIONED /boot files pacman cannot own
# (owning them would make an upgrade delete the previous kernel's files
# and break its fallback entry):
#   /boot/Image-<kernver>                          copied from vmlinuz
#   /boot/dtbs/linux-aarch64-rockchip-collabora-<kernver>/   copied from dtbs/
#   /boot/initramfs-<kernver>.img / -fallback.img  written by mkinitcpio
#
# After every install/upgrade/remove of the kernel package this script:
#   - syncs /boot/Image-* and /boot/dtbs/* from the modules dirs that
#     still exist (removed kernels' files are pruned),
#   - rewrites /boot/extlinux/extlinux.conf so entries exist for every
#     kernver whose Image is on disk,
#   - makes the NEWEST kernel the default (DEFAULT + MENU DEFAULT, first),
#   - keeps older kernels selectable as fallback entries,
#   - emits one entry per initramfs flavour (default, and fallback as its
#     own entry when the fallback image exists).
#
# U-Boot semantics this script must respect (verified against
# boot/pxe_utils.c and boot/bootmeth_extlinux.c):
#   - INITRD takes exactly ONE file: parse_sliteral() consumes the whole
#     rest of the line as a single filename, so two space-separated files
#     become one bogus name and the label is skipped. Two initramfs
#     flavours therefore need two LABEL entries, not one INITRD line.
#   - Relative paths resolve against the directory of extlinux.conf
#     (/boot/extlinux/), NOT against the filesystem root, so all paths
#     are emitted ABSOLUTE. The prefix between U-Boot's view and /boot
#     depends on the layout: if /boot is its own filesystem (the usual
#     dedicated boot partition), U-Boot's partition root IS /boot and
#     paths are /Image-...; if /boot is a plain directory on the root
#     filesystem, paths need the /boot prefix. boot_prefix() detects it.
#   - Duplicate TIMEOUT/DEFAULT directives: the LAST one wins (the
#     parser overwrites on every occurrence), and keywords are
#     case-insensitive. Our DEFAULT therefore ends up last (newest
#     kernel boots), and an existing timeout line of any case/spelling
#     is kept rather than duplicated.
#
# Ownership model: every entry this script writes is preceded by the marker
# comment '# linux-aarch64-rockchip-collabora'. On each run the existing conf is
# parsed with a line loop: our marked blocks are dropped and re-emitted from
# /boot's actual contents; foreign LABEL blocks (and any comments directly
# preceding them) are preserved verbatim after ours; header lines (SERIAL,
# TIMEOUT, ...) are kept as-is. DEFAULT lines that point at our labels are
# always dropped (stale or in-block), foreign ones are kept in the header.
#
# The APPEND line is carried over so root=/console= survive upgrades, in
# this priority order:
#   1. the APPEND of our previous DEFAULT block,
#   2. the APPEND of the label the conf's existing 'default' line names
#      (e.g. a hand-written 'Arch' entry: its root= IS this system's root),
#   3. the first foreign APPEND carrying root=,
#   4. failing all that, a 'root=UUID=CHANGE-ME rw' placeholder is written
#      and the user is told to edit it once.
# The FDTOVERLAYS line (e.g. a board-specific NVMe fix overlay) is carried
# over from the same source block, since the kernel package cannot know
# which overlays a board needs.
#
# The script never fails the pacman transaction: it prints what to fix by
# hand and exits 0 on every error path.

set -u

BOOT="${XT_BOOT:-/boot}"
MODDIR="${XT_MODDIR:-/usr/lib/modules}"
EXTLINUX_DIR="${BOOT}/extlinux"
EXTLINUX="${EXTLINUX_DIR}/extlinux.conf"
PKG=linux-aarch64-rockchip-collabora
MARKER="# ${PKG}"
DTB_NAME=rk3588-rock-5b-plus.dtb   # ROCK 5B+ (RK3588)
TIMEOUT_10MS=50                     # extlinux TIMEOUT is 1/10 second: 5s

say() { echo ">>> $*"; }

# --- prefix between U-Boot's view and ${BOOT} ------------------------------
# Absolute paths in extlinux.conf are seen by U-Boot from the root of the
# filesystem it reads. If ${BOOT} is its own mount (dedicated boot
# partition, the common ROCK 5B+ layout), that filesystem root IS ${BOOT}
# and the prefix is empty (/Image-...). If ${BOOT} is a plain directory on
# the root filesystem, U-Boot needs the ${BOOT} prefix (/boot/Image-...).
# XT_BOOT_PREFIX overrides the detection (for tests and unusual setups).
boot_prefix() {
  # ${VAR+x} distinguishes "set to empty" from "unset": an explicit empty
  # override means "boot fs root IS ${BOOT}" (the dedicated-partition
  # layout), so it must not fall through to autodetection.
  if [ "${XT_BOOT_PREFIX+x}" = "x" ]; then
    printf '%s' "${XT_BOOT_PREFIX}"
    return 0
  fi
  if findmnt -n -M "${BOOT}" >/dev/null 2>&1; then
    return 0
  fi
  if awk -v b="${BOOT}" '$2 == b { found = 1 } END { exit !found }' \
      /proc/mounts 2>/dev/null; then
    return 0
  fi
  printf '%s' "${BOOT}"
}

# --- kernvers: module dirs of this package (the source of truth) ----------
# Every /usr/lib/modules/<kernver> whose pkgbase is this package.
package_kernvers() {
  local d
  for d in "${MODDIR}"/*; do
    [ -f "${d}/pkgbase" ] || continue
    [ "$(cat "${d}/pkgbase" 2>/dev/null)" = "${PKG}" ] || continue
    printf '%s\n' "${d##*/}"
  done | sort -V
}

# --- sync /boot from the modules dirs -------------------------------------
sync_boot() {
  local -a kvers
  mapfile -t kvers < <(package_kernvers)
  local k i=0
  for k in "${kvers[@]:-}"; do
    [ -n "$k" ] || continue
    i=$((i+1))
    # Image: copy (never overwrite a different file; refresh content)
    if [ -f "${MODDIR}/${k}/vmlinuz" ]; then
      cp -f "${MODDIR}/${k}/vmlinuz" "${BOOT}/Image-${k}" 2>/dev/null \
        || say "could not write ${BOOT}/Image-${k}"
    fi
    # DTBs: refresh into the versioned dir
    if [ -d "${MODDIR}/${k}/dtbs/rockchip" ]; then
      mkdir -p "${BOOT}/dtbs/${PKG}-${k}" 2>/dev/null
      cp -rf "${MODDIR}/${k}/dtbs/rockchip" \
             "${BOOT}/dtbs/${PKG}-${k}/" 2>/dev/null \
        || say "could not write ${BOOT}/dtbs/${PKG}-${k}"
    fi
  done
  # prune: /boot files of kernvers that no longer have a modules dir (the
  # kernel package was removed). Files of kernels whose modules dir still
  # exists are never pruned here -- a kernver stays bootable as long as
  # its package is installed, so every installed generation has both an
  # entry and its files. (pacman itself removes the modules dir with the
  # package; the /boot files are not package-owned and are cleaned here.)
  local f="" d="" kept="" found=0
  for f in "${BOOT}"/Image-*; do
    [ -f "$f" ] || continue
    # only manage OUR naming scheme (Image-<pkg>-style kernvers), never a
    # foreign Image-rescue a user may have placed
    case "${f##*/}" in Image-*aarch64-rockchip*) ;; *) continue ;; esac
    found=0
    for kept in "${kvers[@]:-}"; do
      [ -n "$kept" ] || continue
      [ "$f" = "${BOOT}/Image-${kept}" ] && found=1
    done
    [ "$found" = "0" ] && rm -f "$f"
  done
  for d in "${BOOT}"/dtbs/"${PKG}"-*; do
    [ -d "$d" ] || continue
    found=0
    for kept in "${kvers[@]:-}"; do
      [ -n "$kept" ] || continue
      [ "$d" = "${BOOT}/dtbs/${PKG}-${kept}" ] && found=1
    done
    [ "$found" = "0" ] && rm -rf "$d"
  done
  # initramfs images of pruned generations (mkinitcpio does not track them)
  local base="" k2=""
  for f in "${BOOT}"/initramfs-*.img; do
    [ -f "$f" ] || continue
    # only manage OUR naming scheme, never a foreign initramfs-rescue.img
    case "${f##*/}" in initramfs-*aarch64-rockchip*.img) ;; *) continue ;; esac
    # strip known suffixes to get the kernver
    base="${f##*/initramfs-}"; k2="${base%.img}"; k2="${k2%-fallback}"
    found=0
    for kept in "${kvers[@]:-}"; do
      [ -n "$kept" ] || continue
      [ "$k2" = "$kept" ] && found=1
    done
    [ "$found" = "0" ] && rm -f "$f"
  done
}

have_initramfs() { [ -f "${BOOT}/initramfs-${1}.img" ]; }
have_fallback()  { [ -f "${BOOT}/initramfs-${1}-fallback.img" ]; }

# FDT path (relative to ${BOOT}) for a kernver, or "".
dtb_for() {
  local kver="$1"
  if [ -d "${BOOT}/dtbs/${PKG}-${kver}/rockchip" ]; then
    printf 'dtbs/%s-%s/rockchip/%s\n' "$PKG" "$kver" "$DTB_NAME"
  elif [ -d "${BOOT}/dtbs/${PKG}/rockchip" ]; then
    # legacy layout of the pre-versioned packages (pkgrel<=3)
    printf 'dtbs/%s/rockchip/%s\n' "$PKG" "$DTB_NAME"
  fi
}

# kernvers with a boot Image on disk, newest first. Only OUR naming
# scheme (Image-<kernver ending in -aarch64-rockchip>); a foreign
# Image-rescue never shows up here.
kernel_versions() {
  local f
  for f in "${BOOT}"/Image-*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in Image-*aarch64-rockchip*) ;; *) continue ;; esac
    printf '%s\n' "${f##*/Image-}"
  done | sort -rV
}

# One extlinux entry block for a kernver.
# $1 kernver, $2 'default'|'', $3 APPEND line, $4 FDTOVERLAYS line ('' ok),
# $5 entry suffix ('' or '-fallback'), $6 menu-label suffix.
# Paths are absolute, prefixed with ${PFX} (see boot_prefix): U-Boot
# resolves relative paths against extlinux.conf's own directory, not the
# filesystem root, so bare relative names would never resolve.
# The INITRD line carries exactly ONE file (U-Boot's parse_sliteral takes
# the whole rest of the line as a single filename): the fallback image
# gets its own entry via $5='-fallback'.
entry_text() {
  local kver="$1" is_default="$2" append_line="$3" overlays="$4" suffix="$5" tag="$6"
  local dtb="" initrd=""
  dtb="$(dtb_for "$kver")"
  if [ -n "$suffix" ]; then
    initrd="initramfs-${kver}${suffix}.img"
  else
    initrd="initramfs-${kver}.img"
  fi
  {
    printf '%s\n' "${MARKER}"
    [ "$is_default" = "default" ] && printf 'DEFAULT %s-%s\n' "$PKG" "$kver"
    printf 'LABEL %s-%s%s\n' "$PKG" "$kver" "$suffix"
    printf '    MENU LABEL Linux %s%s (%s)\n' "$kver" "$tag" "$PKG"
    [ "$is_default" = "default" ] && printf '    MENU DEFAULT\n'
    printf '    LINUX %s/Image-%s\n' "$PFX" "$kver"
    [ -n "$dtb" ] && printf '    FDT %s/%s\n' "$PFX" "$dtb"
    [ -f "${BOOT}/${initrd}" ] && printf '    INITRD %s/%s\n' "$PFX" "$initrd"
    [ -n "$overlays" ] && printf '    FDTOVERLAYS %s\n' "$overlays"
    printf '    APPEND %s\n' "$append_line"
  }
}

# --- parse the existing conf ---------------------------------------------
# Sets: HEADER (lines before the first entry), FOREIGN (foreign blocks,
# each with its directly preceding comment/DEFAULT lines, verbatim),
# PREV_APPEND / PREV_OVERLAYS (APPEND / FDTOVERLAYS of our previous
# default block, else empty).
parse_conf() {
  HEADER=""; FOREIGN=""; PREV_APPEND=""; PREV_OVERLAYS=""
  local line blk="" pre="" inblk=0 blk_ours=0 ours_next=0 seenblk=0

  close_block() {
    [ -z "$blk" ] && return 0
    if [ "$blk_ours" = "1" ]; then
      # remember APPEND (and overlays) of our previous DEFAULT block
      if printf '%s\n' "$blk" | grep -q '^DEFAULT ' && \
         printf '%s\n' "$blk" | grep -q '^    APPEND '; then
        PREV_APPEND="$(printf '%s\n' "$blk" | sed -n 's/^    APPEND //p' | head -1)"
        PREV_OVERLAYS="$(printf '%s\n' "$blk" | sed -n 's/^    FDTOVERLAYS //p' | head -1)"
      fi
    else
      FOREIGN+="${blk}"
    fi
    blk=""; inblk=0; blk_ours=0
  }

  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$line" = "${MARKER}" ]; then
      close_block
      ours_next=1
      continue
    fi
    case "$line" in
      "DEFAULT ${PKG}-"*)
        # a DEFAULT line pointing at one of our labels: attach it to the
        # block it precedes (its APPEND tells us what to carry over)
        if [ "$inblk" = "1" ]; then
          blk+="$line"$'\n'
        else
          close_block
          pre+="$line"$'\n'
        fi
        continue
        ;;
      LABEL\ *)
        close_block
        seenblk=1
        blk_ours=$ours_next; ours_next=0
        blk="${pre}${line}"$'\n'
        pre=""
        inblk=1
        continue
        ;;
    esac
    if [ "$inblk" = "1" ]; then
      case "$line" in
        [[:space:]]*)
          blk+="$line"$'\n'
          continue
          ;;
        *)
          # non-indented line while in a block: closes it, then the line
          # itself is handled below as a global line
          close_block
          ;;
      esac
    fi
    # global line (not inside a block)
    if [ "$seenblk" = "0" ]; then
      HEADER+="$line"$'\n'
    else
      # between blocks: attach to the next block (comments, foreign
      # DEFAULTs, blank lines) so they survive with it
      pre+="$line"$'\n'
    fi
  done < "$EXTLINUX"
  close_block
  [ -n "$pre" ] && FOREIGN+="$pre"
}

# --- foreign carry-over ----------------------------------------------------
# When we have no previous marked APPEND (first run on this conf), take
# APPEND (and FDTOVERLAYS) from the foreign entries, in priority order:
# the label named by the conf's existing 'default' line (any case), else
# the first label whose APPEND carries root=. Prints two lines:
# the chosen APPEND and the chosen FDTOVERLAYS (either may be empty).
carry_foreign() {
  awk '
    {
      line = $0; lower = tolower(line)
    }
    lower ~ /^default[ \t]/ { want = tolower($2) }
    lower ~ /^label[ \t]/   { cur = tolower($2) }
    lower ~ /^[ \t]*append[ \t]/ && cur != "" {
      match(lower, /^[ \t]*append[ \t]+/)
      app[cur] = substr(line, RSTART + RLENGTH)
      if (!(cur in seen)) { order[++n] = cur; seen[cur] = 1 }
    }
    lower ~ /^[ \t]*fdtoverlays[ \t]/ && cur != "" {
      match(lower, /^[ \t]*fdtoverlays[ \t]+/)
      ovl[cur] = substr(line, RSTART + RLENGTH)
    }
    END {
      if (want && (want in app)) {
        print app[want]
        print (want in ovl) ? ovl[want] : ""
        exit
      }
      for (i = 1; i <= n; i++) {
        k = order[i]
        if (app[k] ~ /root=/) {
          print app[k]
          print (k in ovl) ? ovl[k] : ""
          exit
        }
      }
      print ""
      print ""
    }
  ' "$EXTLINUX" 2>/dev/null
}

# --- main -----------------------------------------------------------------
main() {
  # 1) sync /boot boot files from the modules dirs (the source of truth)
  sync_boot

  if [ ! -f "$EXTLINUX" ]; then
    mkdir -p "$EXTLINUX_DIR" 2>/dev/null || {
      say "cannot create ${EXTLINUX_DIR}; write extlinux.conf by hand."
      return 0
    }
    printf 'SERIAL 0 115200\nTIMEOUT %d\n' "$TIMEOUT_10MS" > "$EXTLINUX"
  fi

  parse_conf

  local append_line="${PREV_APPEND}" overlays="${PREV_OVERLAYS}"
  if [ -z "$append_line" ]; then
    local carried=""
    carried="$(carry_foreign)"
    append_line="$(sed -n '1p' <<<"${carried}")"
    overlays="${overlays:-$(sed -n '2p' <<<"${carried}")}"
  fi
  if [ -z "$append_line" ]; then
    say "No previous APPEND line found; writing a placeholder."
    say "EDIT ${EXTLINUX}: set your real root= (and console=) in the APPEND line, once."
    append_line='root=UUID=CHANGE-ME rw'
  fi
  if [ -n "$overlays" ]; then
    say "carrying FDTOVERLAYS over: ${overlays}"
  fi

  local -a kvers
  mapfile -t kvers < <(kernel_versions)

  # absolute-path prefix for every file this script references
  PFX="$(boot_prefix)"

  local tmp="${EXTLINUX}.new"
  {
    # header (or a minimal one if the file had none). When we write our
    # own DEFAULT below, a foreign DEFAULT in the header would be dead
    # weight at best (U-Boot takes the last one, ours) and misleading to
    # a human reading the conf: pipe it through sed to drop such lines.
    # With no kernel entries of ours, the foreign default is kept so the
    # machine still boots something. (Piping, not $(...), preserves the
    # trailing newline exactly.)
    if [ -n "${HEADER}" ]; then
      if [ "${#kvers[@]}" -gt 0 ]; then
        printf '%s' "${HEADER}" \
          | sed -E '/^[[:space:]]*(default|DEFAULT)[[:space:]]/d'
      else
        printf '%s' "${HEADER}"
      fi
    else
      printf 'SERIAL 0 115200\nTIMEOUT %d\n' "$TIMEOUT_10MS"
    fi
    # keep an existing timeout line of any case/spelling (U-Boot takes the
    # LAST timeout directive, so adding a second one would just override
    # the user's choice); add ours only when none is present
    grep -qi '^[[:space:]]*timeout[[:space:]]' <<<"${HEADER}" \
      || printf 'TIMEOUT %d\n' "$TIMEOUT_10MS"
    # our entries, newest first, newest is the default; one extra entry
    # per kernel for the fallback initramfs when it exists
    local kver i=0
    for kver in "${kvers[@]:-}"; do
      [ -n "$kver" ] || continue
      i=$((i+1))
      if [ "$i" -eq 1 ]; then
        entry_text "$kver" default "$append_line" "$overlays" "" ""
      else
        entry_text "$kver" "" "$append_line" "$overlays" "" ""
      fi
      if have_fallback "$kver"; then
        entry_text "$kver" "" "$append_line" "$overlays" \
          "-fallback" " (fallback initramfs)"
      fi
    done
    # foreign blocks, verbatim
    [ -n "${FOREIGN}" ] && printf '%s' "${FOREIGN}"
    true
  } > "$tmp" || { say "could not write ${tmp}"; return 0; }

  if ! mv "$tmp" "$EXTLINUX"; then
    say "could not rewrite ${EXTLINUX}; new entries are in ${tmp}"
    return 0
  fi

  if [ "${#kvers[@]}" -eq 0 ]; then
    say "extlinux.conf now has no ${PKG} entry: no Image-* remains on /boot."
    say "If you removed this kernel on purpose, install another kernel or"
    say "boot media before rebooting."
  else
    say "extlinux.conf updated: default is Linux ${kvers[0]} (${#kvers[@]} kernel entries)."
  fi
  case "$append_line" in
    *CHANGE-ME*)
      say "APPEND placeholder in effect -- set your real root= in ${EXTLINUX} now." ;;
  esac
  return 0
}

PFX=""
main "$@"
exit 0
