# Installing TekNix on an Anbernic RG DS

TekNix runs from the SD card, next to Android. The RG DS starts from the card when one is in, and from Android when it
is not, so there is nothing to unlock and nothing to flash. TekNix changes nothing on the device's own storage.

What you get: ES-DE as the game menu on the top screen, RetroArch's emulators for systems up to the PlayStation, and DS
games over both screens. PortMaster installs ports, and Wi-Fi, Bluetooth and updates are set up from a Tools menu.

**This is experimental:** it is the first TekNix release for the RG DS.

## What you need

- An SD card of 8 GB or more, better 32 GB. The system has 10 GB of it and the rest holds your games (on cards under
  about 12 GB they share one partition). Everything on the card is erased, except the games, saves and settings of a
  TekNix card that has a home partition already: see [updates](../updates.md).
- A computer with an SD card reader. **To copy games you need a Linux computer** at least once: see Adding games.
- A program that writes images: [balenaEtcher](https://etcher.balena.io/) or
  [Raspberry Pi Imager](https://www.raspberrypi.com/software/) (choose "Use custom"). Both take the `.img.xz` as it is.
- The device's own system on its storage, as it comes. Its loader is what starts the card.

## 1. Write the card

1. Download `teknix-rgds-<version>.img.xz` and `SHA256SUMS` from the release.
2. Optional: check the download with `sha256sum -c --ignore-missing SHA256SUMS`
   (macOS: `shasum -a 256 -c --ignore-missing SHA256SUMS`).
3. Write the `.img.xz` to the card with Etcher or Raspberry Pi Imager. On Linux you can also use
   `xz -dc teknix-rgds-<version>.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress`, where `sdX` is your
   card: check it with `lsblk` first, because `dd` erases whatever disk you give it.

Your computer may offer to format the card afterwards: say no, because that is the system.

## 2. First start

Turn the device off, put the card in and turn it on. The first start takes a little longer than later ones, because the
system makes the partition for your games and its keys. Then ES-DE appears on the top screen.

## Using it

**In a RetroArch game,** hold **Home** and press:

| | |
|---|---|
| Start, twice | quit |
| R1 / L1 | save / load a state |
| R2, held | fast forward |
| X | RetroArch's menu |
| B, twice | reset the game |
| Y | show the frames per second |
| A | screenshot |

**Anywhere:**

| | |
|---|---|
| Home + Volume | brightness of both screens |
| Start + Volume | power LED on / off |
| Home + Start + Volume | Wi-Fi on / off |
| L1 + Start + Select | close the game |
| L1 + Select + B | touchscreens off / on |

**Tools** in the menu: **Wi-Fi**, **Bluetooth**, **Network Info**, **Update System**, **SD Card**, and **Frontend**, which
chooses the game menu. With **YukiLaunch**, the bottom screen becomes a touch menu while a game runs on the top one.

**DS games** use both screens, the DS's top screen above its touch screen.

## Adding games

Games go in `/home/alarm/ROMs`, one folder per system, with ES-DE's folder names (each folder has a `systeminfo.txt`
that names the system and the file types). BIOS files go in `/home/alarm/.config/retroarch/system`.

The card's partitions are ext4, which Windows and macOS cannot open. On a Linux computer, either copy the games to
`alarm/ROMs` on the card's `teknix-homepart` partition (it is there after the first start), or set up SSH once and copy over the network from then on:

1. As root, put your public SSH key into a file called `boot/authorized_keys` on the card's `teknix` partition. TekNix adds it for the users
   `alarm` and `root` at its next start. It accepts SSH keys only, never passwords.
2. Over Wi-Fi, Tools > Network Info shows the address. Over USB it is `10.55.0.1`; only one of the two USB-C ports
   connects to a computer, so try the other one if nothing appears.
3. Copy with any SFTP program as user `alarm`, for example `rsync -a snes/ alarm@10.55.0.1:ROMs/snes/`.

## Accounts

`alarm` (the user everything runs as) and `root`, with the Arch Linux ARM default passwords `alarm` and `root`. SSH
never accepts them, but change them if other people can use the device (`passwd` and `sudo passwd root`).

## Known issues

- **New Super Mario Bros.** (DS) runs at about 45 fps. The other DS games tried ran at about full speed.
- **Microphone.** Recordings are noisy, and loud sounds distort.

## If something goes wrong

- **Android starts instead.** Turn the device off, reseat the card, and check that it was written completely.
- **Logs.** Over SSH as `root`, `journalctl -b` shows this start's log.
- **Go back to Android** by taking the card out.
