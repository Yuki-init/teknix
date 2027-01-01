# TekNix

A Linux distribution for ARM handheld game consoles, built on Arch Linux ARM.

Unlike appliance-style handheld firmware, TekNix is a full Arch system: you update it with pacman, install anything
from the Arch ARM repos, and on devices that can handle it, dock it to a monitor for a full desktop.

- Handheld mode: a console-style frontend (ES-DE, SimpleMenu, RetroArch's menu or YukiLaunch) with RetroArch and
  standalone emulators, driven by the gamepad. PortMaster for ports.
- Desktop mode (capable boards only): Xfce on Wayland. Omarchy's Hyprland, Plasma, GNOME and others can take its place, from
  the Tools menu.
- Updates: `teknix-update`, one command for packages, kernel and boot, with a rollback point.

## Install

Download a card image from [Releases](https://github.com/Yuki-init/teknix/releases) and follow the guide for your
device:

- [Anbernic H700 handhelds](docs/install/anbernic-h700.md): RG28XX, RG34XX, RG35XX, RG40XX, RG CubeXX, RG-SP
- [Retroid Pocket 4 Pro](docs/install/rp4pro.md) (experimental): from the SD card, next to Android
- [Anbernic RG DS](docs/install/rgds.md) (experimental): from the SD card, next to Android

Release notes and how releases are made: [docs/releases](docs/releases/README.md).

## Supported devices

| Board | Device | SoC | Boot | Status |
|---|---|---|---|---|
| `rp4pro` | Retroid Pocket 4 Pro | MediaTek MT6893 | Android boot image in boot_b | Released (20270101, experimental) |
| `rgb30` | Powkiddy RGB30 | Rockchip RK3566 | U-Boot from SD | Planned |
| `rgds` | Anbernic RG DS | Rockchip RK3568 | U-Boot from SD | Released (20270101, experimental) |
| `anbernic-h700` | Anbernic RG28XX, RG34XX, RG34XX SP, RG35XX 2024/H/Plus/Pro/SP, RG40XX H/V, RG CubeXX, RG-SP: one image, the model set in `model.txt` on its FAT boot partition | Allwinner H700 | U-Boot from SD, boot.scr | Released (20270101): RG35XX SP tested, the rest untested |

## Layout

```
base/       everything every board gets: package list, system config (package recipes: the teknix-packages repo)
profiles/   sessions a board can offer: handheld (gamescope + ES-DE), handheld-lite (low-RAM, ES-DE), handheld-mini
            (low-RAM, SimpleMenu or RetroArch, no desktop), desktop (Xfce, or another)
boards/     one folder per device: board.conf (SoC, kernel, DTB, boot method, profiles), plus its own patches and config
builder/    the build scripts the Makefile runs (sandbox, source fetching, boot firmware, images, releases)
docs/       install guides (install/), release notes (releases/), design notes and the plan
```

See [docs/PLAN.md](docs/PLAN.md) for the design and roadmap.

## Building

Needs an aarch64 Linux host with `make`, `git` and `bubblewrap`. Builds run natively in a rootless sandbox
(`builder/box.sh`) whose toolchain is an Arch Linux ARM tree (`TEKNIX_TOOLCHAIN`, default: the RP4 project's build
container). Nothing is installed on the host.

```
make list            boards and chip families
make anbernic-h700   one board
make h700            a chip family: h700 (the Anbernic H700 handhelds), rk356x (RGB30, RG DS), mt6893 (RP4 Pro)
make all             every board (-j works)
make h700-kernel     a kernel family (kernels/<family>)
make anbernic-h700-image   a board's SD card image (needs the teknix-packages builds, ../teknix-packages/out)
make release         the release files of built images, in out/release/<version>/ (docs/releases)
make fetch           clone the pinned sources (builder/sources.conf) into work/src
make clean           remove builds; distclean also removes the sources
```

Output goes to `out/<board>/`: the boot firmware (U-Boot with its BL31 and, on Rockchip, the DDR blob) with an
`install.txt` saying where it goes on the SD card, and for boards with an image, `teknix-<board>.img` (the whole card)
and its version, YYYYMMDD. `sudo builder/write-card.sh <board> /dev/<card>` writes and checks a card.

## Licence

TekNix's own code (the build system, scripts, overlays and configuration) is GPL-2.0-or-later: see [COPYING](COPYING).
Parts that come from elsewhere keep their own licences:
- `kernels/*/patches`: Linux kernel patches, GPL-2.0 (some device trees GPL-2.0-only OR BSD-2-Clause, as their
  headers say), most from [ROCKNIX](https://github.com/ROCKNIX/distribution) (GPL-2.0).
- `kernels/h700/firmware/panels`: panel init sequences from ROCKNIX.

The images TekNix builds contain Arch Linux ARM packages under their own licences. Proprietary firmware is never in
this repository (see `.gitignore`); boards that need it say where it comes from.
