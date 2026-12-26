#!/bin/bash
# Builds a board's boot firmware into out/<board>/. Runs in the box (builder/box.sh), called by the Makefile.
#   uboot-extlinux, uboot-script  BL31 (TF-A from source, or a rkbin blob) + U-Boot -> out/<board>/$UBOOT_IMAGE + install.txt
#   android-bootimg nothing here yet (rp4pro: the RP4 project builds its boot image)
# Builds shared by several boards (one TF-A platform, one U-Boot defconfig) happen once, under work/build.
# boards/<board>/uboot-patches/*.patch are applied in order, in a U-Boot worktree of the board's own
# (work/src/uboot-<board>, reset to the pinned commit each build), built in work/build/uboot-<board>.
set -euo pipefail
cd "${TEKNIX:-$(dirname "$0")/..}"; T=$PWD
board=${1:?usage: build-boot.sh <board>}
[ -f "boards/$board/board.conf" ] || { echo "no board $board" >&2; exit 1; }
# shellcheck disable=SC1090
. "boards/$board/board.conf"
O=$T/out/$board; mkdir -p "$O" work/build
J=$(nproc)
# Reproducible builds: timestamps come from the source commit, so the same sources give the same bytes.
export SOURCE_DATE_EPOCH=$(git -C work/src/uboot log -1 --format=%ct)

blob() {  # rkbin:<path> -> absolute path
  case $1 in rkbin:*) local f=$T/work/src/rkbin/bin/${1#rkbin:}; [ -f "$f" ] || { echo "missing $f" >&2; exit 1; }; echo "$f";;
             *) echo "unknown source in '$1'" >&2; exit 1;; esac
}

case $BOOT_METHOD in
android-bootimg)
  echo "$board: boot image comes from the RP4 project for now (rp4pro/build/laptop/31-build-kernel.sh, 32-make-bootimg.sh)"
  exit 0;;
uboot-extlinux|uboot-script) ;;
*) echo "$board: unknown BOOT_METHOD $BOOT_METHOD" >&2; exit 1;;
esac

# --- BL31
case $BL31 in
tfa:*)
  plat=${BL31#tfa:}; b=$T/work/build/tfa-$plat
  (
    flock 9
    echo "$board: TF-A $plat"
    make -s -C work/src/tfa BUILD_BASE="$b" PLAT="$plat" DEBUG=0 -j"$J" bl31
  ) 9>"$T/work/build/.tfa-$plat.lock"
  bl31=$b/$plat/release/bl31.bin;;
*) bl31=$(blob "$BL31");;
esac
[ -f "$bl31" ] || { echo "$board: no BL31 at $bl31" >&2; exit 1; }

# --- U-Boot (out-of-tree build per defconfig, or per board when it has patches)
us=$T/work/src/uboot; ub=$T/work/build/uboot-$UBOOT_DEFCONFIG; lock=uboot-$UBOOT_DEFCONFIG
PATCHES=$(ls "$T/boards/$board/uboot-patches/"*.patch 2>/dev/null || true)
if [ -n "$PATCHES" ]; then
  w=$T/work/src/uboot-$board; head=$(git -C "$us" rev-parse HEAD)
  [ -e "$w/.git" ] || git -C "$us" worktree add -q --relative-paths --detach "$w" "$head"
  git -C "$w" checkout -q --detach "$head"; git -C "$w" reset -q --hard; git -C "$w" clean -qfdx
  for p in $PATCHES; do git -C "$w" apply "$p" || { echo "$board: U-Boot patch does not apply: $p" >&2; exit 1; }
    echo "$board: U-Boot patch $(basename "$p")"; done
  us=$w; ub=$T/work/build/uboot-$board; lock=uboot-$board
fi
# CONFIG_PYLIBFDT=: U-Boot builds its own dtc (the toolchain's 1.8.1 is too strict for v2026.10's binman templates)
# but not its Python libfdt, which needs swig and setuptools; binman uses the toolchain's installed libfdt module.
args=(CONFIG_PYLIBFDT= BL31="$bl31")
[ -n "${TPL:-}" ] && args+=(ROCKCHIP_TPL="$(blob "$TPL")")
(
  flock 9
  echo "$board: U-Boot $UBOOT_DEFCONFIG"
  if [ ! -f "$ub/.config" ]; then
    make -s -C "$us" O="$ub" "${UBOOT_DEFCONFIG}_defconfig"
    # Host tools without OpenSSL: v2026.10's signing code needs the ENGINE API, gone from OpenSSL 4. We don't sign
    # images (kwbimage, Marvell only, forces it back on). The EFI capsule tool needs gnutls, which the toolchain lacks; we don't make capsules.
    sed -i -e 's/^CONFIG_TOOLS_LIBCRYPTO=y/# CONFIG_TOOLS_LIBCRYPTO is not set/' \
           -e 's/^CONFIG_TOOLS_KWBIMAGE=y/# CONFIG_TOOLS_KWBIMAGE is not set/' \
           -e 's/^CONFIG_TOOLS_MKEFICAPSULE=y/# CONFIG_TOOLS_MKEFICAPSULE is not set/' "$ub/.config"
    make -s -C "$us" O="$ub" olddefconfig
  fi
  make -s -C "$us" O="$ub" "${args[@]}" -j"$J"
) 9>"$T/work/build/.$lock.lock"

cp "$ub/$UBOOT_IMAGE" "$O/"
(cd "$O" && sha256sum "$UBOOT_IMAGE" > "$UBOOT_IMAGE.sha256")
cat > "$O/install.txt" <<EOT
$BOARD_NAME boot firmware
  U-Boot   $(cat work/src/uboot/.git/teknix-ref) ($UBOOT_DEFCONFIG)$([ -n "$PATCHES" ] && printf '\n  patches  %s' $(cd "$T/boards/$board/uboot-patches" && ls *.patch))
  BL31     $BL31
  TPL      ${TPL:-none}
Write to the SD card (NOT the partition) at ${UBOOT_OFFSET_KB} KiB, before the first partition:
  sudo dd if=$UBOOT_IMAGE of=/dev/<card> bs=1K seek=$UBOOT_OFFSET_KB conv=fsync,notrunc
The first partition must start at 16 MiB or later so it does not overlap.
EOT
echo "$board: out/$board/$UBOOT_IMAGE"
