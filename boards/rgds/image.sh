# Anbernic RG DS hooks for builder/build-image.sh.

configure() {
  # USB-C is in device mode: USB network to a computer, ssh alarm@10.55.0.1
  in_root systemctl enable teknix-usbnet 2>&1 | grep -vi created || true
  # buttons + sticks as one gamepad (/etc/teknix/joypad.conf)
  in_root systemctl enable teknix-joypad 2>&1 | grep -vi created || true
  # brightness, Wi-Fi, LED, ... with Home and other buttons (/etc/teknix/hotkeys.conf)
  in_root systemctl enable teknix-hotkeys 2>&1 | grep -vi created || true
}

user_setup() {
  # Home is no game button, so RetroArch need not wait to see whether a hotkey follows: with its default of 5 frames,
  # quick presses could leave its hotkeys dead after the menu. (Boards that use Select keep it: games need Select.)
  echo 'input_hotkey_block_delay = "0"' >> "$H/.config/retroarch/retroarch.cfg"
}
