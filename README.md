# TekNix

A Linux distribution for ARM handheld game consoles, built on Arch Linux ARM.

Unlike appliance-style handheld firmware, TekNix is a full Arch system: you update it with pacman, install anything
from the Arch ARM repos, and on devices that can handle it, dock it to a monitor for a Hyprland desktop.

- Handheld mode: a console-style frontend (ES-DE) with RetroArch and standalone emulators, driven by the gamepad.
- Desktop mode (capable boards only): Omarchy's Hyprland desktop, from Omarchy's package repo.
- Updates: `teknix-update`, one command for packages, kernel and boot, with a rollback point.

## Supported devices

| Board | Device | SoC | Boot | Status |
|---|---|---|---|---|
| `rp4pro` | Retroid Pocket 4 Pro | MediaTek MT6893 | Android boot image in boot_b | Working, runs TekNix (moved over 2026-12-20) |
| `rgb30` | Powkiddy RGB30 | Rockchip RK3566 | U-Boot from SD | Planned |
| `rgds` | Anbernic RG DS | Rockchip RK3568 | U-Boot from SD | Planned |
| `rg35xxh` | Anbernic RG35XX H | Allwinner H700 | U-Boot from SD | Planned |
| `rg35xxsp` | Anbernic RG35XX SP | Allwinner H700 | U-Boot from SD | Planned |

## Layout

```
base/       everything every board gets: package list, system config (package recipes: the teknix-packages repo)
profiles/   sessions a board can offer: handheld (gamescope + ES-DE), handheld-lite (low-RAM), desktop (Omarchy Hyprland)
boards/     one folder per device: board.conf (SoC, kernel, DTB, boot method, profiles), plus its own patches and config
builder/    the build scripts the Makefile runs (sandbox, source fetching, boot firmware; image builder next)
docs/       design notes and the plan
```

See [docs/PLAN.md](docs/PLAN.md) for the design and roadmap.

## Building

Needs an aarch64 Linux host with `make`, `git` and `bubblewrap`. Builds run natively in a rootless sandbox
(`builder/box.sh`) whose toolchain is an Arch Linux ARM tree (`TEKNIX_TOOLCHAIN`, default: the RP4 project's build
container). Nothing is installed on the host.

```
make list            boards and chip families
make rg35xxh         one board
make h700            a chip family: h700 (RG35XX H, SP), rk356x (RGB30, RG DS), mt6893 (RP4 Pro)
make all             every board (-j works)
make fetch           clone the pinned sources (builder/sources.conf) into work/src
make clean           remove builds; distclean also removes the sources
```

Output goes to `out/<board>/`. Today that is the boot firmware (U-Boot with its BL31 and, on Rockchip, the DDR blob)
with an `install.txt` saying where it goes on the SD card. Builds are reproducible: the same pinned sources give the
same bytes. Kernel and root filesystem targets come next.
