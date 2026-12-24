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
#   - rewrites /boot/extlinux/extlinux.conf so one entry exists for every
#     kernver whose Image is on disk,
#   - makes the NEWEST kernel the default (DEFAULT + MENU DEFAULT, first),
#   - keeps older kernels selectable as fallback entries.
# Each entry's FDT path is that kernel's versioned dtbs dir, so kernel and
# device tree always come from the same build.
#
# Ownership model: every entry this script writes is preceded by the marker
# comment '# linux-aarch64-rockchip-collabora'. On each run the existing conf is
# parsed with a line loop: our marked blocks are dropped and re-emitted from
# /boot's actual contents; foreign LABEL blocks (and any comments directly
# preceding them) are preserved verbatim after ours; header lines (SERIAL,
# TIMEOUT, ...) are kept as-is. DEFAULT lines that point at our labels are
# always dropped (stale or in-block), foreign ones are kept in the header.
#
# The APPEND line is carried over from the previous default entry (root=,
# console=, ...). On the very first run it is taken from any existing entry
# carrying root=; failing that a 'root=UUID=CHANGE-ME rw' placeholder is
# written and the user is told to edit it once.
#
# The script never fails the pacman transaction: it prints what to fix by
# hand and exits 0 on every error path.

set -u

BOOT=/boot
MODDIR=/usr/lib/modules
EXTLINUX_DIR="${BOOT}/extlinux"
EXTLINUX="${EXTLINUX_DIR}/extlinux.conf"
PKG=linux-aarch64-rockchip-collabora
MARKER="# ${PKG}"
DTB_NAME=rk3588-rock-5b-plus.dtb   # ROCK 5B+ (RK3588)
TIMEOUT_10MS=50                     # extlinux TIMEOUT is 1/10 second: 5s

say() { echo ">>> $*"; }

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

# FDT path (relative to the boot partition root) for a kernver, or "".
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
# $1 kernver, $2 'default'|'', $3 APPEND line.
entry_text() {
  local kver="$1" is_default="$2" append_line="$3"
  local dtb="" initrd=""
  dtb="$(dtb_for "$kver")"
  if have_fallback "$kver"; then
    initrd="initramfs-${kver}-fallback.img initramfs-${kver}.img"
  elif have_initramfs "$kver"; then
    initrd="initramfs-${kver}.img"
  fi
  {
    printf '%s\n' "${MARKER}"
    [ "$is_default" = "default" ] && printf 'DEFAULT %s-%s\n' "$PKG" "$kver"
    printf 'LABEL %s-%s\n' "$PKG" "$kver"
    printf '    MENU LABEL Linux %s (%s)\n' "$kver" "$PKG"
    [ "$is_default" = "default" ] && printf '    MENU DEFAULT\n'
    printf '    LINUX Image-%s\n' "$kver"
    [ -n "$dtb" ] && printf '    FDT %s\n' "$dtb"
    [ -n "$initrd" ] && printf '    INITRD %s\n' "$initrd"
    printf '    APPEND %s\n' "$append_line"
  }
}

# --- parse the existing conf ---------------------------------------------
# Sets: HEADER (lines before the first entry), FOREIGN (foreign blocks,
# each with its directly preceding comment/DEFAULT lines, verbatim),
# PREV_APPEND (APPEND of our previous default block, else of any of OUR
# blocks carrying an APPEND, else "").
parse_conf() {
  HEADER=""; FOREIGN=""; PREV_APPEND=""
  local line blk="" pre="" inblk=0 blk_ours=0 ours_next=0 seenblk=0

  close_block() {
    [ -z "$blk" ] && return 0
    if [ "$blk_ours" = "1" ]; then
      # remember the APPEND of our previous DEFAULT block
      if printf '%s\n' "$blk" | grep -q '^DEFAULT ' && \
         printf '%s\n' "$blk" | grep -q '^    APPEND '; then
        PREV_APPEND="$(printf '%s\n' "$blk" | sed -n 's/^    APPEND //p' | head -1)"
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
  # fallback: any APPEND from OUR blocks (a foreign rescue entry's root=
  # is not this system's root)
  if [ -z "$PREV_APPEND" ]; then
    PREV_APPEND="$(awk -v marker="${MARKER}" '
      BEGIN { ours = 0 }
      $0 == marker { ours = 1; next }
      /^LABEL / { ours = 0; next }
      ours && /^ *APPEND / { sub(/^ *APPEND /, ""); print; exit }
    ' "$EXTLINUX" 2>/dev/null || true)"
  fi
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

  local append_line="${PREV_APPEND}"
  if [ -z "$append_line" ]; then
    say "No previous APPEND line found; writing a placeholder."
    say "EDIT ${EXTLINUX}: set your real root= (and console=) in the APPEND line, once."
    append_line='root=UUID=CHANGE-ME rw'
  fi

  local -a kvers
  mapfile -t kvers < <(kernel_versions)

  local tmp="${EXTLINUX}.new"
  {
    # header (or a minimal one if the file had none)
    if [ -n "${HEADER}" ]; then
      printf '%s' "${HEADER}"
    else
      printf 'SERIAL 0 115200\nTIMEOUT %d\n' "$TIMEOUT_10MS"
    fi
    grep -q '^TIMEOUT ' <<<"${HEADER}" || printf 'TIMEOUT %d\n' "$TIMEOUT_10MS"
    # our entries, newest first, newest is the default
    local kver i=0
    for kver in "${kvers[@]:-}"; do
      [ -n "$kver" ] || continue
      i=$((i+1))
      if [ "$i" -eq 1 ]; then
        entry_text "$kver" default "$append_line"
      else
        entry_text "$kver" "" "$append_line"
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

main "$@"
exit 0
