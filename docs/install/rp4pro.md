# Installing TekNix on a Retroid Pocket 4 Pro

TekNix runs from the SD card, next to Android. Android stays on the internal storage, and you can go back to it at any
time. Two files from the release do the work:

- `teknix-rp4pro-<version>.img.xz`: the SD card, with the system and a small boot partition. It is over GitHub's
  2 GiB limit for one file, so it comes in two parts, `.img.xz.part1` and `.img.xz.part2`, which you join first.
- `teknix-rp4pro-<version>-boot_b.img`: the Linux kernel. It goes into the device's second boot slot, `boot_b`, which
  Android does not use. Android keeps slot a.

What you get: Pegasus as the game menu, with RetroArch cores and standalone emulators up to the GameCube, Wii and PSP,
PortMaster for ports, and a full desktop (Xfce) one menu entry away. TekNix's Tools menu sets up Wi-Fi,
Bluetooth and updates.

**This is experimental.** The kernel is a mainline Linux port with work still in progress. Installing it needs an
unlocked bootloader. Take care with each step: a mistake at the bootloader can leave the device needing a recovery
by fastboot.

## What you need

- An SD card of 16 GB or more. Everything on it is erased. The system takes about 6 GB, and the rest holds your games.
  To put a new image on a TekNix card and keep your games and saves, see [updates](../updates.md).
- A computer with an SD card reader, a USB-C cable, and Android's platform tools (`adb` and `fastboot`), from
  [developer.android.com](https://developer.android.com/tools/releases/platform-tools).
- A program that writes images: [balenaEtcher](https://etcher.balena.io/) or
  [Raspberry Pi Imager](https://www.raspberrypi.com/software/) ("Use custom"). Both take the `.img.xz` as it is.
- An unlocked bootloader. Unlocking **erases Android's data** (apps, settings, internal storage), so back up first.
  Retroid's own instructions cover it; in short: Settings > Developer options > OEM unlocking on, then
  `adb reboot bootloader` and `fastboot flashing unlock`, and confirm on the device.

## 1. Write the card

1. Download `teknix-rp4pro-<version>.img.xz.part1`, `.part2`, `teknix-rp4pro-<version>-boot_b.img` and
   `SHA256SUMS` from the release.
2. Join the two parts into `teknix-rp4pro-<version>.img.xz`. In a terminal in the download folder:
   - Linux or macOS: `cat teknix-rp4pro-<version>.img.xz.part1 teknix-rp4pro-<version>.img.xz.part2 > teknix-rp4pro-<version>.img.xz`
   - Windows (Command Prompt): `copy /b teknix-rp4pro-<version>.img.xz.part1 + teknix-rp4pro-<version>.img.xz.part2 teknix-rp4pro-<version>.img.xz`
3. Optional: check the files, the joined one too. Run `sha256sum -c --ignore-missing SHA256SUMS`
   (macOS: `shasum -a 256 -c --ignore-missing SHA256SUMS`).
4. Write the joined `.img.xz` to the card with Etcher or Raspberry Pi Imager. On Linux you can also use
   `xz -dc teknix-rp4pro-<version>.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress`, where `sdX` is your
   card: check it with `lsblk` first, because `dd` erases whatever disk you give it.
5. Optional: put your SSH public key in a file called `authorized_keys` on the card's **RP4BOOT** drive. TekNix adds
   it for the users `alarm` and `root` at its next start. Your computer may offer to format the card's second
   partition: say no, because that is the system.

## 2. Put the kernel in boot_b

With Android running and USB debugging on (Settings > Developer options):

```sh
adb reboot bootloader
fastboot flash boot_b teknix-rp4pro-<version>-boot_b.img
fastboot reboot
```

Only ever `fastboot flash` the image. **Never `fastboot boot` it**: the RP4's bootloader crashes on that and falls
back to Android.

This changes nothing else: Android still starts as before.

## 3. Install the slot switcher

Android's Settings > Run script runs scripts from the card. The ones on RP4BOOT (`scripts/`) need one helper, which
picks the boot slot. Put the card in the device, then from the card's RP4BOOT drive on your computer:

```sh
adb push android/rp4-slot.sh /data/local/tmp/
```

(or copy `rp4-slot.sh` from the release's card image: it is the same file).

## 4. First start

1. Restart Android with the card in. The Run script list only sees a card that was in at startup.
2. Settings > Run script > `10-reboot-to-linux-once.sh`. The device restarts into TekNix.
3. The first start takes a few minutes and **restarts once by itself**. TekNix grows its partition to fill the card,
   makes its keys, and copies the Wi-Fi, Bluetooth and speaker firmware from Android's own partitions (see below). Then
   Pegasus appears.

From then on, TekNix is the default: turning the device on starts TekNix, and if a TekNix start ever fails, the next
one goes back to Android by itself.

**Going back to Android:** Tools > Reboot to Android. To start TekNix again from Android, use Run script >
`10-reboot-to-linux-once.sh`. `12-android-default-no-reboot.sh` makes Android the default again, and
`13-slot-status.sh` logs the slot state.

## The firmware

The Wi-Fi, Bluetooth and speaker amplifier need firmware that TekNix may not ship: MediaTek's and Awinic's files are
proprietary, and two of them are your own device's Wi-Fi calibration and Bluetooth address. So at its first start,
TekNix copies them from Android's partitions on the internal storage, `vendor_a` and `nvdata`.

It only reads. TekNix normally never loads the internal storage's driver. For this copy, `teknix-firmware-import`
loads it with the kernel's read-only lock on, and stops if the lock is not on. It mounts nothing, reads the files
directly, and unloads the driver again. A copy stays in `/var/lib/teknix/firmware`, so later system versions take it
from there.

If Android's partitions are missing or changed, the import stops and says which files it could not find:
`journalctl -u teknix-firmware-import`. TekNix still runs, without Wi-Fi, Bluetooth and the speakers.

## Using it

**Pegasus** is the game menu. Its Tools collection holds the settings:
- **Wi-Fi** and **Bluetooth**: connect to networks and devices.
- **Desktop Mode**: Xfce. Its application menu has **Handheld Mode** to come back.
- **Reboot to Android**, **Update System**, **Network**, **Performance**.
- **Tailscale**: reach this device, and your home network from it, wherever it is. Off until you turn it on; log in by
  scanning a code with your phone. Exit nodes and subnet routes are on the same page.

The volume buttons work everywhere, with an on-screen level.

## PC games (optional, images after 20261227)

Tools > **Frontend & Desktop** > Optional components installs them on the device, over Wi-Fi (in desktop mode:
TekNix Tools in the app launcher, or `teknix-component add <id>` as root in a terminal):
- **FEX** (`fex`): x86 and x86-64 Linux programs, with GL and Vulkan passed to the RP4's own GPU driver. The device
  makes FEX's x86 system itself (`/opt/fex-rootfs`, about 2 GB) from Arch Linux's x86_64 packages.
- **Proton-GE** (`proton-ge`): Windows games, `proton-ge Game.exe` (about 2.1 GB).
- **Heroic Games Launcher** (`heroic`): GOG, Epic Games and Amazon Games; installs Proton-GE with it. It is in desktop
  mode's app launcher.

Choosing an installed one offers a repair (install again) or Remove. Keep the device charging: the downloads take a
while.

## Adding games

Games go in `/home/alarm/ROMs`, one folder per system, with ES-DE's folder names (`snes`, `gba`, `n64`, `psp`, `nds`,
`gc`, `wii`, `genesis`, `arcade` and so on: each folder has a `systeminfo.txt` that names the system and the file
types). BIOS files go in `/home/alarm/.config/retroarch/system`. Pegasus reads the folders and ES-DE's gamelists and
downloaded artwork each time it starts.

The system partition is btrfs, which Windows and macOS cannot open. Copy games over the network:

1. **SSH key**: TekNix accepts SSH keys only, never passwords. Put your public key in `authorized_keys` on RP4BOOT
   (step 1.5).
2. **Address**: over Wi-Fi, Tools > Network shows it. Over a USB-C cable to the computer, it is `10.55.0.1`.
3. **Copy** with any SFTP program as user `alarm` (WinSCP or FileZilla on Windows, `scp` or `rsync` elsewhere), for
   example `rsync -a snes/ alarm@10.55.0.1:ROMs/snes/`. For large copies, Wi-Fi is the steadier choice.

A Linux computer can also open the card's btrfs partition directly: the files are in its `@home` subvolume.

## Accounts

`alarm` (the user everything runs as) and `root`, with the Arch Linux ARM default passwords `alarm` and `root`. SSH
never accepts them, but change them if other people can use the device (`passwd` and `sudo passwd root`).

## Known issues

- **Wi-Fi after a restart.** After some warm restarts, Wi-Fi finds no networks. Turning the device off and on again
  fixes it.
- **Charging from a computer.** Plugged into a computer's USB port, the battery can still drain. Use a wall charger.
- **SD cards.** Some cards drop out in the RP4's slot after a while, under Android too. If the system freezes or stops
  saving, try another card and reseat it.
- **Sleep.** Suspend from the power button is not fully tested yet.

## If something goes wrong

- **It started Android instead.** That is the fallback after a failed start. Run `10-reboot-to-linux-once.sh` again;
  if it keeps happening, the card's `rp4-logs` folder on RP4BOOT has the early boot logs.
- **The script does nothing.** `rp4-slot.sh` only changes a boot-slot record it recognises, and stops otherwise. Its
  log says why: `adb shell cat /data/local/tmp/slot-switch.log`. "unknown record" means your bootloader's record
  differs from the known ones. You can start TekNix with fastboot instead: `adb reboot bootloader`,
  `fastboot set_active b`, `fastboot reboot`, and go back with `fastboot set_active a`. TekNix's own slot handling
  (Linux as the default, Reboot to Android) also only touches records it knows, so it may do nothing on such a device
  either. Please report the logged record, so both can learn it.
- **Logs.** Over SSH as `root`, `journalctl -b` shows this start's log.
- **Removing TekNix.** Run `12-android-default-no-reboot.sh` in Android, then take the card out. boot_b can stay as it
  is: Android never starts from it.
