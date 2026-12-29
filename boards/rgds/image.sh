# Anbernic RG DS hooks for builder/build-image.sh.

configure() {
  # USB-C is in device mode: USB network to a computer, ssh alarm@10.55.0.1
  in_root systemctl enable teknix-usbnet 2>&1 | grep -vi created || true
  # buttons + sticks as one gamepad (/etc/teknix/joypad.conf)
  in_root systemctl enable teknix-joypad 2>&1 | grep -vi created || true
}
