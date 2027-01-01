# handheld profile hooks for builder/build-image.sh: gamescope + ES-DE + RetroArch.

configure() {
  in_root systemctl enable teknix-handheld teknix-volumekeys teknix-charging 2>&1 | grep -vi created || true
  # passwordless sudo for alarm: sudo wants its rules root-owned and not writable by others
  chown 0:0 "$R/etc/sudoers.d/10-teknix-alarm"; chmod 0440 "$R/etc/sudoers.d/10-teknix-alarm"
  in_root visudo -cf /etc/sudoers.d/10-teknix-alarm >/dev/null || { echo "sudoers rule does not parse"; exit 1; }
}

user_setup() {
  mkdir -p "$H/.config/retroarch/cores" "$H/.config/retroarch/system"
  chown -R 1000:1000 "$H/.config/retroarch"
  # ES-DE's empty ROM folder for every system (the owner's ROMs are copied in afterwards)
  as_alarm es-de --create-system-dirs > "$OUT/esde.log" 2>&1 || true
  echo "ES-DE ROM folders: $(find "$H/ROMs" -mindepth 1 -maxdepth 1 -type d | wc -l)"
}
