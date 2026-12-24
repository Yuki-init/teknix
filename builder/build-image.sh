#!/bin/bash
# [aarch64 host, no root, network] Builds a board's TekNix root filesystem image from this repo, generalised from the
# RP4 project's 36-build-card-image.sh. Usage: builder/build-image.sh <board>   (make <board>-image)
#
# Layers, in order (a later layer's file wins):
#   base/                 packages.txt, local-packages.txt, overlay/ (system), home/ (user alarm)
#   profiles/<p>/         the same, for each profile in the board's PROFILES, plus image.sh hooks
#   boards/<board>/       the same, plus board.conf and image.sh hooks
# The user's home starts from /etc/skel (Omarchy's, on desktop boards), then gets the layers' home/ folders.
#
# Hooks (functions in a layer's image.sh, all optional; run in the order base, profiles, board):
#   host_prepare   on the host before the build namespace: downloads, compiling tools (has the network and cc)
#   install_files  in the namespace after the packages: files that are not packages (modules, GPU drivers, firmware)
#   configure      after the overlays and the common services: system settings, the layer's services
#   user_setup     after the user's home is in place, as root; as_alarm runs a command as the user
# In a hook, $L is the layer's folder.
# Helpers for hooks: in_root <cmd> (chroot), as_alarm <cmd>, put <dir> <dest> [uid] (copy a tree as root or uid),
# pac <pacman args>, list <file> (names in a package list), $R (the tree), $H (the user's home), $W (work dir).
#
# Left out on purpose: ROMs, BIOS, saves, Wi-Fi networks, Bluetooth pairings, ssh host keys (made at first boot).
# Output: out/<board>/teknix-<board>-root.ext4 (+ .sha256, + .packages: the exact versions this build got).
#   KEEP_TREE=1 keeps the tree in work/rootfs-<board>.
#   TEKNIX_AUTHORIZED_KEYS  file of ssh public keys for root and alarm. sshd is key-only: without it, no ssh login.
set -euo pipefail
T=$(cd "$(dirname "$0")/.." && pwd)
BOARD=${1:?usage: build-image.sh <board>}
BD=$T/boards/$BOARD; [ -f "$BD/board.conf" ] || { echo "no board $BOARD"; exit 1; }
. "$BD/board.conf"
W=$T/work; R=$W/rootfs-$BOARD; OUT=$T/out/$BOARD; PKG=${TEKNIX_PACKAGES:-$(cd "$T/.." && pwd)/teknix-packages/out}; mkdir -p "$W" "$OUT"
[ -d "$PKG" ] || { echo "no built packages at $PKG (the teknix-packages repo; set TEKNIX_PACKAGES)"; exit 1; }
TARBALL=${TARBALL:-$W/dl/ArchLinuxARM-aarch64-latest.tar.gz}
TARBALL_SHA256=${TARBALL_SHA256:-42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319}
ROOT_LABEL=${ROOT_LABEL:-teknix}; IMAGE_SIZE=${IMAGE_SIZE:-32G}; TIMEZONE=${TIMEZONE:-Europe/London}
LAYERS=("$T/base"); for p in $PROFILES; do LAYERS+=("$T/profiles/$p"); done; LAYERS+=("$BD")

# hooks: each layer's image.sh defines <name>; renamed per layer so they don't overwrite each other
HOOKS=(); HOOK_NAMES="host_prepare install_files configure user_setup"
for l in "${LAYERS[@]}"; do
  [ -f "$l/image.sh" ] || continue
  id=$(echo "${l#"$T"/}" | tr -c 'a-zA-Z0-9\n' _)
  for h in $HOOK_NAMES; do unset -f $h; done
  . "$l/image.sh"
  for h in $HOOK_NAMES; do
    declare -F $h >/dev/null || continue
    eval "${id}__$h() { L=\"$l\"; $(declare -f $h | tail -n +2); }"; HOOKS+=("$h:${id}__$h")
  done
  for h in $HOOK_NAMES; do unset -f $h; done
done
run_hooks() { local e; for e in "${HOOKS[@]}"; do [ "${e%%:*}" = "$1" ] && { echo "-- $1: ${e#*:}"; "${e#*:}"; }; done; return 0; }
list() { sed 's/#.*//' "$1" | awk 'NF{print $1}'; }

if [ "${2:-}" != --inner ]; then
  [ "$(uname -m)" = aarch64 ] || { echo "needs an aarch64 host"; exit 1; }
  [ -f "$TARBALL" ] || { echo "no Arch Linux ARM tarball at $TARBALL (set TARBALL)"; exit 1; }
  run_hooks host_prepare
  exec unshare --map-auto --map-root-user --mount --pid --uts --ipc --fork --kill-child "$0" "$BOARD" --inner
fi

echo "$TARBALL_SHA256  $TARBALL" | sha256sum -c --quiet
LOCAL=()
for l in "${LAYERS[@]}"; do
  [ -f "$l/local-packages.txt" ] || continue
  while read -r n; do
    f=$(ls -t "$PKG/$n"-[0-9]*-*.pkg.tar.* 2>/dev/null | grep -v '\.sig$' | head -1 || true)
    [ -n "$f" ] || { echo "missing local package $n in $PKG (${l#"$T"/}/local-packages.txt)"; exit 1; }
    LOCAL+=("/run/pkgs/$(basename "$f")")
  done < <(list "$l/local-packages.txt")
done
rm -rf "$R"; mkdir -p "$R"; chmod 755 "$R"
bsdtar -xpf "$TARBALL" -C "$R"

# --- chroot: own /proc and /dev, the host's /sys (sysfs needs its own net namespace, and the build needs the network),
#     the host's DNS only while building
mount --bind "$R" "$R"; mount -t proc proc "$R/proc"; mount --rbind /sys "$R/sys"; mount -t tmpfs -o mode=755 tmpfs "$R/dev"; mount -t tmpfs -o mode=755 tmpfs "$R/run"; mount -t tmpfs tmpfs "$R/tmp"
for n in null zero full random urandom tty; do touch "$R/dev/$n"; mount --bind /dev/$n "$R/dev/$n"; done
mkdir "$R/dev/pts" "$R/dev/shm"; mount -t devpts devpts "$R/dev/pts" -o newinstance,ptmxmode=0666; ln -s pts/ptmx "$R/dev/ptmx"
ln -s /proc/self/fd "$R/dev/fd"
mkdir "$R/run/pkgs"; mount --bind "$PKG" "$R/run/pkgs"
mv "$R/etc/resolv.conf" "$R/etc/resolv.conf.image" 2>/dev/null || true; cp -L /etc/resolv.conf "$R/etc/resolv.conf"
in_root() { env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/bin HOME=/root LANG=C.UTF-8 SYSTEMD_OFFLINE=1 chroot "$R" "$@"; }
# overlays belong to root (or the user), whoever owns them in the repo
put() { tar -C "$1" --owner="${3:-0}" --group="${3:-0}" --numeric-owner "${@:4}" -cf - . | tar -C "$2" --numeric-owner --no-overwrite-dir -xpf -; }
LOG=$OUT/pacman.log; : > "$LOG"
pac() { in_root pacman --noconfirm "$@" >> "$LOG" 2>&1 || { grep -iE 'error|conflict|warning' "$LOG" | tail -20; exit 1; }; }

# --- packages: [omarchy] above the Arch repos (as on Omarchy aarch64); [teknix] goes above it once it exists
in_root pacman-key --init >/dev/null 2>&1; in_root pacman-key --populate archlinuxarm >/dev/null 2>&1
grep -q '^\[omarchy\]' "$R/etc/pacman.conf" || sed -i '0,/^\[core\]/s//# Omarchy first (as on Omarchy aarch64): a package it also publishes comes from Omarchy.\n[omarchy]\nServer = https:\/\/pkgs.omarchy.org\/edge\/$arch\n\n[core]/' "$R/etc/pacman.conf"
# omarchy-keyring is signed with a key it carries: fetch it unchecked, trust its keyring files, then install it checked
sed '/^\[omarchy\]/a SigLevel = Never' "$R/etc/pacman.conf" > "$R/tmp/pacman-nosig.conf"
pac -Sy; pac -Sw --config /tmp/pacman-nosig.conf omarchy-keyring
K=$(ls "$R"/var/cache/pacman/pkg/omarchy-keyring-*.pkg.tar.* | grep -v '\.sig$' | head -1)
tar -C "$R" -xf "$K" usr/share/pacman/keyrings; in_root pacman-key --populate omarchy >/dev/null 2>&1
rm -f "$R"/usr/share/pacman/keyrings/omarchy{.gpg,-revoked,-trusted}
pac -S omarchy-keyring
# the tarball's kernel and initramfs tools; each board brings its own kernel (KERNEL_FAMILY)
pac -Rdd linux-aarch64 mkinitcpio mkinitcpio-busybox
PKGS=(); for l in "${LAYERS[@]}"; do [ -f "$l/packages.txt" ] && PKGS+=($(list "$l/packages.txt")); done
echo "installing ${#PKGS[@]} packages from the repos (log: ${LOG#"$T"/})"
# overwrite: libretro-core-info and libretro-pcsx-rearmed both ship an .info file
pac -Syu --needed --overwrite '/usr/share/libretro/info/*' "${PKGS[@]}"
[ ${#LOCAL[@]} = 0 ] || pac -U --needed "${LOCAL[@]}"
# the board, for the About box, teknix-update and the hooks below
install -Dm644 "$BD/board.conf" "$R/etc/teknix/board.conf"
run_hooks install_files

# --- system configuration
echo "$BOARD" > "$R/etc/hostname"; ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$R/etc/localtime"
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' "$R/etc/locale.gen"; in_root locale-gen >/dev/null; echo LANG=en_US.UTF-8 > "$R/etc/locale.conf"
rm -f "$R"/etc/systemd/network/{en,eth}.network          # NetworkManager runs the network; a board adds its USB gadget
for l in "${LAYERS[@]}"; do [ -d "$l/overlay" ] && put "$l/overlay" "$R"; done
# services every board runs; a layer enables its own in its configure hook
in_root systemctl enable systemd-networkd systemd-resolved systemd-timesyncd sshd seatd iwd NetworkManager avahi-daemon bluetooth \
  power-profiles-daemon teknix-powerkey 2>&1 | grep -vi created || true
in_root systemctl disable greetd wpa_supplicant 2>/dev/null || true
in_root systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service 2>/dev/null
run_hooks configure
in_root pacman -Q > "$OUT/teknix-$BOARD-root.packages"
echo "packages: $(wc -l < "$OUT/teknix-$BOARD-root.packages") (exact versions in ${OUT#"$T"/}/teknix-$BOARD-root.packages)"

# --- user alarm
H=$R/home/alarm
for g in seat video input render audio; do in_root gpasswd -a alarm $g >/dev/null; done
mkdir -p "$R/var/lib/systemd/linger"; touch "$R/var/lib/systemd/linger/alarm"
put "$R/etc/skel" "$H" 1000
for l in "${LAYERS[@]}"; do [ -d "$l/home" ] && put "$l/home" "$H" 1000; done
if [ -n "${TEKNIX_AUTHORIZED_KEYS:-}" ]; then
  for d in "$H" "$R/root"; do mkdir -p "$d/.ssh"; sed 's/\r$//' "$TEKNIX_AUTHORIZED_KEYS" > "$d/.ssh/authorized_keys"; chmod 700 "$d/.ssh"; chmod 600 "$d/.ssh/authorized_keys"; done
else
  echo "no TEKNIX_AUTHORIZED_KEYS: the image has no ssh keys (sshd is key-only)"
fi
in_root chown -R alarm:alarm /home/alarm
as_alarm() { in_root runuser -u alarm -- env -i HOME=/home/alarm USER=alarm LOGNAME=alarm SHELL=/bin/bash LANG=en_US.UTF-8 \
  PATH=/usr/local/bin:/usr/bin OMARCHY_PATH=/usr/share/omarchy "$@"; }
run_hooks user_setup
# teknix-branding's hook ran when it was installed, before the board and the user existed: run it again
[ -x "$R/usr/bin/teknix-rebrand" ] && { in_root teknix-rebrand >> "$LOG" 2>&1 || echo "teknix-rebrand: exit $?, see ${LOG#"$T"/}"; }

# --- made per device at first boot
rm -f "$R"/etc/ssh/ssh_host_*; : > "$R/etc/machine-id"
rm -rf "$R"/var/cache/pacman/pkg/*; rm -f "$R/var/log/pacman.log"
in_root gpgconf --homedir /etc/pacman.d/gnupg --kill all 2>/dev/null || true
rm -f "$R/etc/resolv.conf"; mv "$R/etc/resolv.conf.image" "$R/etc/resolv.conf" 2>/dev/null || true

# --- image
umount -l "$R"; rm -rf "$R"/{dev,run,tmp,proc,sys}/* 2>/dev/null || true; chmod 1777 "$R/tmp"
I=$OUT/teknix-$BOARD-root.ext4; rm -f "$I"; truncate -s "$IMAGE_SIZE" "$I"
mkfs.ext4 -q -F -L "$ROOT_LABEL" -d "$R" "$I"
e2fsck -fy "$I" >/dev/null 2>&1 || [ $? -le 1 ]
resize2fs -M "$I" >/dev/null 2>&1
eval "$(dumpe2fs -h "$I" 2>/dev/null | awk -F: '/^Block size/{print "BS="$2+0}/^Block count/{print "BC="$2+0}')"
truncate -s $((BS*BC)) "$I"; e2fsck -fn "$I" 2>&1 | tail -1
[ "${KEEP_TREE:-0}" = 1 ] || rm -rf "$R"
(cd "$OUT" && sha256sum "$(basename "$I")" | tee "$(basename "$I").sha256"); ls -la "$I"
