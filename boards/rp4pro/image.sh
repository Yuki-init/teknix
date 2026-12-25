# Retroid Pocket 4 Pro hooks for builder/build-image.sh.
# The kernel itself is not in the image: its Android boot image goes to boot_b by fastboot (the RP4 project's
# 31-build-kernel.sh, 32-make-bootimg.sh). The image gets its modules, the Valkyrie GPU drivers, the firmware from the
# stock backups, all built in ../rp4build (paths in board.conf). PC games (FEX, Proton) are an optional feature:
# builder/feature.sh rp4pro pc-games add.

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
  put "$WIFI_FW" "$R/usr/lib/firmware"; chmod 600 "$R"/usr/lib/firmware/mediatek/mt6893/{WIFI,BT_Addr}
  install -m644 "$AUDIO_FW/aw87xxx_acf.bin" "$R/usr/lib/firmware/aw87390_acf.bin"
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
  # usb0 (10.55.0.1): base/overlay/etc/systemd/network/20-usb0.network; the link itself comes from the initramfs
  install -m755 "$W"/rp4pro-tools/* "$R/usr/local/bin/"
  install -m755 "$L"/tools/rp4-{ab,bench,iolog} "$R/usr/local/bin/"; install -m755 "$L/tools/gs-bench.sh" "$R/usr/local/bin/gs-bench"
  # rp4-padmouse: gamepad as mouse on the desktop
  in_root ldd /usr/local/bin/rp4-padmouse | grep -q 'not found' && { echo "rp4-padmouse does not link in the image"; exit 1; }
  # No serial-getty@ttyGS0: it hangs PID 1 with a USB-C dock (RP4 project notes/m3-usbc-dp.md)
  in_root systemctl enable rp4-hdmi rp4-usbc rp4-kexec-confirm teknix-linux-default.timer 2>&1 | grep -vi created || true
  in_root systemctl mask serial-getty@ttyS0.service 2>/dev/null
}
