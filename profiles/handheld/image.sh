# handheld profile hooks for builder/build-image.sh: gamescope + ES-DE + RetroArch.
# The board lists libretro buildbot cores it wants (BUILDBOT_CORES, e.g. "dolphin mame2003_plus"): cores missing
# from the repos, or whose packaged build fails. They are downloaded once into work/dl/cores and checked against
# work/dl/cores/SHA256SUMS on every build. pacman does not update them.
CORES=${CORES:-$W/dl/cores}; BUILDBOT=https://buildbot.libretro.com/nightly/linux/aarch64/latest

host_prepare() {
  [ -n "${BUILDBOT_CORES:-}" ] || return 0
  mkdir -p "$CORES"; local c
  for c in $BUILDBOT_CORES; do
    [ -f "$CORES/${c}_libretro.so" ] && continue
    echo "downloading $c from the libretro buildbot"
    curl -fL --retry 3 -o "$CORES/$c.zip" "$BUILDBOT/${c}_libretro.so.zip"
    bsdtar -xf "$CORES/$c.zip" -C "$CORES"; rm "$CORES/$c.zip"
    (cd "$CORES" && sha256sum "${c}_libretro.so" >> SHA256SUMS)
  done
  (cd "$CORES" && sha256sum -c --quiet SHA256SUMS) && echo "cores match ${CORES#"$T"/}/SHA256SUMS"
}

configure() {
  # keep our patched builds when the repos publish newer ones (teknix-update checks this line)
  sed -i 's/^#\?IgnorePkg *=.*/IgnorePkg   = gamescope mangohud/' "$R/etc/pacman.conf"
  grep -q '^IgnorePkg *= gamescope' "$R/etc/pacman.conf" || { echo "IgnorePkg not set"; exit 1; }
  in_root systemctl enable teknix-handheld teknix-volumekeys teknix-charging 2>&1 | grep -vi created || true
  # passwordless sudo for alarm: sudo wants its rules root-owned and not writable by others
  chown 0:0 "$R/etc/sudoers.d/10-teknix-alarm"; chmod 0440 "$R/etc/sudoers.d/10-teknix-alarm"
  in_root visudo -cf /etc/sudoers.d/10-teknix-alarm >/dev/null || { echo "sudoers rule does not parse"; exit 1; }
}

user_setup() {
  mkdir -p "$H/.config/retroarch/cores" "$H/.config/retroarch/system"
  local c; for c in ${BUILDBOT_CORES:-}; do install -m644 "$CORES/${c}_libretro.so" "$H/.config/retroarch/cores/"; done
  chown -R 1000:1000 "$H/.config/retroarch"
  # ES-DE's empty ROM folder for every system (the owner's ROMs are copied in afterwards)
  as_alarm es-de --create-system-dirs > "$OUT/esde.log" 2>&1 || true
  echo "ES-DE ROM folders: $(find "$H/ROMs" -mindepth 1 -maxdepth 1 -type d | wc -l)"
}
