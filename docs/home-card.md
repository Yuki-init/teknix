# A second SD card for /home

For devices with a second card slot (RG35XX H and SP, RGB30) or with TekNix on their internal storage (RG DS):
Tools > SD Card puts a second SD card over `/home` with overlayfs.

- **Reading:** the files on the device and on the card show as one home folder. Where both have a file, the card's is
  used.
- **Writing:** everything new or changed goes to the card, saves and settings too. The device's own `/home` is not
  changed, so deleting one of its games hides it but frees no space there.
- **Without the card** the device starts with its own `/home`, as it was before the card, and with whatever was added
  while the card was out. The same happens when the card fails its check at the start (`/run/teknix/home-card.state`).
- **Do not take the card out while the device is on.** Turn it off first.

The card is erased when it is set up: it needs ext4 (label `teknix-home`), because FAT and exFAT cannot hold the owners,
permissions and deletions an overlay needs. Windows and macOS cannot open it: copy games over the network or USB.
Only SD cards are offered, never eMMC or the card the system runs from, and only the very card that was shown.

One card is chosen, by its filesystem's id, in `/var/lib/teknix/home-card`; any other card is left alone. A choice
takes effect at the next start. A card set up on another TekNix device can be used as it is ("Use this card"): that
device's settings come with it.

Parts: `teknix-home-card` (the script), `teknix-home-card.service` (mounts it before `local-fs.target`),
`teknix-home-card@.service` with a polkit rule (what the Tools page may ask for). The layers are in `/run/teknix/home`,
for root: `internal/` and `card/teknix-home/upper/`. `index`, `metacopy` and `redirect_dir` stay off, as the kernel
asks when the lower side may change while the overlay is not mounted.
