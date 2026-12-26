# Anbernic RG35XX SP hooks for builder/build-image.sh.

configure() {
  # USB-C OTG (MUSB): USB network to a computer, ssh alarm@10.55.0.1
  in_root systemctl enable teknix-usbnet 2>&1 | grep -vi created || true
}
