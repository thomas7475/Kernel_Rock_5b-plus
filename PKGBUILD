# Maintainer: Thomas <you@example.com>
# Contributor: 7Ji <pugokughin@gmail.com> (for the original PKGBUILD)
#
# Arch Linux ARM (aarch64) kernel for the Radxa ROCK 5B+ (RK3588).
# DEV TRACK: the Collabora rockchip-devel branch (7.4.0 + the v7.5-rc1
# merge window), rebasing the rocket NPU stack onto it. Published from
# -dev tags as pre-releases.

_desc="collabora rockchip-devel kernel (7.5-rc1, dev) for Rockchip rk3588 with rocket NPU patches"

# The dev track uses a SEPARATE package name so it installs in parallel
# with the release kernel (linux-aarch64-rockchip) -- both can be on the
# board at once, each with its own /boot files and hooks.
pkgbase=linux-aarch64-rockchip-collabora
pkgname=(
  "${pkgbase}"
  "${pkgbase}-headers"
)

# --- USER CONFIGURATION: START ---
# Dev track: collabora's rockchip-devel branch, pinned to its tip as of
# 2026-12-24 (7.4.0 plus the v7.5-rc1 merge window: timers, locking,
# irq-msi, io_uring, fbdev and friends are already merged in).
_commit='a24ff000a6b5cdbdc90838a706c23b8f39980743' # 7.5-rc1 window collabora (rockchip-devel tip 2026-12-24)

_gittag='v7.5-rc1'
url="https://gitlab.collabora.com/hardware-enablement/rockchip-3588/linux.git"
# --- USER CONFIGURATION: END ---

_pkgver_sanitized=$(echo "${_gittag}" | sed -e 's/^v//' -e 's/-rc/rc/')
pkgver=${_pkgver_sanitized}.${_commit::7}

pkgrel=1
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

# Rocket NPU stack for the RK3588, 7.5-devel edition: 12 patches, ALL carried
# locally in the repository root, next to this PKGBUILD (flat: makepkg
# resolves a local source() entry by BASENAME in the PKGBUILD's
# directory only), applied in ascending slot order in prepare().
#
# The 7.4 tree absorbed part of the old 18-patch stack upstream (the
# devicetree-position core numbering, the clocks-by-name enum, the
# VM/IOVA-allocator rework that was 091, the IRQ-handler job_lock, the
# irq-sync-before-reset and the reset-path put_autosuspend), so those
# slots are dropped; the rest was rebased onto the 7.4/7.5-devel driver,
# which renamed the per-context IOMMU domain to struct rocket_vm. The
# 7.5-rc1 merge window rebased 092/093 once more (upstream took the
# per-job submit error reporting); every patch carries a note in its
# commit message describing what moved.
#
#  - 082, 084-089: Igor Paunovic's DVFS series "[PATCH v2 00/11]
#    accel/rocket: DVFS for the RK3588 NPU" (dri-devel, 2026-09-22) --
#    core-slot stability (probe takes the first free slot), DT binding
#    allowances, the NPU OPP table, boot-rate restore, devfreq, devfreq
#    cooling, passive thermal trips.
#  - 090, 092, 093, 094, 097 (local, adapted for the VM-era driver):
#    gregordinary patches -- IOMMU keep-attached, extensible submit
#    uAPI structs, per-job batched submit, reset-before-detach, PPU
#    completion for pooling jobs.
#
# Slot map (what touches which file, in order):
#   082      core slots stable across unbind/rebind
#   084      DT bindings allow DVFS and thermal properties
#   085      NPU OPP table (rk3588-opp.dtsi)
#   086      restore the NPU clock boot rate
#   087      devfreq support
#   088      devfreq cooling device
#   089      passive cooling trips (rk3588-base.dtsi)
#   090      keep IOMMU VM attached across jobs
#   092      extensible submit uAPI structs
#   093      per-job batched submit (DRM_ROCKET_JOB_BATCHED, iface 1.1)
#   094      reset the NPU before detaching its IOMMU VM
#   097      retire pooling jobs on the PPU completion (iface 1.3)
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
  # The release-track copies of the hook scripts are NOT shipped here;
  # the collabora-named files above carry the same content with this
  # package name substituted.
  '082-rocket-dvfs-keep-core-slots-stable-across-unbind.patch'
  '084-rocket-dvfs-bindings-allow-dvfs-and-thermal.patch'
  '085-rocket-dvfs-dts-add-an-opp-table-for-the-npu.patch'
  '086-rocket-dvfs-restore-the-npu-clock-boot-rate.patch'
  '087-rocket-dvfs-add-devfreq-support.patch'
  '088-rocket-dvfs-register-a-devfreq-cooling-device.patch'
  '089-rocket-dvfs-dts-add-passive-cooling.patch'
  '090-rocket-drv-iommu-keepattach.patch'
  '092-rocket-drv-uapi-extensible-structs.patch'
  '093-rocket-drv-batched-submit.patch'
  '094-rocket-drv-reset-before-iommu-detach.patch'
  '097-rocket-drv-ppu-completion.patch'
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
            'cb0fc38d92678151a1d9d2b9fce7183497d23116ab6f229b12e83bceacfed85e' # config
            'ca0673c5f62e1c5c0592c1116cea7306086bd6471ab864a7e065db1b0b51e5e6' # ${pkgbase}.install
            '265a8b0a5c2d79b34247dc77a5841102f0b3439051cb2bdfb474923c0ee5c34d' # 99-...-bcachefs-dkms-guard.hook
            '3495c60597092d586015e949ca63be83752129a470a9b8da472187ba145367ec' # bcachefs-dkms-guard.sh
            '80ae53ebf45a20c65800cebe8ecfba0c52d077093fa3a067baae8bcb237906fc' # 98-...-extlinux.hook
            '7cb964d24f04431736e59bf8d7689d72f66ad65b3343afcfa643ff69a86cf2e3' # extlinux-update.sh
            '9748a8920ce53c1079dd757f97128a77c70a93e575891be9c193d57e686afb69' # 082
            '8741dc23602cd5608da628f56f705d35c46e3157bce97296ac050a9d5b143a0e' # 084
            '0963224cbbd4a75f63c83c0d80d02302ada7b8434a526a61a39579cf714aa924' # 085
            '04383ef228bf2154fc8e63ff8f26737791b991d4dc8c9f0d4a57b0c93ff12df3' # 086
            '7a32b1dfac3c2e7d76d4ecbb7814883934344e5fabf1ab660dcc7341cf45de5d' # 087
            'a72a13922f406fc8267f6bb50e5210726444ced348988b912685053041c16484' # 088
            'b3927a8e7efcc795ffa2c423ba5381aad42b763020974f74012b06835fb3334a' # 089
            '959a310b94f2d666cbb03eec275247f79e74970e647306aa47febcb3e9794b74' # 090
            '095cb1afc6d6e3401775587be8e83e489b56dbdfcda04e779a06a490e6694c5e' # 092
            '35922f4a1ff96c2255d769dafee09f47450f528e32db8e13da26580c93d9fc66' # 093
            'b2dbd1b27f6ccb371ce83b8a2aef390ab3ac7fd7f5c91c5cac39558c31a5b5b9' # 094
            '8145f280dc1bb00a0ebd33cec1bab4b9a3bff8430c98880cc71a8afbd7ead29f') # 097


prepare() {
  cd "${srcdir}/${_srcname}"

  # NOTE: .scmversion is dead (setlocalversion no longer reads it), so
  # nothing is needed to keep '+' out of the release string: the tree stays
  # clean because git am commits the patches, and the '-g<sha>' suffix is
  # governed by CONFIG_LOCALVERSION_AUTO in the config.

  # --- APPLY ROCKET PATCHES (mbox) ---
  # Ascending slot order. Every patch is a local file, pinned by
  # sha256sums above; each carries a rebase note in its commit message
  # describing what moved relative to the previous edition. Six slots
  # of the old 18-patch series were absorbed by the 7.4 tree itself
  # (081, 083, 091, 095, 096, 098) and are gone; 092/093 were rebased
  # once more for the 7.5-rc1 merge window.
  local _rocket_patches=(
    '082-rocket-dvfs-keep-core-slots-stable-across-unbind.patch'
    '084-rocket-dvfs-bindings-allow-dvfs-and-thermal.patch'
    '085-rocket-dvfs-dts-add-an-opp-table-for-the-npu.patch'
    '086-rocket-dvfs-restore-the-npu-clock-boot-rate.patch'
    '087-rocket-dvfs-add-devfreq-support.patch'
    '088-rocket-dvfs-register-a-devfreq-cooling-device.patch'
    '089-rocket-dvfs-dts-add-passive-cooling.patch'
    '090-rocket-drv-iommu-keepattach.patch'
    '092-rocket-drv-uapi-extensible-structs.patch'
    '093-rocket-drv-batched-submit.patch'
    '094-rocket-drv-reset-before-iommu-detach.patch'
    '097-rocket-drv-ppu-completion.patch'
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
