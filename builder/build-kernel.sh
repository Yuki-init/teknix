#!/bin/bash
# [box.sh] Builds a TekNix kernel family: arm64 defconfig (or kernels/<family>/base.config) + kernels/<family>/config.fragment,
# out of tree in work/build/linux-<family>, from mainline (work/src/linux, pinned in builder/sources.conf) unless
# kernels/<family>/source.conf sets SRC (a tree under the repo) and COMMIT. Usage: builder/box.sh bash builder/build-kernel.sh <family>
# kernels/<family>/patches/*.patch are applied in order, in a worktree of the source (work/src/<tree>-<family>), reset
# to the pinned commit on every build: the shared checkout stays clean.
# Output out/kernel-<family>/: Image, dtbs/<vendor>/*.dtb, modules/lib/modules/<version>, config, SOURCE (commit).
# The mt6893 family (RP4 Pro) is still built in the RP4 project (31-build-kernel.sh).
set -euo pipefail
F=${1:?usage: build-kernel.sh <family>}
FRAG=/teknix/kernels/$F/config.fragment; [ -f "$FRAG" ] || { echo "no $FRAG"; exit 1; }
SRC=work/src/linux; COMMIT="mainline $(awk '$1=="linux"{print $3}' /teknix/builder/sources.conf)"
[ -f "/teknix/kernels/$F/source.conf" ] && . "/teknix/kernels/$F/source.conf"
S=/teknix/$SRC
[ -f "$S/Makefile" ] || { echo "no kernel source at $SRC (make fetch, or see kernels/$F/source.conf)"; exit 1; }
PATCHES=$(ls /teknix/kernels/$F/patches/*.patch 2>/dev/null || true)
if [ -n "$PATCHES" ]; then
  W=$S-$F; HEAD=$(git -C "$S" rev-parse HEAD)
  # relative paths: the worktree works both in the box (/teknix) and on the host
  [ -e "$W/.git" ] || git -C "$S" worktree add -q --relative-paths --detach "$W" "$HEAD"
  # clear the last build's patches first: with them in place git will not move to another commit
  git -C "$W" reset -q --hard; git -C "$W" clean -qfdx; git -C "$W" checkout -q --detach "$HEAD"
  # patch(1), not git apply: offsets and fuzz allowed, as the trees these patches come from (ROCKNIX) apply them
  for p in $PATCHES; do patch -d "$W" -p1 --forward --no-backup-if-mismatch -s < "$p" || { echo "patch does not apply: $p"; exit 1; }
    echo "patch: $(basename "$p")"; done
  S=$W; COMMIT="$COMMIT + $(echo "$PATCHES" | wc -w) patches ($(cd /teknix/kernels/$F/patches && ls *.patch | tr '\n' ' '))"
fi
B=/teknix/work/build/linux-$F; O=/teknix/out/kernel-$F; mkdir -p "$B"
export LOCALVERSION= KBUILD_BUILD_USER=teknix KBUILD_BUILD_HOST=teknix ARCH=arm64
k() { make -C "$S" O="$B" -j"$(nproc)" "$@"; }
if [ -f "/teknix/kernels/$F/base.config" ]; then cp "/teknix/kernels/$F/base.config" "$B/.config"; k -s olddefconfig
else k -s defconfig; fi
"$S"/scripts/kconfig/merge_config.sh -m -O "$B" "$B/.config" "$FRAG" >/dev/null
k -s olddefconfig
# every line of the fragment must have survived (a missing dependency drops a symbol silently)
bad=0
while IFS= read -r l; do
  case $l in CONFIG_*=*) grep -qxF "$l" "$B/.config" || { echo "not set as asked: $l (now: $(grep -E "^(# )?${l%%=*}[= ]" "$B/.config"))"; bad=1; } ;; esac
done < "$FRAG"
[ $bad = 0 ] || exit 1
k Image dtbs modules > "$B/build.log" 2>&1 || { tail -30 "$B/build.log"; exit 1; }
V=$(cat "$B/include/config/kernel.release")
rm -rf "$O"; mkdir -p "$O/dtbs"
cp "$B/arch/arm64/boot/Image" "$B/.config" "$O/"; mv "$O/.config" "$O/config"
(cd "$B/arch/arm64/boot/dts" && find . -name '*.dtb' -exec install -Dm644 {} "$O/dtbs/{}" \;)
k -s INSTALL_MOD_PATH="$O/modules" INSTALL_MOD_STRIP=1 modules_install
rm -f "$O/modules/lib/modules/$V/build"
echo "$COMMIT" > "$O/SOURCE"
echo "kernel $V ($(cat "$O/SOURCE")) in out/kernel-$F: Image $(du -h "$O/Image" | cut -f1), $(find "$O/dtbs" -name '*.dtb' | wc -l) dtbs"
