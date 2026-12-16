# Maintainer: Thomas <you@example.com>
# Contributor: 7Ji <pugokughin@gmail.com> (for the original PKGBUILD)
#
# Arch Linux ARM (aarch64) kernel for the Radxa ROCK 5B+ (RK3588).
# Built from the Collabora hardware-enablement tree
# (https://gitlab.collabora.com/hardware-enablement/rockchip-3588/linux.git)
# with an 18-patch rocket NPU stack, and packaged so the U-Boot
# distro-boot (extlinux) entries follow kernel updates automatically
# (see the 98-* boot-entry hook below).

_desc="collabora rockchip-release kernel (7.3) for Rockchip rk3588 with rocket NPU patches"

pkgbase=linux-aarch64-rockchip
pkgname=(
  "${pkgbase}"
  "${pkgbase}-headers"
)

# --- USER CONFIGURATION: START ---
# Release track: collabora's rockchip-release branch, pinned to its 7.3
# state (the branch tip as of 2026-11-21).
_commit='b43675945779c33b0fc93645152e62735774f3c2' # 7.3 collabora (rockchip-release tip)

_gittag='v7.3'
url="https://gitlab.collabora.com/hardware-enablement/rockchip-3588/linux.git"
# --- USER CONFIGURATION: END ---

_pkgver_sanitized=$(echo "${_gittag}" | sed -e 's/^v//' -e 's/-rc/rc/')
pkgver=${_pkgver_sanitized}.${_commit::7}

pkgrel=6
arch=('aarch64')
license=('GPL2')
# pahole is the current Arch/ALARM package name (renamed from 'dwarves');
# rust + rust-bindgen + rust-src are needed because the config sets
# CONFIG_RUST=y: ALARM splits the Rust standard-library sources into the
# separate 'rust-src' package, and without them scripts/rust_is_available.sh
# fails, which makes olddefconfig silently drop CONFIG_RUST (the pkgrel=1
# packages shipped no Rust artifacts at all because of exactly that).
makedepends=('git' 'kmod' 'bc' 'dtc' 'uboot-tools' 'pahole' 'python' 'rust' 'rust-bindgen' 'rust-src')
backup=("etc/mkinitcpio.d/${pkgbase}.preset")
options=(!strip)

_srcname="linux"

# Rocket NPU stack for the RK3588: 18 patches, ALL carried locally in
# the repository root, next to this PKGBUILD (flat: makepkg resolves a
# local source() entry by BASENAME in the PKGBUILD's directory only --
# 'patches/081-...patch' is staged as '081-...patch', so a patches/
# subdirectory would break source retrieval with "was not found in the
# build directory"), and applied in ascending slot order (081..098) in
# prepare().
#
#  - 081-089: Igor Paunovic's DVFS series "[PATCH v2 00/11] accel/rocket:
#    DVFS for the RK3588 NPU" (dri-devel, 2026-09-22), minus 01/11 and
#    03/11 which kernel 7.3 already carries. These apply to this tree as
#    posted, but there is no URL makepkg could fetch them from:
#    lore.kernel.org answers curl/makepkg with 403 and patchwork with an
#    anti-bot challenge page, so they are carried on disk.
#  - 090, 091, 092, 094, 095, 098 (local, adapted): gregordinary patches
#    rebased onto the DVFS series.
#  - 093, 096, 097 (local, regenerated): the three patches the old
#    PKGBUILD downloaded at build time from
#    raw.githubusercontent.com/gregordinary/patches/main/rocket/. Those
#    files carry blob hashes from gregordinary's own tree -- a tree this
#    stack does NOT produce: with 090/091/092 having rewritten
#    rocket_drv.c / rocket_job.c, 'git am --3way' could not build its
#    fake ancestor (the preimage blobs are absent) and the direct
#    context apply then also failed on the target machine, e.g. the
#    "error: sha1 information is lacking or useless (rocket_drv.c) /
#    error: could not build fake ancestor" abort in prepare() on
#    2026-12-16. They have been re-applied by context onto this stack's
#    own 12-patch base and re-emitted with 'git format-patch', so every
#    'index' line now references a blob this series itself produces and
#    'git am --3way' resolves every patch exactly (verified end-to-end:
#    18/18 strict 'git apply --check', the resulting tree bit-identical
#    to the series' intended result). Carrying them locally also stops
#    upstream rewriting the series under this pin: the sha256 the old
#    PKGBUILD pinned for irq-sync no longer matched upstream's main
#    branch even at pin time (mixed eras), and his 7.3.8-era revision
#    renames the driver's domain state and would not match at all.
#
# Slot map (what touches which file, in order):
#   081-089  DVFS series (devicetree position numbering, core slots,
#            clocks-by-name, DT bindings, OPP table, boot-rate restore,
#            devfreq, devfreq cooling, passive thermal trips)
#   090      keep IOMMU domain attached across jobs
#   091      fix BO IOVA-allocator use-after-free
#   092      extensible submit uAPI structs
#   093      per-job batched submit (DRM_ROCKET_JOB_BATCHED, iface 1.1)
#   094      reset the NPU before detaching its IOMMU domain
#   095      IRQ handler under job_lock
#   096      wait for a running IRQ handler before resetting
#   097      retire pooling jobs on the PPU completion (iface 1.3)
#   098      let a core suspend after a reset
source=(
  "${_srcname}::git+${url}#commit=${_commit}"
  'config'
  "${pkgbase}.install"
  # Boot safety: pacman hook + guard script (README, "Boot safety").
  "99-${pkgbase}-bcachefs-dkms-guard.hook"
  "${pkgbase}-bcachefs-dkms-guard.sh"
  # extlinux boot-entry maintenance (README, "Boot entries").
  "98-${pkgbase}-extlinux.hook"
  "${pkgbase}-extlinux-update.sh"
  '081-rocket-dvfs-number-cores-by-devicetree-position.patch'
  '082-rocket-dvfs-keep-core-slots-stable-across-unbind.patch'
  '083-rocket-dvfs-request-the-core-clocks-by-name.patch'
  '084-rocket-dvfs-bindings-allow-dvfs-and-thermal.patch'
  '085-rocket-dvfs-dts-add-an-opp-table-for-the-npu.patch'
  '086-rocket-dvfs-restore-the-npu-clock-boot-rate.patch'
  '087-rocket-dvfs-add-devfreq-support.patch'
  '088-rocket-dvfs-register-a-devfreq-cooling-device.patch'
  '089-rocket-dvfs-dts-add-passive-cooling.patch'
  '090-rocket-drv-iommu-keepattach.patch'
  '091-rocket-drv-fix-bo-mm-uaf.patch'
  '092-rocket-drv-uapi-extensible-structs.patch'
  '093-rocket-drv-batched-submit.patch'
  '094-rocket-drv-reset-before-iommu-detach.patch'
  '095-rocket-drv-irq-under-job-lock.patch'
  '096-rocket-drv-irq-sync-before-reset.patch'
  '097-rocket-drv-ppu-completion.patch'
  '098-rocket-drv-suspend-after-reset.patch'
)

# sha256sums now covers every build input makepkg stages into srcdir:
# the kernel source is pinned by #commit= (SKIP, as before), everything
# else -- config, install/hook/guard scripts and ALL 18 patches -- is
# pinned to the verified content. The carried patches used to live
# outside makepkg's knowledge (verified ad hoc in prepare()); listing
# them as sources means 'makepkg --verifysource' alone catches a
# corrupted or swapped patch before any build time is spent, and the
# per-patch verification loop in prepare() is no longer needed.
sha256sums=('SKIP'
            '793121219855e49d310ddf54300ebdb6a927034b6b9a211069ae03512f503692' # config
            '3cb03874a3963355cd68ce3fe451bde5e9ee9052669eb0ee957fc5e6973eb448' # ${pkgbase}.install
            '30720425413e90225aacb2c44752f070e3d557832912505e3f2f2961d02e7abc' # 99-...-bcachefs-dkms-guard.hook
            '3495c60597092d586015e949ca63be83752129a470a9b8da472187ba145367ec' # bcachefs-dkms-guard.sh
            '00a3104597e30887a8c5797414a9ff356b4b2ec097f7995d212d0807917c753f' # 98-...-extlinux.hook
            'bb7f93ca6d28728d91d174e6cf6d943abbbf6b70195beba2172de1d3e76c6896' # extlinux-update.sh
            '7fbdeec39b16f73b635141f448090959f8efa5ebd2473be4b49555fffbdbc7b7' # 081
            '4adc1be4f7f9d4bc8f56f1a270691732317fddb22517469df5e171086ea9b13d' # 082
            'c3157c8afd01671e7ed241519d3b30c369f342e12b0237c64064868963d3dea6' # 083
            '93f186153a88609116cf02b73e3f6555adc2e130d15078d0b8bebb7af2829a7c' # 084
            'c81c9038a6d9aad1301b25fe1924008db7d9449054312c87e5758b552a69e8e9' # 085
            'aae0fcfef6e7b7a4fe30344daee5a3de4e855a4759ba3370c6d2bf7ce7c7015d' # 086
            '0b3a7b5e8396d3dd5cb27aa6096cdedc5ea5cbe577a9b02f0b33eb6d39260583' # 087
            'a17a99af78a7ae00bf99cd00a2e61ad13370e5ea62df25bdc5c1cdf112f7ad6c' # 088
            'd8eab548bade5317d23cc17a6778c2990c4417c80fbd86b6fa042b90c4a328d9' # 089
            '1325fedadc75af79efa5a63d5a87f74a90f663f424ab3c8cc8ef24689074517d' # 090
            'a1c056110ecd67604ba5fc4a0e0b260a374f30ddeaaeee87a008cc1473415424' # 091
            '8d57ad4873f7783e6f8505a6f61dbb4093984420dbe8bad960b08715bf9c196c' # 092
            '9631c53654d64d24deaf36d88aebafc9fa0316607c315272d3af0ac128165fbd' # 093 (regenerated)
            '4a5f59e13a80ba587b5555c90bbefbd110c9b0b5efd40f1375a60e33eb8a8645' # 094
            'bdec11000dd9b1e76e25fe1ac8206cfc2d163da5cfd93bdca7191f922eaa0dde' # 095
            'd92e2ba3b39b530ac45df43fce96f42e767da2d36d193b90e5b331809e365cbc' # 096 (regenerated)
            'b08a6e2d108181a520313ef6c43a199152e9c439c4740d6ed03b3216cf69f7d2' # 097 (regenerated)
            '69c621cf678f5e6abe6ed7a73b31540bc0fe669efc2e381fdc838766c0af8b8b') # 098

prepare() {
  cd "${srcdir}/${_srcname}"

  # NOTE: .scmversion is dead (setlocalversion no longer reads it), so
  # nothing is needed to keep '+' out of the release string: the tree stays
  # clean because git am commits the patches, and the '-g<sha>' suffix is
  # governed by CONFIG_LOCALVERSION_AUTO in the config.

  # --- APPLY ROCKET PATCHES (mbox) ---
  # Ascending slot order: 081..098. Every patch is a local file, pinned by
  # sha256sums above, and each 'index' line references a blob the series
  # itself produces (the three regenerated slots included), so
  # 'git am --3way' resolves every patch exactly.
  local _rocket_patches=(
    '081-rocket-dvfs-number-cores-by-devicetree-position.patch'
    '082-rocket-dvfs-keep-core-slots-stable-across-unbind.patch'
    '083-rocket-dvfs-request-the-core-clocks-by-name.patch'
    '084-rocket-dvfs-bindings-allow-dvfs-and-thermal.patch'
    '085-rocket-dvfs-dts-add-an-opp-table-for-the-npu.patch'
    '086-rocket-dvfs-restore-the-npu-clock-boot-rate.patch'
    '087-rocket-dvfs-add-devfreq-support.patch'
    '088-rocket-dvfs-register-a-devfreq-cooling-device.patch'
    '089-rocket-dvfs-dts-add-passive-cooling.patch'
    '090-rocket-drv-iommu-keepattach.patch'
    '091-rocket-drv-fix-bo-mm-uaf.patch'
    '092-rocket-drv-uapi-extensible-structs.patch'
    '093-rocket-drv-batched-submit.patch'
    '094-rocket-drv-reset-before-iommu-detach.patch'
    '095-rocket-drv-irq-under-job-lock.patch'
    '096-rocket-drv-irq-sync-before-reset.patch'
    '097-rocket-drv-ppu-completion.patch'
    '098-rocket-drv-suspend-after-reset.patch'
  )

  echo "Applying rocket NPU patch series (${#_rocket_patches[@]} patches)..."
  local _patch
  for _patch in "${_rocket_patches[@]}"; do
    echo "Applying ${_patch}..."
    git -c user.name='PKGBUILD' -c user.email='pkgbuild@localhost' \
      am --3way "${srcdir}/${_patch}" || {
        echo "ERROR: ${_patch} failed to apply."
        echo "  This series is self-contained: every patch's preimage is"
        echo "  produced by the preceding patches over the pinned commit."
        echo "  If it fails, the tree was NOT at ${_commit} or a patch"
        echo "  file was modified (sha256sums should have caught that)."
        return 1
      }
  done

  # --- SET KERNEL VERSION ---
  echo "-${pkgrel}" >localversion.10-pkgrel
  echo "-${pkgbase#linux-}" >localversion.20-pkgname

  # Prepare the configuration file.
  cp "${srcdir}/config" ./.config
}

build() {
  cd "${srcdir}/${_srcname}"

  # Update the .config file with default values for new options
  # (picks up the rocket driver's PM_DEVFREQ / governor selects).
  make olddefconfig prepare

  # Get the kernel version string
  make -s kernelrelease >version

  unset LDFLAGS
  make ${MAKEFLAGS} DTC_FLAGS="-@" Image modules dtbs
}

_package() {
  pkgdesc="The Linux Kernel and modules - ${_desc}"
  depends=('coreutils' 'initramfs' 'kmod')
  # Per-package install script (NOT on the headers package): cleans the
  # versioned boot files on removal, prints the DKMS checklist on
  # install/upgrade (README, "Boot safety").
  install="${pkgbase}.install"
  optdepends=(
    'uboot-legacy-initrd-hooks: to generate uboot legacy initrd images'
    'linux-firmware: firmware images needed for some devices'
    'wireless-regdb: to set the correct wireless channels of your country'
  )

  cd "${srcdir}/${_srcname}"

  local _kernver
  _kernver="$(<version)"
  local _dir_module="${pkgdir}/usr/lib/modules/${_kernver}"

  make INSTALL_MOD_PATH="${pkgdir}/usr" INSTALL_MOD_STRIP=1 modules_install
  make INSTALL_DTBS_PATH="${_dir_module}/dtbs" dtbs_install

  install -D -m 644 /dev/stdin "${_dir_module}/pkgbase" <<<"${pkgbase}"
  install -Dm644 arch/arm64/boot/Image "${_dir_module}/vmlinuz"
  rm -f "${_dir_module}/"{build,source}

  # DTBs travel inside the modules dir; the 98-...-extlinux hook copies
  # them out to the versioned /boot/dtbs dir. They are NOT package files
  # under /boot: pacman would delete the previous kernel's DTBs on
  # upgrade and break that kernel's fallback entry.
  #
  # VERSIONED /boot layout for U-Boot distro-boot (extlinux):
  #   /boot/Image-<kernver>            written by the extlinux hook
  #   /boot/dtbs/<pkgbase>-<kernver>/  written by the extlinux hook
  #   /boot/initramfs-<kernver>.img    written by mkinitcpio (preset below)
  # The hook materializes Image/DTBs from the modules dir and rewrites
  # /boot/extlinux/extlinux.conf after every transaction, so the entries
  # follow kernel updates automatically and the PREVIOUS kernel's files
  # survive the upgrade (fallback entry stays bootable). Because the
  # /boot files are not package-owned, nothing deletes them behind the
  # hook's back: they are pruned when that kernver's modules dir
  # disappears (kernel removed) and fully removed by the .install
  # pre_remove.

  # mkinitcpio preset for this kernel: versioned output images. ALL_kver
  # is the plain kernver string (the modules dir name), NOT a /boot path:
  # mkinitcpio does not need /boot/Image-<kernver> at build time (the
  # extlinux hook runs after mkinitcpio's own hook anyway).
  install -Dm644 /dev/stdin "${pkgdir}/etc/mkinitcpio.d/${pkgbase}.preset" <<EOF
# mkinitcpio preset for ${pkgbase} (${_kernver}); versioned outputs.
ALL_kver="${_kernver}"
ALL_config="/etc/mkinitcpio.conf"

PRESETS=('default' 'fallback')

default_image="/boot/initramfs-${_kernver}.img"

fallback_image="/boot/initramfs-${_kernver}-fallback.img"
EOF

  # Boot safety: pacman hook + guard script that warn when the bcachefs
  # DKMS module is missing for an installed kernel (README, "Boot safety").
  install -Dm644 "${srcdir}/99-${pkgbase}-bcachefs-dkms-guard.hook" \
    "${pkgdir}/usr/share/libalpm/hooks/99-${pkgbase}-bcachefs-dkms-guard.hook"
  install -Dm755 "${srcdir}/${pkgbase}-bcachefs-dkms-guard.sh" \
    "${pkgdir}/usr/share/libalpm/scripts/${pkgbase}-bcachefs-dkms-guard.sh"

  # extlinux boot-entry maintenance (U-Boot distro-boot): hook + script.
  install -Dm644 "${srcdir}/98-${pkgbase}-extlinux.hook" \
    "${pkgdir}/usr/share/libalpm/hooks/98-${pkgbase}-extlinux.hook"
  install -Dm755 "${srcdir}/${pkgbase}-extlinux-update.sh" \
    "${pkgdir}/usr/share/libalpm/scripts/${pkgbase}-extlinux-update.sh"
}

_package-headers() {
  pkgdesc="Header files and scripts for building modules for linux kernel - ${_desc}"
  depends=('pahole')

  cd "${srcdir}/${_srcname}"

  local _kernver
  _kernver="$(<version)"
  local _builddir="${pkgdir}/usr/lib/modules/${_kernver}/build"

  echo "Installing build files..."
  install -Dt "${_builddir}" -m644 .config Makefile Module.symvers System.map \
    localversion.* version vmlinux
  install -Dt "${_builddir}/kernel" -m644 kernel/Makefile
  install -Dt "${_builddir}/arch/arm64" -m644 arch/arm64/Makefile
  cp -t "${_builddir}" -a scripts

  echo "Installing headers..."
  cp -t "${_builddir}" -a include
  # The arm64 arch headers MUST land in ${_builddir}/arch/arm64/include:
  # the kernel's LINUXINCLUDE searches <asm/...> via
  # -I$(srctree)/arch/arm64/include, and DKMS module builds (bcachefs)
  # compile against exactly that path. Copying to the bare ${_builddir}
  # instead drops the arch/arm64/ prefix and merges asm/ into
  # ${_builddir}/include (where cp chokes on the include/asm symlink and
  # 'find -L -type l -delete' then removes it), leaving the packaged tree
  # without any asm/ headers: every out-of-tree module build dies with
  # "asm/percpu_types.h: No such file or directory" (observed up to
  # pkgrel 5; see the bcachefs make.log of 2026-12-16). This matches the
  # canonical line in ALARM's core/linux-aarch64 PKGBUILD.
  cp -t "${_builddir}/arch/arm64" -a arch/arm64/include
  install -Dt "${_builddir}/arch/arm64/kernel" -m644 arch/arm64/kernel/asm-offsets.s
  if [ -d rust ]; then
    echo "Installing Rust artifacts (full build dir: libmacros.so,"
    echo "target.json, generated sources, prebuilt crate objects)..."
    cp -t "${_builddir}" -a rust
  fi

  # Add headers for out-of-tree modules
  install -Dt "${_builddir}/drivers/md" -m644 drivers/md/*.h
  install -Dt "${_builddir}/net/mac80211" -m644 net/mac80211/*.h
  # Check if these files exist before installing to prevent failure if they move in future kernels
  for f in drivers/media/i2c/msp3400-driver.h \
           drivers/media/usb/dvb-usb/*.h \
           drivers/media/dvb-frontends/*.h \
           drivers/media/tuners/*.h \
           drivers/iio/common/hid-sensors/*.h; do
    if ls $f >/dev/null 2>&1; then
       install -Dt "${_builddir}/$(dirname $f)" -m644 $f
    fi
  done

  echo "Installing KConfig files..."
  find . -name 'Kconfig*' -exec install -Dm644 {} "${_builddir}/{}" \;

  echo "Cleaning up..."
  # Remove unneeded architectures
  for _arch in "${_builddir}"/arch/*/; do
    [[ ${_arch} = */arm64/ ]] && continue
    rm -r "${_arch}"
  done

  # -f: Documentation/ is only present because the Kconfig find above copied
  # Documentation/Kconfig* into it; guard against a tree without those files.
  rm -rf "${_builddir}/Documentation"
  find -L "${_builddir}" -type l -delete
  # Keep rust/*.o: the prebuilt crate objects (kernel.o, bindings.o, ...)
  # are required for out-of-tree/DKMS Rust module builds.
  find "${_builddir}" -type f -name '*.o' -not -path "${_builddir}/rust/*" -delete

  echo "Stripping build tools..."
  local file
  while read -rd '' file; do
    case "$(file -Sib "$file")" in
      application/x-sharedlib\;*) strip -v ${STRIP_SHARED} "$file" ;;
      application/x-archive\;*) strip -v ${STRIP_STATIC} "$file" ;;
      application/x-executable\;*) strip -v ${STRIP_BINARIES} "$file" ;;
      application/x-pie-executable\;*) strip -v ${STRIP_SHARED} "$file" ;;
    esac
  # Never strip anything under rust/: libmacros.so is a host proc-macro
  # dylib that rustc dlopen()s during (DKMS) module builds -- stripping it
  # can break that.
  done < <(find "${_builddir}" -type f -perm -u+x ! -name vmlinux \
           -not -path "${_builddir}/rust/*" -print0)

  strip -v $STRIP_STATIC "${_builddir}/vmlinux"

  mkdir -p "${pkgdir}/usr/src"
  ln -sr "${_builddir}" "${pkgdir}/usr/src/${pkgbase}"
}

for _p in "${pkgname[@]}"; do
  eval "
    package_${_p}() {
      $(declare -f "_package${_p#$pkgbase}")
      _package${_p#$pkgbase}
    }
  "
done
