# desktop profile hooks for builder/build-image.sh: Omarchy's Hyprland desktop.

configure() {
  # the desktop switcher (teknix-desktop-switch): Omarchy is the installed desktop, and this list is what it removes
  # when another desktop replaces it
  list "$L/packages.txt" > "$R/usr/share/teknix/desktops/omarchy.packages"
  mkdir -p "$R/var/lib/teknix/desktop"; echo omarchy > "$R/var/lib/teknix/desktop/current"
  # minimal app menus (/usr/share/teknix/launchers.keep); the pacman hook keeps them so after updates
  in_root /usr/local/bin/teknix-launchers
}

user_setup() {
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
