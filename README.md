# Kernel Rock 5B+

Arch Linux ARM (aarch64) kernel packages for the **Radxa ROCK 5B+ (RK3588)**, built in two tracks that share one repository, one workflow and one rocket NPU patch stack (Gregory's [rocket series](https://github.com/gregordinary/patches) + Igor Paunović's [DVFS series](https://lore.kernel.org/r/20260922080114.44662-1-royalnet026@gmail.com)):

| track | branch | kernel source | package |
|---|---|---|---|
| **release** | `main` | [Collabora rockchip-**release** tree](https://gitlab.collabora.com/hardware-enablement/rockchip-3588/linux.git), 7.3-based (commit `b436759`) | `linux-aarch64-rockchip` |
| **development** | `dev` | [Collabora **rockchip-v7.4** branch](https://gitlab.collabora.com/hardware-enablement/rockchip-3588/linux.git), 7.4.0-based (commit `35a86880`, branch tip 2026-12-20) | `linux-aarch64-rockchip-collabora` |

Both tracks build from the same Collabora hardware-enablement repository — the release track follows the validated `rockchip-release` line, the development track the current development line — and both carry the rocket NPU patch stack, with the pinning and packaging machinery shared between them.

The dev track's 7.4 series is 12 patches: the 7.4 tree absorbed six slots of the old 18-patch stack upstream (core numbering by devicetree position, clocks-by-name, the VM/IOVA rework, the IRQ-handler job_lock, irq-sync-before-reset, the reset-path `put_autosuspend`), and the remaining twelve were rebased onto the 7.4 driver — every patch carries a "Rebased for 7.4" note describing exactly what moved. The dev package installs in parallel with the release kernel under a separate name (`linux-aarch64-rockchip-collabora`), with its own hooks and boot files.

The kernel is built automatically by GitHub Actions on a free arm64 runner whenever a tag is pushed; the resulting packages are attached to a GitHub Release.

## Packages

| package | contents |
|---|---|
| `linux-aarch64-rockchip` (release track) | `Image` (as `vmlinuz`), all Rockchip DTBs, modules |
| `linux-aarch64-rockchip-headers` | headers for out-of-tree module builds |
| `linux-aarch64-rockchip-collabora` (dev track) | same contents, experimental tree |
| `linux-aarch64-rockchip-collabora-headers` | headers for out-of-tree module builds |

The two package names differ on purpose, so the stable and the development kernel can be installed side by side on one board (they use different `/usr/lib/modules/<kernver>` directories and `/boot/dtbs/<pkgbase>`).

The NPU runs with devfreq at 200 MHz–1 GHz (OPP table + passive cooling included), and the driver carries the keep-attached IOMMU, batched-submit and IRQ/reset-path fixes from the rocket series. See the patch comments in the `PKGBUILD` for the full story.

## Boot safety (pkgrel 3+)

The kernel packages ship two guardrails, added after a 2026-11-22 incident in which a kernel update was installed without the `bcachefs` DKMS module building for it, and the target board could no longer mount its root filesystem on the next reboot:

- `${pkgbase}.install` (attached to the kernel packages only, not the headers) — `pre_remove` deletes the versioned boot files of the kernels being removed (`/boot/Image-<kernver>`, the initramfs images, the versioned `/boot/dtbs/<pkgbase>-<kernver>/` dirs, the mkinitcpio preset), so removing a package no longer leaves orphans behind; `post_install` prints the DKMS checklist for bcachefs-root systems.
- A pacman hook (`99-…-bcachefs-dkms-guard.hook` plus its script, one set per package name) runs after every transaction involving a kernel package of this repository and verifies that the `bcachefs` DKMS module exists for **every installed kernel**, printing a warning with the exact fix commands if one is missing.

If you do not use bcachefs, both guardrails are silent no-ops.

## Boot entries (pkgrel 4+)

The board boots via **U-Boot distro-boot**: U-Boot scans `/boot/extlinux/extlinux.conf` on the boot partition and boots the `DEFAULT` entry. Keeping that file in sync with kernel updates by hand is how boots break, so the kernel package ships a pacman hook (`98-…-extlinux.hook` + `linux-aarch64-rockchip-extlinux-update.sh`) that maintains it after every install, upgrade and removal of the kernel package:

- the package installs its boot assets **inside** `/usr/lib/modules/<kernver>/` (`vmlinuz`, `dtbs/`) — not as package-owned files under `/boot`, which would make an upgrade delete the previous kernel's files and break its fallback entry;
- the hook then materializes the **versioned** `/boot` files: `/boot/Image-<kernver>` and `/boot/dtbs/linux-aarch64-rockchip-<kernver>/`, and writes one extlinux entry per installed kernver: `LINUX Image-<kernver>`, `FDT dtbs/…/rk3588-rock-5b-plus.dtb`, `INITRD initramfs-<kernver>{,-fallback}.img`;
- the **newest** kernel is the `DEFAULT` (and `MENU DEFAULT`) entry; older installed kernels stay as selectable fallbacks, so you can always boot the previous kernel from the U-Boot menu;
- the `APPEND` line (root=, console=…) is **carried over** from the previous entry on every update — set it once after the first install; entries this hook wrote are marked with a `# linux-aarch64-rockchip` comment line, and anything else in the file (your `SERIAL`, a hand-written rescue `LABEL`, foreign kernels) is preserved verbatim;
- when a kernel package is removed, its files are pruned and its entry dropped; entries whose `Image-<kernver>` is gone are never left behind.

The hook runs **after** mkinitcpio's own hook (`90-mkinitcpio-install`), so the initramfs images exist before the entries are written. `TIMEOUT` is set to 5 seconds on first run (U-Boot counts it in 1/10 s).

## Repository layout

```
PKGBUILD                        the package recipe (pin, sources, packaging)
config                          kernel .config (CONFIG_RUST=y, aarch64)
081-…098-*.patch               the 18 patches of the rocket NPU stack, all
                                carried locally in the repo root (DVFS
                                series + gregordinary driver series, see the
                                PKGBUILD comments)
linux-aarch64-rockchip.install  removal cleanup + DKMS checklist (.install)
98-…-extlinux.hook              pacman hook: extlinux entry maintenance
linux-aarch64-rockchip-extlinux-update.sh   its script (see "Boot entries")
99-…-bcachefs-dkms-guard.hook   pacman hook: bcachefs DKMS guard
linux-aarch64-rockchip-bcachefs-dkms-guard.sh   its script
.github/workflows/build-kernel.yml   CI: tag -> arm64 build -> Release
```

All 18 patches are carried in the repository root (next to the PKGBUILD — makepkg resolves local sources by basename in the PKGBUILD's directory, so they cannot live in a subdirectory) and pinned by sha256sums. The three slots the old PKGBUILD downloaded from `github.com/gregordinary/patches` at build time (batched-submit, irq-sync, ppu-completion) are now local, regenerated against this stack's own base: the downloaded files carry blob hashes from gregordinary's *own* tree, which this stack does not produce, so `git am --3way` could not resolve them after 090/091/092 rewrote the driver files (the 2026-12-16 "could not build fake ancestor" abort). See the PKGBUILD's patch-stack comment for the full story.

## How the CI build works

1. A release tag (`v<version>` on `main`) or dev tag (`<version>-dev` on `dev`) is pushed (or the workflow is started manually from the Actions tab).
2. The job runs on GitHub's `ubuntu-24.04-arm` hosted runner (free for public repositories).
3. The official [Arch Linux ARM aarch64 rootfs](http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz) is imported into Docker on the runner — `makepkg` needs an Arch userland, the official `archlinux` images are amd64-only, and this way no third-party container images are involved.
4. `makepkg` applies the rocket patch series (18 patches on `main`, 12 on `dev`), builds the kernel (`-j$(nproc)`) and produces the two packages.
5. On tag builds, the packages plus a `SHA256SUMS` are attached to a GitHub Release for that tag — dev tags as pre-releases, release tags as normal releases.

A full build takes roughly 1–2 hours. Workflow artifacts are kept for 30 days; releases stay until deleted.

## Branches, tags and releases

Two tracks, distinguished by branch and tag suffix:

| track | branch | tag | result |
|---|---|---|---|
| release | `main` | `v<kernel-version>` (e.g. `v7.3.b436759`) | full GitHub Release ("latest") |
| development | `dev` | `v<kernel-version>-dev` (e.g. `v7.4rc3.6a63eca-dev`) | **pre-release** build |

**Dev build:** work on the `dev` branch (its PKGBUILD pins the Collabora rockchip-**devel** tree), then:

```sh
git checkout dev
# ... edit PKGBUILD _commit/_gittag if bumping the development kernel ...
git add -A && git commit -m "kernel 7.4-rc3 at <commit>"
git tag v7.4rc3.<shortsha>-dev
git push origin dev --tags
```

**Release build:** the `main` PKGBUILD follows the Collabora rockchip-**release** tree. When Collabora publishes a new release state (e.g. a 7.4-based `rockchip-release`), change `_commit` (and `_gittag`) on `main`, commit, and tag:

```sh
git checkout main
# edit PKGBUILD: _commit='<new rockchip-release sha>' / _gittag='v7.4'
git add PKGBUILD && git commit -m "kernel 7.4 at <commit>"
git tag v7.4.<shortsha>
git push origin main --tags
```

The two PKGBUILDs intentionally differ (release line vs. devel line), so promotion from dev to release is a **version bump on `main`**, not a branch merge: a development kernel reaches the release track when Collabora ships the corresponding `rockchip-release` state to pin. If you cherry-pick from `dev` to `main`, expect conflicts in the PKGBUILD's user-configuration block and keep main's release-tree pin.

**What to edit when bumping the kernel version:**
- release track (`main`): `_commit` (exact rockchip-release tree commit) and `_gittag` (the mainline version it is based on, e.g. `v7.3`);
- dev track (`dev`): `_commit` (exact rockchip-devel tree commit) and `_gittag` (e.g. `v7.5-rc1`), plus the patch series if the new tree needs different patches.

The git source checksum is `SKIP` (the `#commit=` pin already fixes the exact tree). If you want pacman-grade content pinning for the kernel source too, run `updpkgsums` after changing `_commit` — but note it downloads the whole kernel history to compute the hash.

## Building locally

On any aarch64 Arch userland (e.g. Arch Linux ARM):

```sh
sudo pacman -Syu --needed base-devel git kmod bc dtc uboot-tools pahole python rust rust-src rust-bindgen perl openssl libelf zstd
MAKEFLAGS="-j$(nproc)" makepkg -f
```

`make olddefconfig` in `build()` picks up new Kconfig defaults automatically, so the `config` file only needs manual attention when you want to change options.

**`rust-src` is load-bearing:** ALARM splits the Rust standard-library sources into a separate `rust-src` package. Without it, `scripts/rust_is_available.sh` fails its core-library-source check and `olddefconfig` *silently* drops `CONFIG_RUST=y` — the build stays green but produces no Rust code and a headers package without `libmacros.so`/`target.json`/`rust/*.o`, breaking DKMS builds of Rust modules (exactly what happened to the pkgrel=1 packages). The CI therefore verifies after every build that the headers package contains `rust/libmacros.so` and `CONFIG_RUST=y`.

**`CONFIG_RUST_DEBUG_ASSERTIONS=n` is load-bearing for bcachefs DKMS:** it adds `-Cdebug-assertions=y` to `KBUILD_RUSTFLAGS`, which bcachefs's g2p hard-float kernels (`fs/Makefile.rust`, `bch-hf-flags`) inherit unfiltered — they strip only overflow-checks, target and edition. With it on, a debug-assert panic path survives codegen in `g2p_kernels_hf.o` as an undefined `___rustc::rust_begin_unwind`, and bcachefs's own self-containment check (`nm -u | grep ' (_R|_ZN)'`) fails the whole DKMS build — observed 2026-12-24 with bcachefs 1.40.2 against the pkgrel=6 headers. The Kconfig default is n; the config keeps it n with a comment. Verified empirically with the exact HF flags on rustc 1.97.1 and 1.100.1 (`scripts/hf_repro.sh` pattern): `=y` fails the check, `=n` passes.

**The CI builds the real bcachefs DKMS module against the fresh headers** after every kernel build (`bcachefs-tools` pinned at `v1.40.2` in the workflow): it stages the module with `make install_dkms`, installs the just-built headers package into the build container, and runs `dkms build`. This end-to-end guard would have caught both earlier DKMS breakages (the pkgrel≤5 `asm/` header layout, and the pkgrel=6 debug-assertions flag) before any release shipped.

## Caveats

- The CI build verifies that the packages **compile**; it does not boot-test them. Install on a board you can recover (serial console or removable eMMC/SD).
- The kernel is unsigned; module signing keys are generated per-build if enabled in the config.
- CI runs on GitHub's `ubuntu-24.04-arm` hosted runners — **native aarch64** (image family `ubuntu24-arm64`), asserted at the start of every run. Building Rust modules out of tree additionally needs `rust` on the board itself.
- If a future kernel rejects Arch Linux ARM's `rustc` as too new (the kernel supports a bounded rustc range; 7.3/7.4-rc3 want ≥ 1.85.0 and ALARM currently ships 1.100.0), the build fails at the Rust availability check with a clear message — pin an older rust via rustup in the workflow in that case.

## Licenses and attribution

- The kernel is GPL-2.0 (see `LICENSE`).
- Patches: Gregory's rocket series (GPL-2.0, `github.com/gregordinary/patches`) and Igor Paunović's DVFS series (GPL-2.0, dri-devel).
- `PKGBUILD` structure originally based on 7Ji's `linux-aarch64-rockchip` PKGBUILD.
