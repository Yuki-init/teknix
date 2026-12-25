#!/bin/bash
# Adds or removes an optional feature on a running device, over SSH from the build machine. A feature is a folder,
# boards/<board>/features/<name>/ (or profiles/<profile>/features/<name>/), with any of:
#   packages.txt        packages from the repos (the device downloads them; nothing is built there)
#   local-packages.txt  our builds to install (from TEKNIX_PACKAGES, default ../teknix-packages/out), as in the image
#   overlay/, home/     files for the system and for alarm's home, as a layer's; removed again with the feature
#                       (the device lists them in /etc/teknix/features.d/<name>.files)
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
    [ -d "$d" ] && printf '%-12s %s\n' "$(basename "$d")" "$(cat "$d/packages.txt" "$d/local-packages.txt" 2>/dev/null | sed -n 's/^# //p;q')"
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
REPO=(); [ -f "$F/packages.txt" ] && mapfile -t REPO < <(sed 's/#.*//' "$F/packages.txt" | awk 'NF{print $1}')
LIST=/etc/teknix/features.d/$NAME.files
# a layer's files, as root (overlay/) or alarm (home/), unpacked on the device; their paths go to $LIST
put_tree() {
  local src=$1 dest=$2 owner=$3
  [ -d "$src" ] || return 0
  (cd "$src" && find . -type f -o -type l) | sed "s|^\.|${dest%/}|" | ssh_dev "mkdir -p /etc/teknix/features.d; cat >> $LIST"
  tar -C "$src" --owner="$owner" --group="$owner" --numeric-owner -cf - . | ssh_dev "tar -C $dest --numeric-owner --no-overwrite-dir -xpf -"
}
ssh_dev 'grep -q "^BOARD='"$BOARD"'$" /etc/teknix/board.conf' || { echo "$DEV is not a TekNix $BOARD"; exit 1; }
# a read-only system (docs/immutable.md) takes packages as add-ons, from teknix-layer (step 2), not with pacman
ssh_dev 'test ! -f /run/teknix-system' || { echo "$DEV runs a read-only system: features become add-ons (docs/immutable.md, step 2)"; exit 1; }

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
  # the repo packages this feature brings, not ones the system already had: only these go again on remove
  [ ${#REPO[@]} = 0 ] || { echo "installing ${#REPO[@]} packages from the repos on the device"
    ssh_dev "mkdir -p /etc/teknix/features.d; touch /etc/teknix/features.d/$NAME.packages
      for p in ${REPO[*]}; do pacman -Q \$p >/dev/null 2>&1 || echo \$p; done >> /etc/teknix/features.d/$NAME.packages
      pacman -S --noconfirm --needed ${REPO[*]} | tail -2"; }
  ssh_dev "rm -f $LIST"; put_tree "$F/overlay" / 0; put_tree "$F/home" /home/alarm 1000
  ssh_dev 'systemctl daemon-reload'
  add_extra
  ssh_dev "touch /etc/teknix/features; grep -qx '$NAME' /etc/teknix/features || echo '$NAME' >> /etc/teknix/features"
  echo "added $NAME" ;;
remove)
  remove_extra
  ssh_dev "[ -f $LIST ] && xargs -r -d '\n' rm -f < $LIST; rm -f $LIST; systemctl daemon-reload"
  # only what is still installed; -Rns also takes their dependencies that nothing else needs
  ssh_dev "P=/etc/teknix/features.d/$NAME.packages; p=\$(pacman -Qq ${NAMES[*]} \$(cat \$P 2>/dev/null) 2>/dev/null)
    [ -z \"\$p\" ] || pacman -Rns --noconfirm \$p | tail -2; rm -f \$P"
  ssh_dev "[ -f /etc/teknix/features ] && sed -i '/^$NAME\$/d' /etc/teknix/features || true"
  echo "removed $NAME" ;;
*) echo "usage: $0 <board> <feature> add|remove [ssh target]"; exit 2 ;;
esac
