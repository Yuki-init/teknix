# Installing TekNix on an Anbernic H700 handheld

One image, `teknix-anbernic-h700-<version>.img.xz`, runs on every Anbernic handheld with the Allwinner H700 chip.
You tell it which model it is in, by editing one line in a text file on the card. TekNix runs from the SD card and
leaves the device's own system alone: take the card out and the stock firmware starts as before.

What you get: a console-style system with no desktop, made for 1 GB of RAM. SimpleMenu is the game menu by default.
RetroArch's own menu and YukiLaunch are the other choices. The emulators are RetroArch cores, for systems up to the
N64, PlayStation and PSP. PortMaster installs ports, and Wi-Fi, Bluetooth and updates are set up from a Tools menu.

## Models

| `model=` in model.txt | Device | Tested |
|---|---|---|
| `rg35xx-sp` (the default) | RG35XX SP | yes |
| `rg35xx-sp-v2-panel` | RG35XX SP, later screen | no |
| `rg35xx-h`, `rg35xx-h-rev6-panel` | RG35XX H | no |
| `rg35xx-plus`, `rg35xx-plus-rev6-panel` | RG35XX Plus | no |
| `rg35xx-2024`, `rg35xx-2024-rev6-panel` | RG35XX (2024) | no |
| `rg35xx-pro` | RG35XX Pro | no |
| `rg34xx` | RG34XX | no |
| `rg34xx-sp`, `rg34xx-sp-v2-panel` | RG34XX SP | no |
| `rg40xx-h`, `rg40xx-h-v2-panel` | RG40XX H | no |
| `rg40xx-v`, `rg40xx-v-v2-panel` | RG40XX V | no |
| `rgcubexx` | RG CubeXX | no |
| `rg28xx` | RG28XX | no (see Known issues) |
| `rg-sp` | RG-SP | no |

Only the RG35XX SP has been tried so far. The device trees for the other models come from
[ROCKNIX](https://github.com/ROCKNIX/distribution), which runs on all of them. Reports for any other model are welcome.

## What you need

- An SD card of 8 GB or more, better 32 GB. The system has 10 GB of it and the rest holds your games (on cards under
  about 12 GB they share one partition). Everything on the card is erased, except the games, saves and settings of a
  TekNix card that has a home partition already: see [updates](../updates.md).
- A computer with an SD card reader.
- A program that writes images: [balenaEtcher](https://etcher.balena.io/) or
  [Raspberry Pi Imager](https://www.raspberrypi.com/software/) (choose "Use custom") on Windows, macOS or Linux. Both
  take the `.img.xz` file as it is.

## 1. Write the card

1. Download `teknix-anbernic-h700-<version>.img.xz` and `SHA256SUMS` from the release.
2. Optional: check the download. In a terminal in the download folder, run `sha256sum -c --ignore-missing SHA256SUMS`
   on Linux, or `shasum -a 256 -c --ignore-missing SHA256SUMS` on macOS.
3. Write the `.img.xz` file to the card with Etcher or Raspberry Pi Imager.

   On Linux you can also use `xz -dc teknix-anbernic-h700-<version>.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress`.
   Replace `sdX` with your card: check it with `lsblk` first, because `dd` erases whatever disk you give it.

## 2. Set your model

After writing, take the card out and put it back in. A drive called **TEKNIX-BOOT** appears. Your computer may also
offer to format a second partition: say no, because that is the system.

1. Open `model.txt` on TEKNIX-BOOT in a text editor.
2. Change the last line, `model=rg35xx-sp`, to your model from the table above. For an RG35XX H, for example, write
   `model=rg35xx-h`.
3. Save the file and eject the card.

Is your device a later production run, and the screen stays dark? Try the same model with `-v2-panel` or
`-rev6-panel`.

## 3. First start

Put the card in the device's TF1/OS slot, the one the stock system starts from, and turn the device on. The first
start takes a little longer than later ones, because the system makes the partition for your games and its keys. Then
SimpleMenu appears.

## Using it

**Buttons.** These follow the labels on the device, Nintendo style: A is the right button, B the bottom one.

| | |
|---|---|
| A / B | choose / go back in the menus |
| Start (in SimpleMenu) | SimpleMenu's settings: theme, and the emulator for a game |
| Select + Start, twice (in a game) | quit the game and go back to the menu |
| Select + X (in a game) | RetroArch's menu: save states, settings, quit |
| Select + R1 / L1 (in a game) | save / load a state |
| Select + R2 (in a game) | fast forward, while held |
| Select + B, twice (in a game) | reset the game |
| Select + Y (in a game) | show the frames per second |
| Select + A (in a game) | screenshot |
| Power button, tap | sleep; tap again to wake. Clamshells also sleep when you close the lid. |
| Volume buttons | volume |

**Tools.** The Tools entry in the menu holds these settings:
- **Wi-Fi** and **Bluetooth**: connect to networks and devices.
- **Frontend**: choose the game menu (SimpleMenu, RetroArch or YukiLaunch).
- **SimpleMenu Themes**: download themes. Each one comes from its author's GitHub repository.
- **Update System**: update every package, over Wi-Fi.
- **Network Info** and **Performance**.

**Ports.** Ports > PortMaster downloads PortMaster the first time it starts, so connect to Wi-Fi first. After that it
installs ports, which appear under Ports.

## Adding games

Games go in the `ROMs` folder of user `alarm` (`/home/alarm/ROMs`), in one folder per system: `nes`, `fds`, `snes`,
`n64`, `gb`, `gbc`, `gba`, `mastersystem`, `gamegear`, `sg-1000`, `megadrive`, `megacd`, `sega32x`, `pcengine`,
`pcenginecd`, `ngp`, `ngpc`, `psx`, `psp`, `ports`. BIOS files go in `/home/alarm/.config/retroarch/system`. The menu
reads the folders each time it starts.

The card's other partitions use Linux's ext4, which Windows and macOS cannot open. Copy games over the network instead,
over Wi-Fi or a USB cable:

1. **Give TekNix your SSH key.** It accepts SSH keys only, never passwords. Put your public key, for example
   `id_ed25519.pub` (run `ssh-keygen` if you have none), into a file called `authorized_keys` on the TEKNIX-BOOT drive.
   At the next start, TekNix adds it for the users `alarm` and `root`.
2. **Find the device's address.** Over Wi-Fi, Tools > Network Info shows it, and `anbernic-h700.local` usually works
   too. Over a USB cable from the device's USB-C port to the computer, the address is `10.55.0.1`.
3. **Copy the files** with any SFTP program, as user `alarm`. On Windows, [WinSCP](https://winscp.net/) or
   [FileZilla](https://filezilla-project.org/), using your key. On macOS and Linux, `scp`, for example
   `scp *.gba alarm@10.55.0.1:ROMs/gba/`.

A Linux computer can also open the card's third partition, `teknix-homepart`, directly.

## Accounts

There are two accounts: `alarm`, the user the games run as, and `root`. Their passwords are the Arch Linux ARM
defaults, `alarm` and `root`. SSH never accepts them, so they only matter at a keyboard, but change them if other
people can use the device (`passwd` and `sudo passwd root`).

## Known issues

- **Model detection.** The device cannot tell which model it is, so `model.txt` has to say it.
- **LPDDR3 units.** The boot loader is built for LPDDR4 memory, which the H700 handhelds normally have. On a unit with
  LPDDR3 memory, nothing appears on the screen.
- **RG28XX.** Its screen is mounted in portrait orientation, and the picture is not rotated yet.
- **Rumble.** The rumble motor of the models that have one is not used yet.
- **Stick direction.** Models with analog sticks are untested. If a stick moves the wrong way, please report it.
- **N64 speed.** N64 games run on the Mali-G31 GPU, and the heavier ones are slow.

## If something goes wrong

- **The screen stays dark.** Check `model=` in model.txt, then try the `-v2-panel` or `-rev6-panel` version of your
  model.
- **Logs.** Over SSH as `root`, `journalctl -b` shows this start's log. The game menus write to `/tmp`:
  `teknix-simplemenu-sync.log`, `teknix-portmaster.log`, and a port's own `log.txt` in its folder.
- **Go back to the stock system** by taking the card out. TekNix changes nothing on the device itself.
