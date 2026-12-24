#!/bin/bash
# [laptop] Moves a running RP4 Linux card (the RP4 project's 36-build-card-image.sh, or one updated in place to the
# same state) over to TekNix without rewriting it: ROMs, saves, settings and Wi-Fi stay as they are.
# Usage: boards/rp4pro/migrate-from-rp4linux.sh [root@10.55.0.1]     (DRY_RUN=1: show what would change, change nothing)
#
# What it does on the device, as root:
#   1. backs up every file it replaces or removes to /root/pre-teknix-<time>.tar
#   2. /etc/teknix/board.conf, then installs teknix-branding (its hook renames Omarchy to TekNix, os-release included)
#   3. copies the overlays of base, the handheld and desktop profiles and boards/rp4pro (they replace the rp4- files)
#   4. switches the units: rp4-handheld -> teknix-handheld, rp4-desktop -> teknix-desktop, rp4-powerkey ->
#      teknix-powerkey, rp4-update -> teknix-update; removes the old units, tools, polkit rules and launchers
#   5. user alarm: the two launcher entries and ES-DE's Desktop Mode entry under their TekNix names (play count kept)
# It does not restart the session: reboot afterwards (or `systemctl start teknix-handheld`).
# Not touched: the kernel in boot_b, packages other than teknix-branding, ES-DE/RetroArch settings, rp4-hdmi,
# rp4-usbc, rp4-kexec (board tools, same names in TekNix).
set -euo pipefail
T=$(cd "$(dirname "$0")/../.." && pwd)
DEV=${1:-root@10.55.0.1}
DRY=${DRY_RUN:-0}
ssh_dev() { ssh -o BatchMode=yes "$DEV" "$@"; }
PKGF=$(ls -t "${TEKNIX_PACKAGES:-$T/../teknix-packages/out}"/teknix-branding-[0-9]*-any.pkg.tar.* | grep -v '\.sig$' | head -1)

ssh_dev 'test -f /etc/systemd/system/rp4-handheld.service || test -f /etc/teknix/board.conf' \
  || { echo "$DEV does not look like an RP4 Linux card"; exit 1; }

# everything the TekNix layers put on the system, as one tar stream
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
for l in base profiles/handheld profiles/desktop boards/rp4pro; do
  [ -d "$T/$l/overlay" ] && tar -C "$T/$l/overlay" -cf - . | tar -C "$STAGE" -xf -
done
install -Dm644 "$T/boards/rp4pro/board.conf" "$STAGE/etc/teknix/board.conf"
NEW=$(cd "$STAGE" && find . \( -type f -o -type l \) | sed 's#^\.##' | sort)
OLD="/etc/systemd/system/rp4-handheld.service /etc/systemd/system/rp4-desktop.service /etc/systemd/system/rp4-powerkey.service
/etc/systemd/system/rp4-update.service /usr/local/bin/rp4-mode /usr/local/bin/rp4-handheld-session
/usr/local/bin/rp4-desktop-session /usr/local/bin/rp4-update /usr/local/bin/rp4-update-terminal /usr/local/bin/rp4-powerkey
/usr/local/bin/rp4-power-menu /etc/polkit-1/rules.d/50-rp4-mode.rules /etc/polkit-1/rules.d/50-rp4-modes.rules
/etc/polkit-1/rules.d/50-rp4-update.rules /etc/systemd/logind.conf.d/90-rp4-power-key.conf
/etc/ssh/sshd_config.d/10-rp4-keyonly.conf /etc/NetworkManager/conf.d/10-rp4pro.conf
/home/alarm/.local/share/applications/rp4-handheld.desktop /home/alarm/.local/share/applications/rp4-update.desktop"

echo "== files TekNix adds or replaces:"; echo "$NEW" | sed 's/^/  /'
echo "== files removed (their TekNix replacements are above):"; echo "$OLD" | tr ' ' '\n' | sed '/^$/d; s/^/  /'
[ "$DRY" = 1 ] && { echo "DRY_RUN: nothing changed"; exit 0; }

TS=$(date +%Y%m%d-%H%M%S)
# 1. backup of what exists of both lists
{ echo "$NEW"; echo "$OLD" | tr ' ' '\n'; echo "/home/alarm/ROMs/tools/Desktop Mode (Omarchy).sh"; echo /home/alarm/ES-DE/gamelists/tools/gamelist.xml;
  echo /etc/os-release; echo /etc/issue; } | sed '/^$/d' \
  | ssh_dev "while IFS= read -r f; do [ -e \"\$f\" ] && printf '%s\n' \"\${f#/}\"; done > /root/pre-teknix-$TS.list
             tar -C / -cf /root/pre-teknix-$TS.tar -T /root/pre-teknix-$TS.list && echo \"backup: /root/pre-teknix-$TS.tar (\$(wc -l < /root/pre-teknix-$TS.list) files)\""

# 2-3. overlays (tar unlinks before writing, so running scripts keep their old copy), board.conf, branding package
tar -C "$STAGE" --owner=0 --group=0 --numeric-owner -cf - . | ssh_dev 'tar -C / --no-overwrite-dir -xpf -'
scp -q "$PKGF" "$DEV:/root/"
ssh_dev "OMARCHY_ALLOW_DIRECT_PACMAN=1 pacman -U --noconfirm --needed /root/$(basename "$PKGF") 2>&1 | grep -vE '^(loading|checking|resolving|looking|:: Proceed)' ; rm -f /root/$(basename "$PKGF")"

# 4. units and old files; sshd must still accept its config before anything is reloaded
ssh_dev bash -s <<EOF
set -e
sshd -t
systemctl daemon-reload
systemctl disable rp4-handheld.service rp4-powerkey.service 2>&1 | grep -v Removed || true
systemctl enable teknix-handheld.service teknix-powerkey.service 2>&1 | grep -v Created || true
# the power key changes hands now; the session moves at the next boot
systemctl stop rp4-powerkey.service; systemctl start teknix-powerkey.service
rm -f $(echo $OLD)
systemctl daemon-reload
systemctl restart rp4-hdmi.service rp4-usbc.service
systemctl reload polkit.service 2>/dev/null || true
# 5. ES-DE: the Desktop Mode entry under its new name, with its play count
H=/home/alarm
if [ -f "\$H/ROMs/tools/Desktop Mode (Omarchy).sh" ]; then
  install -o alarm -g alarm -m755 /dev/stdin "\$H/ROMs/tools/Desktop Mode.sh" <<'S'
$(cat "$T/profiles/desktop/home/ROMs/tools/Desktop Mode.sh")
S
  rm -f "\$H/ROMs/tools/Desktop Mode (Omarchy).sh"
  sed -i 's#<path>./Desktop Mode (Omarchy).sh</path>#<path>./Desktop Mode.sh</path>#; s#<name>Desktop Mode (Omarchy)</name>#<name>Desktop Mode</name>#' \
    \$H/ES-DE/gamelists/tools/gamelist.xml 2>/dev/null || true
fi
sed -i 's/rp4-powerkey.service/teknix-powerkey.service/' \$H/.config/hypr/bindings.lua
EOF
for f in teknix-handheld.desktop teknix-update.desktop; do
  scp -q "$T/profiles/desktop/home/.local/share/applications/$f" "$DEV:/home/alarm/.local/share/applications/$f"
done
ssh_dev 'chown alarm:alarm /home/alarm/.local/share/applications/teknix-*.desktop
  echo "== now:"; . /etc/os-release; echo "  $PRETTY_NAME on $(. /etc/teknix/board.conf; echo "$BOARD_NAME")"
  systemctl is-enabled teknix-handheld teknix-powerkey rp4-hdmi rp4-usbc rp4-kexec-confirm | paste -sd" " | sed "s/^/  enabled: /"
  systemctl is-active teknix-powerkey rp4-hdmi rp4-usbc | paste -sd" " | sed "s/^/  active (powerkey hdmi usbc): /"
  echo "  failed units: $(systemctl --failed --no-legend | wc -l)"'
echo "Reboot the device to start handheld mode from teknix-handheld (systemctl reboot)."
