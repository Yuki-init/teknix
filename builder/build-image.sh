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
# Output: out/<board>/teknix-<board>-root.ext4 (+ .sha256, + .packages: the exact versions this build got), and
#   teknix-<board>.version (YYYYMMDD; TEKNIX_VERSION overrides).
#   BOOT_METHOD=uboot-extlinux boards also get out/<board>/teknix-<board>.img, the whole SD card: GPT, U-Boot (make
#   <board>) at UBOOT_OFFSET_KB, the root partition from 16 MiB with the kernel family's Image, DTB and extlinux.conf.
#   BOOT_METHOD=uboot-script: the same card with a FAT boot partition first (BOOT_MB, mounted at /boot): Image, every
#   device tree in DTBS, the board's boot.cmd as boot.scr, and model.txt (model=MODEL_DEFAULT) naming the one boot.scr
#   loads (DTB_PREFIX<model>.dtb): one image for every model of a family, set from any computer.
#   in /boot (make <family>-kernel first). The root partition grows to fill the card at first boot (systemd-repart).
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
KOUT=${KOUT:-$T/out/kernel-$KERNEL_FAMILY}   # boards with their own kernel build (rp4pro) set it in board.conf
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
  if [ "${BOOT_METHOD#uboot-}" != "$BOOT_METHOD" ]; then
    [ -f "$KOUT/Image" ] || { echo "no kernel in ${KOUT#"$T"/}: make $KERNEL_FAMILY-kernel"; exit 1; }
    [ -f "$OUT/$UBOOT_IMAGE" ] || { echo "no U-Boot in ${OUT#"$T"/}: make $BOARD"; exit 1; }
    # the root partition's id, for root= and fstab; new for every build
    export ROOT_PARTUUID=$(cat /proc/sys/kernel/random/uuid)
    [ "$BOOT_METHOD" = uboot-script ] && export BOOT_PARTUUID=$(cat /proc/sys/kernel/random/uuid)
  fi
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
# the layers' overlays, board.conf and home files come as the package teknix-system-<board> (teknix-packages/teknix-system),
# so that pacman updates them on the device
SYS=$(ls -t "$PKG/teknix-system-$BOARD"-[0-9]*-*.pkg.tar.* 2>/dev/null | grep -v '\.sig$' | head -1 || true)
[ -n "$SYS" ] || { echo "missing teknix-system-$BOARD in $PKG (teknix-packages: ./build.sh -r teknix-system)"; exit 1; }
LOCAL+=("/run/pkgs/$(basename "$SYS")")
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
# the desktop: the packages of its entry in the switcher's catalogue, groups as their packages
if [ -n "${DESKTOP:-}" ]; then
  C=$T/profiles/desktop/overlay/usr/share/teknix/desktops
  while read -r p; do
    g=$(in_root pacman -Sgq "$p" 2>/dev/null || true); PKGS+=(${g:-$p})
  done < <(PACKAGES=; PACKAGES_FILE=; . "$C/$DESKTOP.conf"; [ -z "$PACKAGES_FILE" ] || list "$C/$PACKAGES_FILE"
           for p in $PACKAGES; do echo "$p"; done)
  echo "desktop: $DESKTOP"
fi
echo "installing ${#PKGS[@]} packages from the repos (log: ${LOG#"$T"/})"
# overwrite: libretro-core-info and libretro-pcsx-rearmed both ship an .info file
pac -Syu --needed --overwrite '/usr/share/libretro/info/*' "${PKGS[@]}"
[ ${#LOCAL[@]} = 0 ] || pac -U --needed "${LOCAL[@]}"
# [teknix] (teknix-packages/repo.sh): TekNix's own builds for the device, above [omarchy] so they win; the optional
# components (teknix-component) and every update of them come from it. Set up only now, so the image itself is made from out/ alone.
if [ -f "$T/keys/teknix-packages.asc" ]; then
  cp "$T/keys/teknix-packages.asc" "$R/tmp/"; in_root pacman-key --add /tmp/teknix-packages.asc >/dev/null 2>&1
  in_root pacman-key --lsign-key "$(cat "$T/keys/teknix-packages.fpr")" >/dev/null 2>&1 \
    || { echo "could not trust the [teknix] key"; exit 1; }
  grep -q '^\[teknix\]' "$R/etc/pacman.conf" || sed -i '0,/^\[omarchy\]/s//# TekNix'"'"'s own builds first (teknix-packages\/repo.sh)\n[teknix]\nServer = https:\/\/github.com\/Yuki-init\/teknix-packages\/releases\/download\/repo-aarch64\n\n[omarchy]/' "$R/etc/pacman.conf"
  grep -q '^\[teknix\]' "$R/etc/pacman.conf" || { echo "[teknix] not in pacman.conf"; exit 1; }
else
  echo "no keys/teknix-packages.asc: no [teknix] repo in this image (optional components cannot install)"
fi
# the tarball also brings all of linux-firmware (GPU firmware for AMD, Intel, NVIDIA... ~800 MB): a board lists the
# firmware its chips need (e.g. linux-firmware-realtek), or linux-firmware itself when it needs it all or is unknown.
# What the lists name is marked explicit first, so removing linux-firmware with its dependencies keeps it.
pac -D --asexplicit "${PKGS[@]}"
if ! printf '%s\n' "${PKGS[@]}" | grep -qx linux-firmware && in_root pacman -Q linux-firmware >/dev/null 2>&1; then
  pac -Rns linux-firmware
  echo "linux-firmware removed: firmware from $(printf '%s\n' "${PKGS[@]}" | grep '^linux-firmware-' | tr '\n' ' ')"
fi
# teknix-system-<board> must be these layers: an older one would put other files in the image than this tree has.
# TEKNIX_DEV=1 (never for a release) copies the tree's files over it instead, to try changes without a commit.
if [ "${TEKNIX_DEV:-0}" = 1 ]; then
  for l in "${LAYERS[@]}"; do [ -d "$l/overlay" ] && put "$l/overlay" "$R"; done
  install -Dm644 "$BD/board.conf" "$R/etc/teknix/board.conf"
  for l in "${LAYERS[@]}"; do [ -d "$l/home" ] && put "$l/home" "$R/usr/share/teknix/home" 0; done
  echo "TEKNIX_DEV: this tree's files over $(basename "$SYS")"
else
  X=$(mktemp -d "$W/layers.XXXX"); mkdir -p "$X/etc/teknix" "$X/usr/share/teknix/home"
  for l in "${LAYERS[@]}"; do
    [ ! -d "$l/overlay" ] || cp -a "$l/overlay/." "$X/"; [ ! -d "$l/home" ] || cp -a "$l/home/." "$X/usr/share/teknix/home/"
  done
  cp "$BD/board.conf" "$X/etc/teknix/"; old=
  while read -r f; do
    if [ -L "$X/$f" ]; then [ "$(readlink "$X/$f")" = "$(readlink "$R/$f")" ] || old+=" $f"
    else cmp -s "$X/$f" "$R/$f" || old+=" $f"; fi
  done < <(cd "$X" && find . \( -type f -o -type l \) -printf '%P\n')
  rm -rf "$X"
  [ -z "$old" ] || { echo "$(basename "$SYS") is not this tree (commit, set _commit in teknix-packages/teknix-system/PKGBUILD, build it; or TEKNIX_DEV=1):"; printf '  %s\n' $old | head -20; exit 1; }
fi
# U-Boot boards: kernel, device tree and modules from out/kernel-<family>; extlinux.conf for U-Boot's boot scan
if [ "${BOOT_METHOD#uboot-}" != "$BOOT_METHOD" ]; then
  KVER=$(ls "$KOUT/modules/lib/modules")
  rm -rf "$R"/usr/lib/modules/*; cp -a "$KOUT/modules/lib/modules/$KVER" "$R/usr/lib/modules/"; chown -R 0:0 "$R/usr/lib/modules"
  in_root depmod "$KVER"
  install -Dm644 "$KOUT/Image" "$R/boot/Image"
  echo "$KVER $(cat "$KOUT/SOURCE")" > "$R/boot/kernel.version"
fi
if [ "$BOOT_METHOD" = uboot-script ]; then
  # the FAT boot partition's files, in /boot (its mount point; they move to the partition when the card is made)
  n=0; for d in $(cd "$KOUT/dtbs" && ls $DTBS); do install -Dm644 "$KOUT/dtbs/$d" "$R/boot/dtbs/$d"; n=$((n+1)); done
  [ -f "$R/boot/dtbs/$DTB_PREFIX$MODEL_DEFAULT.dtb" ] || { echo "no device tree for MODEL_DEFAULT=$MODEL_DEFAULT"; exit 1; }
  echo "boot partition: $n device trees"
  fill() { sed -e "s|@MODEL_DEFAULT@|$MODEL_DEFAULT|g" -e "s|@DTB_PREFIX@|$DTB_PREFIX|g" \
               -e "s|@ROOT_PARTUUID@|$ROOT_PARTUUID|g" -e "s|@KERNEL_CMDLINE@|${KERNEL_CMDLINE:-}|g" "$1"; }
  fill "$BD/model.txt.in" | sed 's/$/\r/' > "$R/boot/model.txt"     # CRLF: Windows' Notepad shows the lines too
  # mkimage (uboot-tools) and the FAT tools (dosfstools, mtools) are the board's packages: the build uses the image's
  fill "$BD/boot.cmd" > "$R/boot/boot.cmd"
  in_root mkimage -q -A arm64 -T script -C none -n "TekNix $BOARD" -d /boot/boot.cmd /boot/boot.scr
  cat > "$R/etc/fstab" <<EOF
# <device>                                    <dir> <type> <options>                   <dump> <fsck>
PARTUUID=$ROOT_PARTUUID  /     ext4   rw,noatime,x-systemd.growfs 0      1
PARTUUID=$BOOT_PARTUUID  /boot vfat   rw,noatime,fmask=0022,dmask=0022,nofail 0 2
EOF
fi
if [ "$BOOT_METHOD" = uboot-extlinux ]; then
  install -Dm644 "$KOUT/dtbs/$DTB" "$R/boot/dtbs/$DTB"
  mkdir -p "$R/boot/extlinux"
  cat > "$R/boot/extlinux/extlinux.conf" <<EOF
# TekNix on the $BOARD_NAME, kernel $KVER (builder/build-image.sh)
default teknix
timeout 1
label teknix
  menu label TekNix
  kernel /boot/Image
  fdt /boot/dtbs/$DTB
  append root=PARTUUID=$ROOT_PARTUUID rw rootwait ${KERNEL_CMDLINE:-}
EOF
  cat > "$R/etc/fstab" <<EOF
# <device>                                    <dir> <type> <options>                   <dump> <fsck>
PARTUUID=$ROOT_PARTUUID  /     ext4   rw,noatime,x-systemd.growfs 0      1
EOF
fi
if [ "${BOOT_METHOD#uboot-}" != "$BOOT_METHOD" ]; then
  # at first boot systemd-repart grows the root partition (then x-systemd.growfs the filesystem): into the rest of the
  # card, or, with SYSTEM_GB in board.conf, to that size, with /home on a partition of its own behind it. The image's
  # /home is copied into it and also stays on the root partition: the system starts with that if the partition is lost.
  # teknix-home-partition runs first: a home that is there already, from an older system on the card, is kept.
  mkdir -p "$R/etc/repart.d" "$R/etc/systemd/system/systemd-repart.service.d"
  if [ -n "${SYSTEM_GB:-}" ]; then
    HOME_PARTUUID=$(cat /proc/sys/kernel/random/uuid)
    printf '[Partition]\nType=root\nSizeMinBytes=%sG\nSizeMaxBytes=%sG\n' "$SYSTEM_GB" "$SYSTEM_GB" > "$R/etc/repart.d/50-root.conf"
    printf '[Partition]\nType=home\nLabel=teknix-homepart\nUUID=%s\nFormat=ext4\nCopyFiles=/home:/\nSizeMinBytes=1G\n' \
      "$HOME_PARTUUID" > "$R/etc/repart.d/60-home.conf"
    # nofail, but still before the services that use /home
    echo "PARTUUID=$HOME_PARTUUID  /home ext4   rw,noatime,nofail,x-systemd.growfs,x-systemd.device-timeout=30s,x-systemd.after=systemd-repart.service,x-systemd.before=local-fs.target 0 2" >> "$R/etc/fstab"
    # no "-": should it fail, repart must not run, or it could make a new home over the one that is there
    printf '[Service]\nExecStartPre=/usr/local/bin/teknix-home-partition\n' > "$R/etc/systemd/system/systemd-repart.service.d/20-teknix-home.conf"
  else
    printf '[Partition]\nType=root\n' > "$R/etc/repart.d/50-root.conf"
  fi
  # --discard=no: by default repart also discards the free space around partitions, which on an SD card zeroes the gap
  # between the GPT and the root partition, where U-Boot lives: the card boots once and then never again
  mkdir -p "$R/etc/systemd/system/systemd-repart.service.d"
  printf '[Service]\nExecStart=\nExecStart=systemd-repart --dry-run=no --discard=no\n' \
    > "$R/etc/systemd/system/systemd-repart.service.d/10-teknix-keep-uboot.conf"
fi
run_hooks install_files
if [ "$BOOT_METHOD" = uboot-script ]; then
  # /boot's files go to the FAT boot partition (made with the image's own tools); the root filesystem keeps /boot as
  # its empty mount point
  F=$OUT/teknix-$BOARD-boot.vfat; rm -f "$F"; truncate -s "${BOOT_MB:-256}M" "$R/tmp/boot.vfat"
  in_root sh -c 'set -e; f=/tmp/boot.vfat; mkfs.vfat -F 32 -n TEKNIX-BOOT $f >/dev/null; cd /boot
    find . -mindepth 1 -type d | sort | while read -r x; do mmd -i $f "::${x#./}"; done
    find . -type f | while read -r x; do mcopy -i $f "$x" "::${x#./}"; done'
  echo "boot partition: $(du -sh "$R/boot" | cut -f1) in ${BOOT_MB:-256} MiB"
  mv "$R/tmp/boot.vfat" "$F"; find "$R/boot" -mindepth 1 -delete
fi

# --- system configuration
echo "$BOARD" > "$R/etc/hostname"; ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$R/etc/localtime"
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' "$R/etc/locale.gen"; in_root locale-gen >/dev/null; echo LANG=en_US.UTF-8 > "$R/etc/locale.conf"
rm -f "$R"/etc/systemd/network/{en,eth}.network          # NetworkManager runs the network; a board adds its USB gadget
# services every board runs; a layer enables its own in its configure hook
# one at a time: given a list, systemctl enables none of it when one unit is missing
for u in systemd-networkd systemd-resolved systemd-timesyncd sshd seatd iwd NetworkManager avahi-daemon bluetooth \
  power-profiles-daemon teknix-powerkey teknix-boot-keys teknix-home-card; do
  in_root systemctl enable "$u" >/dev/null 2>&1 || echo "not enabled: $u (not installed on this board)"
done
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
# (teknix-system-<board> has the same files in /usr/share/teknix/home, for teknix-desktop-switch)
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

# --- version: the build day (UTC), YYYYMMDD, or TEKNIX_VERSION. In os-release (IMAGE_VERSION) and in
# out/<board>/teknix-<board>.version, which builder/release.sh names the release files after. btrfs boards add the
# build's time below, YYYYMMDD.HHMM (several builds a day can live side by side on one card).
RV=${TEKNIX_VERSION:-$(date -u +%Y%m%d)}
[[ $RV =~ ^[0-9]{8}(\.[0-9]+)?$ ]] || { echo "TEKNIX_VERSION=$RV: want YYYYMMDD"; exit 1; }
echo "$RV" > "$OUT/teknix-$BOARD.version"
if [ "${ROOT_FS:-ext4}" != btrfs ]; then
  sed -i '/^IMAGE_\(ID\|VERSION\)=/d' "$R/usr/lib/os-release"
  printf 'IMAGE_ID=teknix-%s\nIMAGE_VERSION=%s\n' "$BOARD" "$RV" >> "$R/usr/lib/os-release"
fi
echo "TekNix $RV for $BOARD"

# --- made per device at first boot
rm -f "$R"/etc/ssh/ssh_host_*; : > "$R/etc/machine-id"
rm -rf "$R"/var/cache/pacman/pkg/*; rm -f "$R/var/log/pacman.log"
in_root gpgconf --homedir /etc/pacman.d/gnupg --kill all 2>/dev/null || true
rm -f "$R/etc/resolv.conf"; mv "$R/etc/resolv.conf.image" "$R/etc/resolv.conf" 2>/dev/null || true

# --- image
umount -l "$R"; rm -rf "$R"/{dev,run,tmp,proc,sys}/* 2>/dev/null || true; chmod 1777 "$R/tmp"
if [ "${ROOT_FS:-ext4}" = btrfs ]; then
  # System subvolumes (docs/immutable.md): one btrfs filesystem, from its top level
  #   system/<version>  this tree without /var and /home, a writable subvolume; system/default names it
  #   @var, @home       writable subvolumes, seeded with the tree's /var and /home
  # The board's initramfs (m9 and later) mounts the system read-write because of usr/lib/teknix/writable-system;
  # without that file (images up to 20261225) it mounts it read-only and lays /etc's changes (in @var) over it.
  V=${RV%%.*}.$(date -u +%H%M); S=$W/btrfs-$BOARD; rm -rf "$S"; mkdir -p "$S/system"
  # what the system is, for teknix-layer's add-ons (systemd-sysext matches IMAGE_ID and IMAGE_VERSION)
  sed -i '/^IMAGE_\(ID\|VERSION\)=/d' "$R/usr/lib/os-release"
  printf 'IMAGE_ID=teknix-%s\nIMAGE_VERSION=%s\n' "$BOARD" "$V" >> "$R/usr/lib/os-release"
  # pacman's database describes the system, so it goes with it, not with /var (which every version shares)
  mkdir -p "$R/usr/lib/teknix"; mv "$R/var/lib/pacman" "$R/usr/lib/teknix/pacman"; touch "$R/usr/lib/teknix/writable-system"; rm -rf "$R/usr/lib/teknix/pacman/sync"
  sed -i 's|^#\?DBPath *=.*|DBPath = /usr/lib/teknix/pacman/|' "$R/etc/pacman.conf"
  grep -q '^DBPath' "$R/etc/pacman.conf" || sed -i '/^\[options\]/a DBPath = /usr/lib/teknix/pacman/' "$R/etc/pacman.conf"
  # root's home (ssh keys, as-alarm) must stay writable: /root -> /var/roothome, as on Fedora's atomic systems
  mv "$R/root" "$R/var/roothome"; ln -s var/roothome "$R/root"
  mv "$R/var" "$S/@var"; mv "$R/home" "$S/@home"; mkdir -m755 "$R/var" "$R/home"
  mv "$R" "$S/system/$V"; echo "$V" > "$S/system/default"
  I=$OUT/teknix-$BOARD-root.btrfs; rm -f "$I" "$I.sha256"; truncate -s "$IMAGE_SIZE" "$I"
  # metadata stays DUP (two copies, the default): an SD card that flips a bit in it cannot then lose the filesystem.
  # The journal rewrites its files in place: no copy-on-write for it.
  mkfs.btrfs -q -f -L "$ROOT_LABEL" --rootdir "$S" --shrink --compress zstd:3 \
    --subvol "rw:system/$V" --subvol rw:@var --subvol rw:@home --inode-flags nodatacow:@var/log/journal "$I"
  btrfs check --readonly "$I" >/dev/null 2>&1 && echo "btrfs check ok" || { echo "btrfs check FAILED on $I"; exit 1; }
  echo "system version $V"; echo "$V" > "$OUT/teknix-$BOARD-root.version"
  [ "${KEEP_TREE:-0}" = 1 ] && echo "tree kept in ${S#"$T"/}" || rm -rf "$S"
  (cd "$OUT" && sha256sum "$(basename "$I")" | tee "$(basename "$I").sha256"); ls -la "$I"
  # --- whole card, for boards whose hooks made a first FAT partition (rp4pro: RP4BOOT), as 37-write-card.sh lays it
  # out: GPT, p1 the FAT partition (basic data, so Android and every computer show it), p2 the root (Linux type), which
  # systemd-repart grows into the rest of the card at first start.
  B=$W/card-boot-$BOARD.vfat
  if [ -f "$B" ]; then
    D=$OUT/teknix-$BOARD.img; rm -f "$D" "$D.sha256"
    bootmb=$(( $(stat -c %s "$B") / 1048576 )); rootmb=$(( ($(stat -c %s "$I") + 1048575) / 1048576 ))
    truncate -s $(( (1 + bootmb + rootmb + 1) * 1048576 )) "$D"
    printf 'label: gpt\nstart=1MiB, size=%sMiB, type=ebd0a0a2-b9e5-4433-87c0-68b6b72699c7, name=%s\nstart=%sMiB, size=%sMiB, type=0fc63daf-8483-4772-8e79-3d69d8477de4, name=%s\n' \
      "$bootmb" "$CARD_BOOT_LABEL" $((1 + bootmb)) "$rootmb" "$ROOT_LABEL" | sfdisk -q "$D"
    dd if="$B" of="$D" bs=1M seek=1 conv=notrunc status=none
    dd if="$I" of="$D" bs=1M seek=$((1 + bootmb)) conv=notrunc status=none; rm -f "$B"
    (cd "$OUT" && sha256sum "$(basename "$D")" | tee "$(basename "$D").sha256"); ls -la "$D"
    echo "write it with: builder/write-card.sh $BOARD /dev/<card> (the root alone: $(basename "$I"))"
  fi
  exit 0
fi
I=$OUT/teknix-$BOARD-root.ext4; rm -f "$I"; truncate -s "$IMAGE_SIZE" "$I"
mkfs.ext4 -q -F -L "$ROOT_LABEL" -d "$R" "$I"
e2fsck -fy "$I" >/dev/null 2>&1 || [ $? -le 1 ]
resize2fs -M "$I" >/dev/null 2>&1
eval "$(dumpe2fs -h "$I" 2>/dev/null | awk -F: '/^Block size/{print "BS="$2+0}/^Block count/{print "BC="$2+0}')"
truncate -s $((BS*BC)) "$I"; e2fsck -fn "$I" 2>&1 | tail -1
[ "${KEEP_TREE:-0}" = 1 ] || rm -rf "$R"
(cd "$OUT" && sha256sum "$(basename "$I")" | tee "$(basename "$I").sha256"); ls -la "$I"

# --- whole card for U-Boot boards: GPT, U-Boot in front of the first partition, the root partition from 16 MiB
if [ "${BOOT_METHOD#uboot-}" != "$BOOT_METHOD" ]; then
  D=$OUT/teknix-$BOARD.img; rm -f "$D"
  rootmb=$(( ($(stat -c %s "$I") + 1048575) / 1048576 ))
  bootmb=0; [ "$BOOT_METHOD" = uboot-script ] && bootmb=${BOOT_MB:-256}
  truncate -s $(( (16 + bootmb + rootmb + 1) * 1048576 )) "$D"
  # root-arm64 type (systemd-repart finds it), legacy BIOS bootable attribute (U-Boot's extlinux scan)
  # A GPT's entry array normally fills sectors 2-33 (to 17 KiB). U-Boot below that (Allwinner: 8 KiB) would overwrite
  # it, so the array is cut to end before U-Boot: 4 entries per 512-byte sector from sector 2.
  tl=128; [ $(( UBOOT_OFFSET_KB * 2 )) -lt 34 ] && tl=$(( (UBOOT_OFFSET_KB * 2 - 2) * 4 ))
  if [ "$BOOT_METHOD" = uboot-script ]; then
    # 1: FAT boot (Microsoft basic data, so every computer shows it), the one U-Boot boots from; 2: root
    printf 'label: gpt\ntable-length: %s\nfirst-lba: 34\nstart=16MiB, size=%sMiB, type=ebd0a0a2-b9e5-4433-87c0-68b6b72699c7, uuid=%s, name=teknix-boot, attrs=LegacyBIOSBootable\nstart=%sMiB, size=%sMiB, type=b921b045-1df0-41c3-af44-4c6f280d3fae, uuid=%s, name=teknix\n' \
      "$tl" "$bootmb" "$BOOT_PARTUUID" $((16 + bootmb)) "$rootmb" "$ROOT_PARTUUID" | sfdisk -q "$D"
    dd if="$F" of="$D" bs=1M seek=16 conv=notrunc status=none; rm -f "$F"
  else
    printf 'label: gpt\ntable-length: %s\nfirst-lba: 34\nstart=16MiB, size=%sMiB, type=b921b045-1df0-41c3-af44-4c6f280d3fae, uuid=%s, name=teknix, attrs=LegacyBIOSBootable\n' \
      "$tl" "$rootmb" "$ROOT_PARTUUID" | sfdisk -q "$D"
  fi
  dd if="$I" of="$D" bs=1M seek=$((16 + bootmb)) conv=notrunc status=none
  dd if="$OUT/$UBOOT_IMAGE" of="$D" bs=1K seek="$UBOOT_OFFSET_KB" conv=notrunc status=none
  [ "${KEEP_ROOT_IMAGE:-0}" = 1 ] || rm -f "$I" "$I.sha256"
  (cd "$OUT" && sha256sum "$(basename "$D")" | tee "$(basename "$D").sha256"); ls -la "$D"
  echo "write it with: sudo builder/write-card.sh $BOARD /dev/<card>"
fi
