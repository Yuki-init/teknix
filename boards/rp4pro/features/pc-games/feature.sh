# pc-games on the RP4 Pro: FEX needs an x86_64 rootfs in /opt/fex-rootfs (built in ../rp4build, FEX_ROOTFS in board.conf).
add_extra() {
  [ -f "$FEX_ROOTFS" ] || { echo "no FEX rootfs at $FEX_ROOTFS"; exit 1; }
  echo "copying the FEX x86 rootfs ($(du -h "$FEX_ROOTFS" | cut -f1))"
  ssh_dev 'mkdir -p /opt/fex-rootfs && tar --zstd --numeric-owner -xpf - -C /opt/fex-rootfs' < "$FEX_ROOTFS"
}
remove_extra() {
  ssh_dev 'rm -rf /opt/fex-rootfs'
}
