#!/bin/bash
# [laptop, root] Writes a board's whole-card image (out/<board>/teknix-<board>.img) to an SD card and checks it.
# Usage: sudo builder/write-card.sh [--yes] [--keep-home] <board> /dev/<card>        ERASES the card.
#   --keep-home  puts the new system on a TekNix card and keeps its /home (games, saves, settings), and from the old
#                system: Wi-Fi networks, Bluetooth pairings, ssh keys, hostname, time zone, model.txt's model.
#                Packages and settings in /etc that you added are not kept. Nothing is written if the card has no
#                home that can be kept. How depends on the card's layout:
#                  a home partition (boards with SYSTEM_GB)  everything in front of it is replaced
#                  btrfs (rp4pro)  the new system goes next to the old one, which stays: see docs/updates.md
#   --yes        no question before writing (for a shell that cannot answer one); the checks still run
# A backup of /home first is still a good idea: cards fail.
set -euo pipefail
T=$(cd "$(dirname "$0")/.." && pwd)
YES=0 KEEP=0
while :; do case ${1:-} in --yes) YES=1; shift ;; --keep-home) KEEP=1; shift ;; *) break ;; esac; done
BOARD=${1:?usage: write-card.sh [--yes] [--keep-home] <board> /dev/<card>}; DEV=${2:?usage: write-card.sh [--yes] [--keep-home] <board> /dev/<card>}
IMG=$T/out/$BOARD/teknix-$BOARD.img
[ -f "$IMG" ] || { echo "no $IMG: make $BOARD-image"; exit 1; }
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)"; exit 1; }
[ -b "$DEV" ] || { echo "$DEV is not a block device"; exit 1; }
name=$(basename "$DEV")
[ -f "/sys/block/$name/size" ] || { echo "$DEV is not a whole disk"; exit 1; }
# loop devices: for tests on a file
[ "$(cat /sys/block/$name/removable 2>/dev/null)" = 1 ] || case $name in mmcblk*|loop*) ;; *) echo "$DEV is not removable: refusing"; exit 1 ;; esac
lsblk -no MOUNTPOINTS "$DEV" | grep -q . && { echo "$DEV has mounted partitions: unmount them first"; lsblk "$DEV"; exit 1; }
size=$(stat -c %s "$IMG"); cap=$(( $(cat /sys/block/$name/size) * 512 ))
SYSTEM_GB=$(. "$T/boards/$BOARD/board.conf" >/dev/null 2>&1; echo "${SYSTEM_GB:-}")
ROOT_FS=$(. "$T/boards/$BOARD/board.conf" >/dev/null 2>&1; echo "${ROOT_FS:-ext4}")
part() { case $DEV in *[0-9]) echo "${DEV}p$1" ;; *) echo "$DEV$1" ;; esac; }

# temporary mounts, and the old system's settings (they hold keys: in memory, for root only), gone however this ends
M=$(mktemp -d /run/teknix-card.XXXXXX); chmod 700 "$M"; mkdir "$M"/{old,new,boot,img}; LOOP=
cleanup() { for m in old new boot img; do umount "$M/$m" 2>/dev/null || true; done; [ -z "$LOOP" ] || losetup -d "$LOOP" 2>/dev/null || true; rm -rf --one-file-system "$M"; }
trap cleanup EXIT

# what --keep-home takes from the old system; /var and /root are only on the card's old root on the ext4 boards
SETTINGS="etc/hostname etc/localtime etc/machine-id etc/NetworkManager/system-connections"
VAR_SETTINGS="var/lib/iwd var/lib/bluetooth var/lib/tailscale var/lib/teknix/home-card root/.ssh"
save_settings() { # <old root> <names...>
  local r=$1 l=() x; shift
  for x in "$@"; do [ ! -e "$r/$x" ] && [ ! -L "$r/$x" ] || l+=("$x"); done
  for x in "$r"/etc/ssh/ssh_host_*; do [ ! -f "$x" ] || l+=("${x#"$r"/}"); done
  tar -C "$r" --numeric-owner --xattrs -cf "$M/settings.tar" "${l[@]}"
}
restore_settings() { tar -C "$1" --numeric-owner --xattrs --no-overwrite-dir -xpf "$M/settings.tar"; }

confirm() {
  [ $YES = 1 ] && return
  read -rp "$1 Type yes: " a || { echo "no answer: nothing written (use --yes)"; exit 1; }
  [ "$a" = yes ] || { echo "nothing written"; exit 1; }
}
lsblk -o NAME,SIZE,MODEL,LABEL "$DEV"

# --- btrfs: the new system as another system/<version> on the card, next to the old; @home and @var stay (docs/immutable.md)
if [ $KEEP = 1 ] && [ "$ROOT_FS" = btrfs ]; then
  command -v rsync >/dev/null || { echo "--keep-home needs rsync"; exit 1; }
  P=$(lsblk -lnpo NAME,FSTYPE,LABEL "$DEV" | awk '$2=="btrfs" && $3=="rp4root"{print $1; exit}')
  [ -n "$P" ] || { echo "$DEV has no TekNix btrfs system: nothing written"; exit 1; }
  I=$T/out/$BOARD/teknix-$BOARD-root.btrfs; V=$(cat "$T/out/$BOARD/teknix-$BOARD-root.version")
  (cd "$T/out/$BOARD" && sha256sum -c --quiet "$(basename "$I").sha256") && echo "image checksum ok"
  # btrfs takes two filesystems with one id for the same one: never mount both
  [ "$(blkid -p -s UUID -o value "$I")" != "$(blkid -p -s UUID -o value "$P")" ] || { echo "this card was written from this very image: nothing to do"; exit 1; }
  O=noatime,compress=zstd:3,subvolid=5
  mount -t btrfs -o "$O" "$P" "$M/old"
  for x in @home @var system; do [ -d "$M/old/$x" ] || { echo "no $x on the card: nothing written"; exit 1; }; done
  [ ! -e "$M/old/system/$V" ] || { echo "system $V is on the card already: nothing written"; exit 1; }
  D=$(cat "$M/old/system/default" 2>/dev/null || true)
  [ -n "$D" ] && [ -d "$M/old/system/$D/usr" ] || { echo "the card's system/default names no system: nothing written"; exit 1; }
  free=$(df -B1 --output=avail "$M/old" | tail -1); need=$(( $(stat -c %s "$I") * 13 / 10 ))
  [ "$free" -gt "$need" ] || { echo "the card has $((free / 1048576)) MB free, the new system needs $((need / 1048576)) MB: nothing written"; exit 1; }
  echo "systems on the card: $(ls "$M/old/system" | grep -v '^default$' | tr '\n' ' ')(starts $D)"
  confirm "Add TekNix $V for $BOARD to $DEV and start it from now on? /home stays."
  mount -t btrfs -o loop,ro,subvolid=5 "$I" "$M/img"
  S=$M/img/system/$V; N=$M/old/system/.new-$V
  [ ! -e "$N" ] || btrfs subvolume delete "$N" >/dev/null         # left by a run that was stopped
  btrfs subvolume create "$N" >/dev/null
  rsync -aHAX --numeric-ids "$S/" "$N/"
  # read it back from the card, not from memory
  sync; umount "$M/old"; echo 1 > /proc/sys/vm/drop_caches; mount -t btrfs -o "$O" "$P" "$M/old"
  echo "reading back..."
  d=$(rsync -aHAXnci --numeric-ids --delete "$S/" "$N/")
  [ -z "$d" ] || { echo "ERROR: the new system does not match the image; the card still starts $D:"; echo "$d" | head; btrfs subvolume delete "$N" >/dev/null; exit 1; }
  echo "the new system matches the image"
  save_settings "$M/old/system/$D" $SETTINGS; restore_settings "$N"
  mv "$N" "$M/old/system/$V"; sync
  echo "$V" > "$M/old/system/default.new"; mv "$M/old/system/default.new" "$M/old/system/default"; sync
  echo "starts $V from now on; $D stays on the card (to go back: write $D to system/default, or to a file teknix-system on RP4BOOT)"
  B=$(lsblk -lnpo NAME,LABEL "$DEV" | awk '$2=="RP4BOOT"{print $1; exit}')
  if [ -n "$B" ] && mount -t vfat -o ro "$B" "$M/boot"; then
    [ ! -f "$M/boot/teknix-system" ] || echo "NOTE: teknix-system on RP4BOOT chooses $(tr -d '\r\n' < "$M/boot/teknix-system"): delete that file to start $V"
  fi
  k() { ls "$1/usr/lib/modules" | xargs; }
  [ -d "$M/old/system/$D/usr/lib/modules/$(k "$M/old/system/$V")" ] ||
    echo "NOTE: the new system is for another kernel ($(k "$M/old/system/$V"), was $(k "$M/old/system/$D")): flash out/$BOARD/teknix-$BOARD-boot_b.img to boot_b first"
  sync; echo "done: put the card in the device and power it on"; exit 0
fi

[ "$cap" -ge "$size" ] || { echo "$DEV is smaller than the image"; exit 1; }
# --- where a home partition is on the card: behind the image's last (root) partition once that has grown to SYSTEM_GB
HOME_AT=0 HAS_HOME=0
if [ -n "$SYSTEM_GB" ]; then
  rootn=$(sfdisk -d "$IMG" | grep -c 'start='); rootat=$(sfdisk -d "$IMG" | sed -n 's/.*start= *\([0-9]*\),.*/\1/p' | tail -1)
  HOME_AT=$(( (rootat + SYSTEM_GB * 2097152) * 512 ))
  [ "$size" -le "$HOME_AT" ] || { echo "the image does not fit in $SYSTEM_GB GB (SYSTEM_GB in board.conf)"; exit 1; }
  [ "$HOME_AT" -ge "$cap" ] || [ "$(blkid -p -O "$HOME_AT" -s LABEL -o value "$DEV" 2>/dev/null)" != teknix-homepart ] || HAS_HOME=1
fi
if [ $KEEP = 1 ]; then
  [ $HAS_HOME = 1 ] || { echo "$DEV has no TekNix home partition to keep (older cards have /home on the system's"
    echo "partition: copy it off first, see docs/updates.md): nothing written"; exit 1; }
  # the old system: same start, or there would be no home where it is
  mount -t ext4 -o ro "$(part "$rootn")" "$M/old" || { echo "cannot read the old system for its settings: nothing written"; exit 1; }
  save_settings "$M/old" $SETTINGS $VAR_SETTINGS; umount "$M/old"
  MODEL=
  if [ "$rootn" = 2 ] && mount -t vfat -o ro "$(part 1)" "$M/boot"; then
    MODEL=$(sed -n 's/^model=\([a-z0-9-]*\).*/\1/p' "$M/boot/model.txt" 2>/dev/null | tail -1); umount "$M/boot"
  fi
  confirm "Replace the system on $DEV with TekNix for $BOARD? /home stays."
  echo "replacing the system on $DEV, keeping /home"
else
  [ $HAS_HOME = 0 ] || echo "This card has a TekNix home partition: it will be ERASED (--keep-home keeps it)."
  confirm "Erase $DEV ($(( cap / 1000000000 )) GB) and write TekNix for $BOARD?"
  echo "erasing $DEV ($(( cap / 1000000000 )) GB) for TekNix on $BOARD"
fi
(cd "$T/out/$BOARD" && sha256sum -c --quiet "teknix-$BOARD.img.sha256") && echo "image checksum ok"
# hold udev off the card until it is verified: udev leaves a locked disk alone and handles it once unlocked, so the
# desktop cannot auto-mount (and so change) the new filesystems in between. Mounting btrfs read-write writes to it,
# and even FAT sets a dirty flag (2026-12-27: a read-back failed that way).
exec 9<"$DEV"; flock -x 9
# without --keep-home an old home must not come back at the first start (teknix-home-partition looks for one there)
[ $KEEP = 1 ] || [ $HAS_HOME = 0 ] || dd if=/dev/zero of="$DEV" bs=1M count=4 seek="$HOME_AT" oflag=seek_bytes conv=fsync,notrunc status=none
dd if="$IMG" of="$DEV" bs=4M conv=fsync,notrunc status=progress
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
if [ $KEEP = 1 ]; then
  # the device puts the home partition back in the table at its first start (teknix-home-partition)
  [ "$(blkid -p -O "$HOME_AT" -s LABEL -o value "$DEV")" = teknix-homepart ] || { echo "ERROR: the home partition is gone"; exit 1; }
  mount -t ext4 "$(part "$rootn")" "$M/new"; restore_settings "$M/new"; umount "$M/new"
  if [ -n "$MODEL" ]; then
    mount -t vfat "$(part 1)" "$M/boot"; sed -i "s/^model=[a-z0-9-]*/model=$MODEL/" "$M/boot/model.txt"; umount "$M/boot"; echo "model.txt: $MODEL"
  fi
  echo "/home and the old system's settings kept: $(tar -tf "$M/settings.tar" | grep -cv '/$') files"
fi
exec 9<&-
sync; echo "done: put the card in the device and power it on"
