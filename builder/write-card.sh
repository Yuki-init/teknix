#!/bin/bash
# [laptop, root] Writes a board's whole-card image (out/<board>/teknix-<board>.img) to an SD card and checks it.
# Usage: sudo builder/write-card.sh [--yes] <board> /dev/<card>        ERASES the card.
#   --yes  no question before writing (for a shell that cannot answer one); the checks still run
set -euo pipefail
T=$(cd "$(dirname "$0")/.." && pwd)
YES=0; [ "${1:-}" = --yes ] && { YES=1; shift; }
BOARD=${1:?usage: write-card.sh <board> /dev/<card>}; DEV=${2:?usage: write-card.sh <board> /dev/<card>}
IMG=$T/out/$BOARD/teknix-$BOARD.img
[ -f "$IMG" ] || { echo "no $IMG: make $BOARD-image"; exit 1; }
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)"; exit 1; }
[ -b "$DEV" ] || { echo "$DEV is not a block device"; exit 1; }
name=$(basename "$DEV")
[ "$(cat /sys/block/$name/removable 2>/dev/null)" = 1 ] || case $name in mmcblk*) ;; *) echo "$DEV is not removable: refusing"; exit 1 ;; esac
lsblk -no MOUNTPOINTS "$DEV" | grep -q . && { echo "$DEV has mounted partitions: unmount them first"; lsblk "$DEV"; exit 1; }
size=$(stat -c %s "$IMG"); cap=$(( $(cat /sys/block/$name/size) * 512 ))
[ "$cap" -ge "$size" ] || { echo "$DEV is smaller than the image"; exit 1; }
lsblk -o NAME,SIZE,MODEL,LABEL "$DEV"
if [ $YES = 0 ]; then
  read -rp "Erase $DEV ($(( cap / 1000000000 )) GB) and write TekNix for $BOARD? Type yes: " a || { echo "no answer: nothing written (use --yes)"; exit 1; }
  [ "$a" = yes ] || { echo "nothing written"; exit 1; }
fi
echo "erasing $DEV ($(( cap / 1000000000 )) GB) for TekNix on $BOARD"
(cd "$T/out/$BOARD" && sha256sum -c --quiet "teknix-$BOARD.img.sha256") && echo "image checksum ok"
# hold udev off the card until it is verified: udev leaves a locked disk alone and handles it once unlocked, so the
# desktop cannot auto-mount (and so change) the new filesystems in between. Mounting btrfs read-write writes to it,
# and even FAT sets a dirty flag (2026-12-27: a read-back failed that way).
exec 9<"$DEV"; flock -x 9
dd if="$IMG" of="$DEV" bs=4M conv=fsync status=progress
# the backup GPT belongs at the end of the card, not of the image
sfdisk -q --lock=no --relocate gpt-bak-std "$DEV"; partprobe "$DEV" 2>/dev/null || true
# in case something mounted them anyway (a desktop that ignores the lock): unmount before reading back
udevadm settle 2>/dev/null || true; sleep 2
for p in $(lsblk -lnpo NAME "$DEV" | tail -n +2); do umount "$p" 2>/dev/null && echo "unmounted $p (auto-mounted)"; done
echo "reading back..."
# everything after the partition table (the first 34 sectors, which the backup move rewrites) must match the image
skip=$((34 * 512))
if [ "$(tail -c +$((skip + 1)) "$IMG" | sha256sum | cut -d' ' -f1)" = \
     "$(head -c "$size" "$DEV" | tail -c +$((skip + 1)) | sha256sum | cut -d' ' -f1)" ]; then
  echo "card matches the image"
else
  echo "ERROR: the card does not match the image: write it again, or try another card"; exit 1
fi
sfdisk -q --lock=no --verify "$DEV" && echo "partition table ok"
exec 9<&-
sync; echo "done: put the card in the device and power it on"
