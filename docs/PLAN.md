# TekNix plan

Started 2026-12-20, from the RP4 Linux project (`../rp4pro`, `../rp4build`).

## Decisions

- **Base:** Arch Linux ARM, aarch64.
- **Omarchy:** dropped, except
  - its package repo `[omarchy]` (https://pkgs.omarchy.org/edge/$arch), on every board, below `[teknix]`;
  - its Hyprland desktop (the `omarchy` package and its first-time user setup), as one of the desktops
    to choose from on boards with the `desktop` profile.
  Not used: `omarchy update`, its migrations (listed by `teknix-update`, never run automatically), its pacman hooks
  (the -Syu guard is bypassed, the boot-splash hook is masked because it needs mkinitcpio).
- **Names:** `teknix` in lowercase for packages, the repo and commands (`teknix-update`, `linux-teknix-<family>`).
  Tools that belong to one device keep their names and live in its board folder (`rp4-hdmi`, `rp4-kexec`, ...).

## Layers

1. **base/**: package list and system config shared by all boards, and the TekNix packages.
2. **profiles/**: the sessions. A board lists the ones it can run.
   - `handheld`: gamescope + ES-DE (needs a GPU with good Vulkan and 2 GB+ RAM).
   - `handheld-lite`: ES-DE under a light compositor (cage or sway), or RetroArch straight on KMS. For 1 GB boards.
   - `desktop`: Xfce on Wayland (until 20261227: Omarchy's Hyprland, now one of the choices), switched to when docked.
3. **boards/<name>/board.conf**: what makes a device different. Sourced by the builder.
4. **builder/**: one image builder for all boards, generalised from `36-build-card-image.sh`.

## Boot methods

- `android-bootimg` (rp4pro): kernel + initramfs in an Android boot image flashed to boot_b with fastboot; DTB embedded in
  the kernel. Kernel updates through pacman depend on the kexec chainload (`/boot/rp4-kexec.conf`).
- `uboot-extlinux` (Rockchip, Allwinner): U-Boot written to the SD card ahead of the first partition, kernel, DTB and
  initramfs as files in /boot, `extlinux/extlinux.conf`. A kernel package update is just files.

## Kernel families

| Family | Boards | Source |
|---|---|---|
| `mt6893` | rp4pro | our tree (`../rp4build/linux`, branch `rp4-m4u-merge-*`) |
| `rk356x` | rgb30, rgds | mainline; DTs in the tree: rk3566-powkiddy-rgb30, rk3568-anbernic-rg-ds |
| `h700` | rg35xxh, rg35xxsp | mainline; DTs in the tree: sun50i-h700-anbernic-rg35xx-h, -sp |

Our tree (7.4) already carries the four mainline DTs, so one tree could build all families.

## Updates (`teknix-update`)

- Our own signed pacman repo `[teknix]`, placed above `[omarchy]` so our builds win: kernels, the patched gamescope and
  mangohud, ES-DE, configs shipped as packages instead of overlays.
- Steps: snapshot (btrfs, or a backup of changed files on ext4) -> `pacman -Syu` -> board boot step (rp4pro: kexec
  config; U-Boot boards: nothing beyond the files) -> mark the boot as pending; a failed boot falls back.
- Omarchy migrations: listed, and only the ones on an approved list (desktop config) are run.
- Replaces `rp4-update`.
- `[teknix]` is the GitHub release `repo-aarch64` of teknix-packages (`repo.sh`, signed with the key in `keys/`). Images
  trust the key and list the repo when `keys/teknix-packages.asc` exists.
- Since 2027-01-01 pacman updates everything TekNix adds (docs/updates.md), except PortMaster, which updates itself. Left:
  the kernels with their modules, the RP4 Pro's GPU driver, and the snapshot.

## Optional components (`teknix-component`)

- `/usr/share/teknix/components/<id>.conf` (a board's or profile's overlay): name, packages, the components it needs,
  size, a setup and a remove command. teknix-tools' Frontend & desktop page installs and removes them through
  `teknix-component@<id>.service` / `teknix-component-remove@<id>.service` (polkit: user alarm).
- Only the packages a component brought go again on remove; never TekNix's protected ones.
- rp4pro: `fex` (fex-emu-rp4 + `teknix-fex-rootfs`, which makes /opt/fex-rootfs from Arch's x86_64 packages on the
  device, with its own keyring), `proton-ge` (proton-ge-rp4), `heroic` (heroic-games-launcher-bin, needs proton-ge).
- `builder/feature.sh` (from the laptop, over SSH) stays for development; its `pc-games` feature is the same software
  with the laptop-built rootfs.

## Roadmap

1. Repo skeleton, board definitions, plan. Done 2026-12-20, plus `make <board|family|all>` building the boot firmware
   (U-Boot v2026.10, TF-A v2.16.0, rkbin) for the four U-Boot boards, reproducibly. Not yet tested on a device.
2. Move the RP4 Pro over. Done 2026-12-20, except the image check:
   - `../rp4pro/build` is split into base, profiles/{handheld,desktop} and boards/rp4pro (packages.txt,
     local-packages.txt, overlay/, home/, image.sh hooks); the 423 packages split with nothing lost or added.
   - `builder/build-image.sh <board>` (`make rp4pro-image`) replaces 36-build-card-image.sh. Untested past the package
     install: on 2026-12-20 [omarchy]'s aquamarine 0.16.0-2.1 still needs libdisplay-info.so=3 while ALARM moved to 0.4,
     so no image (and no `pacman -Syu`) can resolve until Omarchy rebuilds it. Then build it and compare its
     `.packages` with the device.
   - Generic pieces renamed: teknix-mode, teknix-handheld/-desktop (.service, -session), teknix-update (+ -terminal,
     .service), teknix-powerkey. Board pieces keep their names (rp4-hdmi, rp4-usbc, rp4-kexec, rp4-padmouse, ...).
     A board adds its session environment in /etc/teknix/session.d/ and boot-time conditions in a
     teknix-handheld.service.d drop-in.
   - The running card was moved over in place with `boards/rp4pro/migrate-from-rp4linux.sh` (backup in
     /root/pre-teknix-20261220-152103.tar on the device), rebooted: handheld from teknix-handheld, desktop and back
     with teknix-mode, no failed units.
3. `teknix-update` and the `[teknix]` repo.
4. RGB30: mainline kernel (rk356x), U-Boot, `handheld` or `handheld-lite` (2 GB? check), first boot.
5. RG DS: same kernel family; dual-screen session.
6. RG35XX H, then SP: h700 kernel, `handheld-lite`, audio and lid patches as needed.

## Open questions

- RAM on the RGB30 and RG DS, to choose their profiles.
- Rockchip DDR init (TPL) comes from rkbin (binary blob); BL31 can be mainline TF-A. U-Boot defconfigs are mainline (in board.conf).
- Where `[teknix]` is hosted (GitHub Releases is the simple start) and the signing key.
- Whether the root filesystem moves to btrfs for snapshots.
