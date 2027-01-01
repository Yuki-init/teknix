# Releases

A release is a set of SD card images built on the same day. Its version is that day, YYYYMMDD (UTC), and it is also
the git tag (`v20261227`). The images record it as `IMAGE_VERSION` in `/usr/lib/os-release`.

| Version | Images | Notes |
|---|---|---|
| [20270101](20270101.md) | Retroid Pocket 4 Pro, Anbernic RG DS, Anbernic H700 | the RG DS is new; the same shortcuts on every device |
| [20261227](20261227.md) | Anbernic H700 (20261226), Retroid Pocket 4 Pro | first release |

## Making one

1. Build the images: `make <board>-image` for each board of the release. `TEKNIX_VERSION=YYYYMMDD` overrides the
   day. Images built on different days can share a release: each keeps its own version in its file names, and
   `TEKNIX_RELEASE=YYYYMMDD` names the release (the newest build's day).
2. Write a card from each image (`sudo builder/write-card.sh <board> /dev/<card>`) and start a device from it.
   An image that has not started on its hardware is not released.
3. `make release RELEASE="<board>..."` puts the release files in `out/release/<version>/`:
   `teknix-<board>-<version>.img.xz`, `.packages` (the exact package versions), the boot_b kernel for the RP4 Pro, and
   `SHA256SUMS`. An `.img.xz` over GitHub's 2 GiB limit is split into `.part1`, `.part2`, ...; `SHA256SUMS` checks
   the parts and the joined file. It first checks
   that each compressed image decompresses to the image that was built.
4. Write `docs/releases/<version>.md` (the template is the last release's notes), and add it to the table above.
5. Tag and publish:
   ```
   git tag -a v<version> -m "TekNix <version>" && git push origin v<version>
   gh release create v<version> --title "TekNix <version>" --notes-file docs/releases/<version>.md out/release/<version>/*
   ```

## What a release image must never contain

- **Proprietary firmware.** For example, the RP4 Pro's MediaTek Wi-Fi/Bluetooth and Awinic speaker files. Such boards
  copy it from the device itself.
- **Anything personal.** SSH keys, Wi-Fi networks, ROMs, BIOS files, saves. The build leaves these out (see
  `builder/build-image.sh`); check the `.packages` list and the image before publishing.
- **Community SimpleMenu themes.** Most have no licence, so the Tools > SimpleMenu Themes downloader fetches them on
  the device.

Each device makes its own SSH host keys and machine ID at first boot.
