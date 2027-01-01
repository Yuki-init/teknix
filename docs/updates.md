# Updates

Tools > Update System (`teknix-update`) runs pacman, and pacman updates everything TekNix puts on a device:

| What | Package |
|---|---|
| TekNix's scripts, services and settings | `teknix-system-rp4pro`, `-rgds`, `-rgb30` or `-anbernic-h700` |
| RetroArch and most of its cores | `retroarch`, `libretro-*` (Arch Linux ARM) |
| Cores from the libretro buildbot | `libretro-*-buildbot` |
| Game menus, patched gamescope and MangoHud, wallpapers, optional components | their own packages in `[teknix]` |

Two things are not updated this way:

- **PortMaster** and its ports: PortMaster updates those itself.
- **The kernel**, its modules and the RP4 Pro's GPU driver: they come with an image.

Settings you changed in `/etc/teknix` and similar files stay as they are. When an update brings a new version of one, pacman
puts it next to yours as `<file>.pacnew`. Settings in your home folder (RetroArch's, for example) are yours from the start and
are never changed. A core you put in `~/.config/retroarch/cores` yourself is used instead of the packaged one.

## Writing a new image and keeping your games and saves

Update System covers most updates. A new image is needed for a new kernel, or to start from a fresh system. `/home` holds
your games, saves, save states and RetroArch's settings. Copy it somewhere safe first if you can: cards fail.

**RG DS, RGB30 and Anbernic H700:** the system has a 10 GB partition and `/home` has the rest of the card. Write the new
image over the card with any program (Etcher, Raspberry Pi Imager, `dd`): the first start finds the old `/home` and keeps
it. Wi-Fi networks and Bluetooth pairings have to be set up again, and on an H700 the model in `model.txt`.

- On cards under about 12 GB everything is on one partition, and a new image erases it all.
- To start with an empty `/home` instead, run this on the device before you write the card:
  `sudo e2label /dev/disk/by-partlabel/teknix-homepart old`. Writing an image does not erase your files, so do not give a
  card away without erasing all of it.

**RP4 Pro:** writing the card with any of those programs erases `/home` too. Use `write-card.sh` below.

**From a Linux computer with this repo**, for every device:

```
sudo builder/write-card.sh --keep-home <board> /dev/<card>
```

It also keeps Wi-Fi networks, Bluetooth pairings, SSH keys, the hostname, the time zone and the model. Packages you
installed and settings you changed in `/etc` are not kept. On the RP4 Pro the new system goes next to the old one and
`/home` is not touched; to go back, put a file named `teknix-system` with the old version in it on `RP4BOOT`.

### Older cards: RG DS and Anbernic H700 images up to 20270101

These have `/home` on the system's partition, so a new image erases it. Once, on a Linux computer:

1. With the old card in: mount its last partition and copy `/home` off as root, for example
   `sudo rsync -aHAX /mnt/home/alarm/ ~/teknix-home/`.
2. Write the new image, and start the device once with it, so that it makes the home partition. Turn it off.
3. Mount the card's `teknix-homepart` partition and copy it back: `sudo rsync -aHAX ~/teknix-home/ /mnt/alarm/`.

## Cards written from 20270101

That image had its scripts, settings and some cores copied in, so pacman does not know about them yet. Run
Tools > Update System, then once, over SSH or in a terminal, with the name for your device:

```
sudo pacman -S --overwrite '*' teknix-system-rp4pro          # or teknix-system-rgds, teknix-system-anbernic-h700
```

Then restart. From then on Update System does everything. Tested on copies of the 20270101 images.

## For developers

The recipes are in [teknix-packages](https://github.com/Yuki-init/teknix-packages). After a change in `base/`, `profiles/` or
`boards/`: commit, set `_commit` and the version in `teknix-system/PKGBUILD`, `./build.sh -r teknix-system`, try it on a
device, push, then `./repo.sh publish`. The image builder stops when the package is not the tree it builds from
(`TEKNIX_DEV=1` copies the tree over it, for trying things out). New cores: `libretro-buildbot/update.sh`.
