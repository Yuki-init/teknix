# desktop profile hooks for builder/build-image.sh.
# DESKTOP: the desktop the image comes with, an entry of overlay/usr/share/teknix/desktops (TEKNIX_DESKTOP overrides).
# Any other can be installed on the device (teknix-tools > Frontend & desktop).
DESKTOP=${TEKNIX_DESKTOP:-xfce}
DESKTOP_CONF=$T/profiles/desktop/overlay/usr/share/teknix/desktops/$DESKTOP.conf
[ -f "$DESKTOP_CONF" ] || { echo "no desktop $DESKTOP ($DESKTOP_CONF)"; exit 1; }

configure() {
  local type=wayland; grep -qx 'DISPLAYS=x11' "$DESKTOP_CONF" && type=x11
  mkdir -p "$R/var/lib/teknix/desktop"; echo "$DESKTOP" > "$R/var/lib/teknix/desktop/current"
  echo "XDG_SESSION_TYPE=$type" > "$R/var/lib/teknix/desktop/session.env"
}

user_setup() {
  if [ "$DESKTOP" = omarchy ]; then omarchy_setup; return; fi
  # as teknix-desktop-switch does on the device (step 6)
  local d=/usr/share/teknix/desktops setup
  rm -rf "${H:?}/.config/hypr"   # the board's, for Omarchy: the switcher takes it from /usr/share/teknix/home
  [ -d "$R$d/skel/$DESKTOP" ] && as_alarm cp -rn --no-preserve=ownership "$d/skel/$DESKTOP/." /home/alarm/
  setup=$(SETUP=; . "$DESKTOP_CONF"; echo "$SETUP")
  [ -z "$setup" ] || as_alarm bash -c "cd; $setup" || { echo "$DESKTOP: its SETUP failed"; exit 1; }
}

omarchy_setup() {
  # Omarchy's default keyring (no password, as its installer makes it): without it the first app that stores a
  # secret asks for a new keyring password at every desktop start
  as_alarm bash /usr/share/omarchy/install/user/default-keyring.sh
  # Omarchy's own install path for a new user without a session (as its ISO does): xdg dirs, browser, theme
  as_alarm OMARCHY_SETUP_CONTEXT=iso-chroot omarchy-provision-user --first-install > "$OUT/omarchy.log" 2>&1 \
    || echo "omarchy-provision-user: exit $? (log: ${OUT#"$T"/}/omarchy.log)"
  # no web apps (ChatGPT, Netflix, WhatsApp, ...: /etc/skel and the setup add a dozen or more); Omarchy's menu can add one
  as_alarm omarchy-webapp-remove-all >> "$OUT/omarchy.log" 2>&1 || echo "omarchy-webapp-remove-all: exit $?"
  [ -s "$H/.local/state/omarchy/current/theme.name" ] && echo "omarchy theme: $(cat "$H/.local/state/omarchy/current/theme.name")" \
    || { echo "omarchy: no theme set, see ${OUT#"$T"/}/omarchy.log"; tail -15 "$OUT/omarchy.log"; exit 1; }
}
