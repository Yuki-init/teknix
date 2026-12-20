# desktop profile hooks for builder/build-image.sh: Omarchy's Hyprland desktop.

user_setup() {
  # Omarchy's default keyring (no password, as its installer makes it): without it the first app that stores a
  # secret asks for a new keyring password at every desktop start
  as_alarm bash /usr/share/omarchy/install/user/default-keyring.sh
  # Omarchy's own install path for a new user without a session (as its ISO does): xdg dirs, browser, theme
  as_alarm OMARCHY_SETUP_CONTEXT=iso-chroot omarchy-provision-user --first-install > "$OUT/omarchy.log" 2>&1 \
    || echo "omarchy-provision-user: exit $? (log: ${OUT#"$T"/}/omarchy.log)"
  [ -s "$H/.local/state/omarchy/current/theme.name" ] && echo "omarchy theme: $(cat "$H/.local/state/omarchy/current/theme.name")" \
    || { echo "omarchy: no theme set, see ${OUT#"$T"/}/omarchy.log"; tail -15 "$OUT/omarchy.log"; exit 1; }
}
