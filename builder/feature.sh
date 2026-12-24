#!/bin/bash
# Adds or removes an optional feature on a running device, over SSH from the build machine. A feature is a folder,
# boards/<board>/features/<name>/ (or profiles/<profile>/features/<name>/), with:
#   local-packages.txt  our builds to install (from TEKNIX_PACKAGES, default ../teknix-packages/out), as in the image
#   feature.sh          optional hooks, run here with the board's board.conf loaded: add_extra and remove_extra
#                       (ssh_dev <cmd> runs a command on the device as root, put_dev <file> <dir> copies a file there)
# Features are not in the image; the device keeps a list of the ones added in /etc/teknix/features.
# Usage: builder/feature.sh <board> <feature> add|remove [ssh target, default root@10.55.0.1]
#   builder/feature.sh list <board>
set -euo pipefail
T=$(cd "$(dirname "$0")/.." && pwd)
PKG=${TEKNIX_PACKAGES:-$(cd "$T/.." && pwd)/teknix-packages/out}
if [ "${1:-}" = list ]; then
  for d in "$T/boards/${2:?usage: $0 list <board>}"/features/*/ "$T"/profiles/*/features/*/; do
    [ -d "$d" ] && printf '%-12s %s\n' "$(basename "$d")" "$(sed -n 's/^# //p;q' "$d/local-packages.txt" 2>/dev/null)"
  done; exit 0
fi
BOARD=${1:?usage: $0 <board> <feature> add|remove [ssh target]}; NAME=${2:?feature}; ACTION=${3:?add or remove}
DEV=${4:-root@10.55.0.1}
BD=$T/boards/$BOARD; [ -f "$BD/board.conf" ] || { echo "no board $BOARD"; exit 1; }
. "$BD/board.conf"
F=$BD/features/$NAME
[ -d "$F" ] || F=$(ls -d "$T"/profiles/*/features/"$NAME" 2>/dev/null | head -1)
[ -d "$F" ] || { echo "no feature $NAME for $BOARD ($0 list $BOARD)"; exit 1; }
ssh_dev() { ssh -o BatchMode=yes "$DEV" "$@"; }
put_dev() { scp -q "$1" "$DEV:$2/"; }
add_extra() { :; }; remove_extra() { :; }
[ -f "$F/feature.sh" ] && . "$F/feature.sh"
NAMES=(); [ -f "$F/local-packages.txt" ] && mapfile -t NAMES < <(sed 's/#.*//' "$F/local-packages.txt" | awk 'NF{print $1}')
ssh_dev 'grep -q "^BOARD='"$BOARD"'$" /etc/teknix/board.conf' || { echo "$DEV is not a TekNix $BOARD"; exit 1; }

case $ACTION in
add)
  FILES=()
  for n in "${NAMES[@]}"; do
    f=$(ls -t "$PKG/$n"-[0-9]*-*.pkg.tar.* 2>/dev/null | grep -v '\.sig$' | head -1 || true)
    [ -n "$f" ] || { echo "missing package $n in $PKG (build it: teknix-packages/build.sh $n)"; exit 1; }
    FILES+=("$f")
  done
  ssh_dev 'mkdir -p /var/tmp/teknix-feature'
  for f in "${FILES[@]}"; do echo "copying $(basename "$f")"; put_dev "$f" /var/tmp/teknix-feature; done
  [ ${#FILES[@]} = 0 ] || ssh_dev 'pacman -U --noconfirm --needed /var/tmp/teknix-feature/*.pkg.tar.* | tail -2'
  ssh_dev 'rm -rf /var/tmp/teknix-feature'
  add_extra
  ssh_dev "touch /etc/teknix/features; grep -qx '$NAME' /etc/teknix/features || echo '$NAME' >> /etc/teknix/features"
  echo "added $NAME" ;;
remove)
  remove_extra
  [ ${#NAMES[@]} = 0 ] || ssh_dev "pacman -Q ${NAMES[*]} >/dev/null 2>&1 && pacman -Rns --noconfirm ${NAMES[*]} | tail -2 || true"
  ssh_dev "[ -f /etc/teknix/features ] && sed -i '/^$NAME\$/d' /etc/teknix/features || true"
  echo "removed $NAME" ;;
*) echo "usage: $0 <board> <feature> add|remove [ssh target]"; exit 2 ;;
esac
