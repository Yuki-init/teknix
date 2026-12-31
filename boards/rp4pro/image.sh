# Retroid Pocket 4 Pro hooks for builder/build-image.sh.
# The kernel itself is not in the image: its Android boot image goes to boot_b by fastboot (the RP4 project's
# 31-build-kernel.sh, 32-make-bootimg.sh). The image gets its modules and the Valkyrie GPU drivers, built in ../rp4build
# (paths in board.conf); the Wi-Fi/BT/amp firmware comes from the device itself at first start (teknix-firmware-import).
# PC games (FEX, Proton-GE, Heroic) are optional components, installed on the device (teknix-component,
# overlay/usr/share/teknix/components); from the laptop: builder/feature.sh rp4pro pc-games add.

host_prepare() {
  # debug tools from tools/*.c, compiled on the host (needs libdrm's headers for the DRM ones)
  rm -rf "$W/rp4pro-tools"; mkdir -p "$W/rp4pro-tools"; local f n x
  for f in "$L"/tools/*.c; do
    n=$(basename "$f" .c); x=; grep -q xf86drm "$f" && x=$(pkg-config --cflags --libs libdrm)
    cc -O2 -Wall -o "$W/rp4pro-tools/$n" "$f" -lm $x
  done
}

install_files() {
  [ -d "$KOUT/modules/lib/modules/$KVER" ] || { echo "no modules for $KVER in $KOUT"; exit 1; }
  rm -rf "$R"/usr/lib/modules/*
  tar -C "$KOUT/modules/lib/modules" --owner=0 --group=0 --exclude="$KVER/build" -cf - "$KVER" | tar -C "$R/usr/lib/modules" -xf -
  # no debug info on the device (it stays in the kernel build folder): m5's modules go from 1.4 GB to ~95 MB
  find "$R/usr/lib/modules/$KVER" -name '*.ko' -print0 | xargs -0 -r -P"$(nproc)" -n50 strip --strip-debug
  in_root depmod "$KVER"
  install -m755 "$VALK/libvulkan_valkyrie.so" "$R/usr/lib/"
  install -Dm644 "$VALK/valkyrie_icd.aarch64.json" "$R/usr/share/vulkan/icd.d/valkyrie_icd.aarch64.json"
  install -m644 "$VALK/VALKYRIE_COMMIT" "$R/usr/share/vulkan/valkyrie.commit"
  tar --zstd --no-same-owner -xf "$VALK_GL" -C "$R"
  # Wi-Fi/BT/amp firmware: proprietary, and WIFI/BT_Addr are one device's calibration and addresses, so not in the
  # image: teknix-firmware-import copies them from the device's own Android at first start (read-only UFS).
  # TEKNIX_RP4_FIRMWARE=include builds this machine's copies in (never for a release: release.sh refuses it).
  if [ "${TEKNIX_RP4_FIRMWARE:-import}" = include ]; then
    put "$WIFI_FW" "$R/usr/lib/firmware"; chmod 600 "$R"/usr/lib/firmware/mediatek/mt6893/{WIFI,BT_Addr}
    install -m644 "$AUDIO_FW/aw87xxx_acf.bin" "$R/usr/lib/firmware/aw87390_acf.bin"
    echo included > "$OUT/teknix-rp4pro.firmware"
  else
    rm -f "$R"/usr/lib/firmware/{aw87390_acf.bin,WIFI_RAM_CODE_soc3_0_*,soc3_0_*,WMT_SOC.cfg,conninfra.cfg,BT_FW.cfg}
    rm -rf "$R/usr/lib/firmware/mediatek/mt6893"
    echo import > "$OUT/teknix-rp4pro.firmware"
  fi
  install -m755 "$L/tools/as-alarm" "$R/root/as-alarm"
}

configure() {
  mkdir -p "$R/mnt/rp4boot"
  if [ "${ROOT_FS:-ext4}" = btrfs ]; then
    # the initramfs (m7) mounts all three, and the system's subvolume (/run/teknix-system says which); these lines
    # only tell systemd: /var grows the filesystem into the rest of the card at first boot.
    # No line for /: systemd-remount-fs would remount it "ro", and on btrfs a remount sets the whole filesystem
    # read-only, /var and /home with it (2026-12-25: no journal, no ssh host keys). / is read-only anyway: the
    # initramfs mounts it ro and the system subvolume is a read-only snapshot.
    cat > "$R/etc/fstab" <<'F'
# <device>              <dir>          <type> <options>                                              <dump> <fsck>
LABEL=rp4root           /var          btrfs  noatime,compress=zstd:1,subvol=@var,x-systemd.growfs   0 0
LABEL=rp4root           /home          btrfs  noatime,compress=zstd:1,subvol=@home                   0 0
LABEL=RP4BOOT           /mnt/rp4boot   vfat   rw,noatime,nofail,x-systemd.device-timeout=5s,umask=0022 0 2
F
  else
    cat > "$R/etc/fstab" <<'F'
# <device>              <dir>          <type> <options>                         <dump> <fsck>
LABEL=rp4root           /              ext4   rw,noatime,x-systemd.growfs       0 1
LABEL=RP4BOOT           /mnt/rp4boot   vfat   rw,noatime,nofail,x-systemd.device-timeout=5s,umask=0022 0 2
F
  fi
  cat > "$R/etc/modprobe.d/rp4pro-no-ufs.conf" <<'F'
# Internal UFS holds Android. Keep it untouched from Linux.
blacklist ufs_mediatek
blacklist phy_mtk_ufs
blacklist ufshcd_pltfrm
blacklist ufshcd_core
install ufs_mediatek /bin/false
install ufshcd_core /bin/false
F
  # a whole-card image's rp4root is only as big as the system: grow it into the rest of the card at first start (then
  # /var's x-systemd.growfs grows the filesystem). Matches the first Linux-type partition; RP4BOOT is "basic data".
  # Cards written by 37-write-card.sh already fill the card, so it changes nothing there.
  mkdir -p "$R/etc/repart.d" "$R/etc/systemd/system/systemd-repart.service.d"
  printf '[Partition]\nType=linux-generic\n' > "$R/etc/repart.d/50-rp4root.conf"
  printf '[Service]\nExecStart=\nExecStart=systemd-repart --dry-run=no --discard=no\n' \
    > "$R/etc/systemd/system/systemd-repart.service.d/10-teknix-no-discard.conf"
  card_boot
  # usb0 (10.55.0.1): base/overlay/etc/systemd/network/20-usb0.network; the link itself comes from the initramfs
  install -m755 "$W"/rp4pro-tools/* "$R/usr/local/bin/"
  install -m755 "$L"/tools/rp4-{ab,bench,iolog} "$R/usr/local/bin/"; install -m755 "$L/tools/gs-bench.sh" "$R/usr/local/bin/gs-bench"
  # rp4-padmouse: gamepad as mouse on the desktop
  in_root ldd /usr/local/bin/rp4-padmouse | grep -q 'not found' && { echo "rp4-padmouse does not link in the image"; exit 1; }
  # No serial-getty@ttyGS0: it hangs PID 1 with a USB-C dock (RP4 project notes/m3-usbc-dp.md)
  in_root systemctl enable rp4-hdmi rp4-usbc rp4-kexec-confirm teknix-linux-default.timer teknix-firmware-import teknix-tailscale-lan teknix-hotkeys 2>&1 | grep -vi created || true
  in_root systemctl mask serial-getty@ttyS0.service 2>/dev/null
}

# RP4BOOT, the card's first partition (FAT, so Android sees it too), made with the image's own tools:
#   scripts/     Android's Settings > Run script launchers (boot Linux once, Android by default, slot status)
#   android/     rp4-slot.sh, which they start: installed once with adb (docs/install/rp4pro.md)
#   rp4-logs/    the initramfs writes its boot logs here
# build-image.sh puts it in front of rp4root in out/rp4pro/teknix-rp4pro.img. The boot_b kernel goes next to it.
card_boot() {
  [ -f "$SLOT_SWITCH/rp4-slot.sh" ] || { echo "no $SLOT_SWITCH/rp4-slot.sh (SLOT_SWITCH)"; exit 1; }
  [ "$(head -c 8 "$BOOT_IMAGE" 2>/dev/null)" = "ANDROID!" ] || { echo "no boot image $BOOT_IMAGE (BOOT_IMAGE)"; exit 1; }
  local b=$R/tmp/card-boot; rm -rf "$b"; mkdir -p "$b/scripts" "$b/android" "$b/rp4-logs"
  install -m644 "$SLOT_SWITCH"/10-*.sh "$SLOT_SWITCH"/12-*.sh "$SLOT_SWITCH"/13-*.sh "$b/scripts/"
  install -m644 "$SLOT_SWITCH/rp4-slot.sh" "$b/android/"
  cat > "$b/README.txt" <<'TXT'
TekNix for the Retroid Pocket 4 Pro: the card's boot partition.

scripts/    Android: Settings > Run script. 10-reboot-to-linux-once.sh starts TekNix once (the next restart returns
            to Android), 12-android-default-no-reboot.sh makes Android the default again, 13-slot-status.sh logs
            the boot slots. They need android/rp4-slot.sh installed once with adb (see the install guide).
android/    rp4-slot.sh: adb push android/rp4-slot.sh /data/local/tmp/
rp4-logs/   TekNix's early boot logs.
authorized_keys   (yours to add) ssh public keys, copied to root and alarm at the next start.

Install guide: https://github.com/Yuki-init/teknix/blob/main/docs/install/rp4pro.md
TXT
  truncate -s "${CARD_BOOT_MB}M" "$R/tmp/card-boot.vfat"
  in_root sh -c "set -e; f=/tmp/card-boot.vfat; mkfs.vfat -F 32 -n $CARD_BOOT_LABEL \$f >/dev/null; cd /tmp/card-boot
    find . -mindepth 1 -type d | sort | while read -r x; do mmd -i \$f \"::\${x#./}\"; done
    find . -type f | sort | while read -r x; do mcopy -i \$f \"\$x\" \"::\${x#./}\"; done"
  mv "$R/tmp/card-boot.vfat" "$W/card-boot-$BOARD.vfat"; rm -rf "$b"
  install -m644 "$BOOT_IMAGE" "$OUT/teknix-$BOARD-boot_b.img"
  (cd "$OUT" && sha256sum "teknix-$BOARD-boot_b.img" > "teknix-$BOARD-boot_b.img.sha256")
}
