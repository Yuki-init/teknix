# handheld-lite profile hooks for builder/build-image.sh: sway + ES-DE + RetroArch.
# Buildbot cores as in the handheld profile: BUILDBOT_CORES (board.conf) or this profile's default.
BUILDBOT_CORES=${BUILDBOT_CORES:-pcsx_rearmed mednafen_ngp}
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
  in_root systemctl enable teknix-handheld 2>&1 | grep -vi created || true
}

user_setup() {
  mkdir -p "$H/.config/retroarch/cores" "$H/.config/retroarch/system"
  local c; for c in $BUILDBOT_CORES; do install -m644 "$CORES/${c}_libretro.so" "$H/.config/retroarch/cores/"; done
  # RetroArch knows a core's details only from its core folder (libretro_directory), and crashes when asked for its
  # status with any other core (GET_STATUS, as YukiLaunch's game menu does): links there
  for c in $BUILDBOT_CORES; do
    [ -e "$R/usr/lib/libretro/${c}_libretro.so" ] || ln -s "/home/alarm/.config/retroarch/cores/${c}_libretro.so" "$R/usr/lib/libretro/"
  done
  chown -R 1000:1000 "$H/.config/retroarch"
  # ES-DE's empty ROM folder for every system
  as_alarm es-de --create-system-dirs > "$OUT/esde.log" 2>&1 || true
  echo "ES-DE ROM folders: $(find "$H/ROMs" -mindepth 1 -maxdepth 1 -type d | wc -l)"
}
