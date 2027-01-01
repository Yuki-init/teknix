# Updates

Tools > Update System (`teknix-update`) runs pacman, and pacman updates everything TekNix puts on a device:

| What | Package |
|---|---|
| TekNix's scripts, services and settings | `teknix-system-rp4pro`, `-rgds` or `-anbernic-h700` |
| RetroArch and most of its cores | `retroarch`, `libretro-*` (Arch Linux ARM) |
| Cores from the libretro buildbot | `libretro-*-buildbot` |
| Game menus, patched gamescope and MangoHud, wallpapers, optional components | their own packages in `[teknix]` |

Two things are not updated this way:

- **PortMaster** and its ports: PortMaster updates those itself.
- **The kernel**, its modules and the RP4 Pro's GPU driver: they come with an image.

Settings you changed in `/etc/teknix` and similar files stay as they are. When an update brings a new version of one, pacman
puts it next to yours as `<file>.pacnew`. Settings in your home folder (RetroArch's, for example) are yours from the start and
are never changed. A core you put in `~/.config/retroarch/cores` yourself is used instead of the packaged one.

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
