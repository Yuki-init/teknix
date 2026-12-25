# System subvolumes (was: read-only system with add-ons)

**Changed 2026-12-25:** a read-only root went too far. The system subvolume is now **writable** (kernel m9's initramfs
mounts it read-write when it has `usr/lib/teknix/writable-system`, which `build-image.sh` adds), there is no `/etc`
overlay on such systems, and pacman works on the device again. Kept: one btrfs filesystem, `system/<version>` +
`system/default`, `@var` and `@home`, zstd compression, pacman's database in `/usr/lib/teknix/pacman`, and the way to
snapshot a version before an update. The goal is now **fewer writes** to SD cards and UFS rather than immutability:
`noatime`, zstd, `commit=60` (initramfs), the journal capped at 64 MB and synced every 5 min
(`base/overlay/etc/systemd/journald.conf.d/20-teknix.conf`), `/tmp` in RAM (Arch default). The text below is the
original read-only design; the add-on and update steps still apply, but with a writable system add-ons are optional.
An image up to 20261225 (read-only, no marker file) still boots read-only with the overlay on m9.

TekNix runs on soldered UFS and SD cards. A read-only system means nothing writes to the system in normal use, an update
can be rolled back, and a broken update cannot leave a half-changed system. Packages beyond the image come as add-ons
built on the laptop (nothing is compiled on a device). First board: the RP4 Pro (`ROOT_FS=btrfs` in its board.conf).

## Layout

One btrfs filesystem, the GPT partition `rp4root` (label `rp4root`), next to the FAT32 `RP4BOOT`:

| From the top level | What | Mounted at |
|---|---|---|
| `system/<version>` | a whole system without `/var` and `/home`, read-only subvolume (`YYYYMMDD.HHMM`, UTC) | `/` (read-only) |
| `system/default` | one line: the version to boot | |
| `@var` | writable; `/etc`'s changes are in `var/lib/teknix/etc/{upper,work}`, root's home is `var/roothome` | `/var` |
| `@home` | writable: the user's home, ROMs, saves | `/home` |

- `/etc` is an overlay: the system's `/etc` with the device's changes on top (Wi-Fi networks, ssh host keys, machine id,
  passwords). A changed file hides the system's version of it from then on, also after an update.
- pacman's database is part of the system (`/usr/lib/teknix/pacman`, `DBPath` in pacman.conf): `pacman -Q` describes the
  running version. pacman cannot change anything on the device; `teknix-update` and `builder/feature.sh` say so.
- `/root` is a link to `/var/roothome`.
- Compression zstd (level 3 in the image, 1 for new writes); metadata DUP; the journal without copy-on-write.
- `/usr/lib/os-release` names the system: `IMAGE_ID=teknix-<board>`, `IMAGE_VERSION=<version>` (add-ons match these).

## Boot (RP4 Pro: kernel m7's initramfs)

The initramfs mounts the top level, picks a version and mounts it read-only on `/`, then `@var`, `@home` and the `/etc`
overlay, and writes the version to `/run/teknix-system`. The version is, in order:
1. `RP4BOOT/teknix-system`, if it names a usable version (one line; the way back from a PC or Android: delete the file
   to go back to the default),
2. `system/default`,
3. the newest usable version.

The same initramfs still boots an ext4 `rp4root` as before, so m7 in boot_b keeps the old cards working.

## Steps

1. **Done (2026-12-24, not yet booted):** kernel m7 (btrfs, zstd and xxhash built in), the initramfs, the builder
   (`builder/build-image.sh` makes `out/<board>/teknix-<board>-root.btrfs` with `mkfs.btrfs --rootdir --subvol`), the
   RP4 fstab, `37-write-card.sh` (rp4pro) takes `IMAGE=`. Test on a spare SD card; the running card is untouched.
2. **Add-ons, `teknix-layer`:** on the laptop, packages installed into a scratch copy of the matching system, the new
   files packed into one systemd-sysext image (`/usr`, `/opt`), copied to `/var/lib/extensions` on the device.
   `pc-games` (FEX, Proton) is the first. An add-on is built for one system version and rebuilt after an update.
3. **Updates, `teknix-update`:** the laptop builds the new version and sends it with `btrfs send -p <running>`; the
   device receives it into `system/`, then sets a one-time try. A boot counter goes back to the old version after
   three failed boots. The last 2-3 versions are kept (they share every unchanged file).

## Lite boards: a squashfs system on ext4 (`ROOT_FS=squashfs`, planned)

The 1 GB boards (RG35XX H/SP, RGB30, RG DS) boot U-Boot's extlinux from one ext4 partition. btrfs would cost them CPU
(checksums and compression on Cortex-A53) and is less forgiving of the poor cards they ship with; their systems are
small (about 1.3 GB as squashfs), so writing a whole system per update is cheap. Same names and rules as above, on the
one ext4 partition:

| Path | What |
|---|---|
| `/boot/<version>/` | the version's kernel, DTB and initramfs; `extlinux.conf` boots the default and keeps a menu entry for the previous one |
| `/system/<version>.squashfs` | the system, read-only; `/system/default` names the one to boot |
| `/var`, `/home` | writable folders, bound into the system; `/etc`'s changes in `/var/lib/teknix/etc` as on btrfs |

- New: a small initramfs for these boards (busybox, as the RP4's), which picks the version (`/boot/teknix-system`,
  then `/system/default`, then the newest), loop-mounts it on `/` and binds `/var` and `/home`.
- Kernels: h700 has squashfs (zstd), overlayfs and loop built in; rk356x has squashfs as a module (build it in).
  Whether zstd or lz4 starts games faster on an A53 is to be measured.
- Add-ons: the same sysext images as on btrfs (`teknix-layer`). Updates: a new `.squashfs` and kernel; the previous
  version stays until the next update.
- Order: after the RP4's btrfs system boots (they share the boot logic), the RG35XX SP first.

## Writing to flash

- The system is never written outside updates; updates write only the files that changed (step 3).
- btrfs commits every 30 s (ext4: 5 s). Rewrites in the middle of a file cost more than on ext4 (copy-on-write); the
  journal has it off. Save files are written whole.
- Keep the filesystem under about 90 % full. A card that ignores flush requests can lose a btrfs filesystem on a sudden
  power cut more easily than ext4: use a good card.
