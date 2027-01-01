# handheld-lite profile hooks for builder/build-image.sh: sway + ES-DE + RetroArch.

configure() {
  in_root systemctl enable teknix-handheld 2>&1 | grep -vi created || true
}

user_setup() {
  mkdir -p "$H/.config/retroarch/cores" "$H/.config/retroarch/system"
  chown -R 1000:1000 "$H/.config/retroarch"
  # ES-DE's empty ROM folder for every system
  as_alarm es-de --create-system-dirs > "$OUT/esde.log" 2>&1 || true
  echo "ES-DE ROM folders: $(find "$H/ROMs" -mindepth 1 -maxdepth 1 -type d | wc -l)"
}
