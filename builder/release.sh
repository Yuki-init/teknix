#!/bin/bash
# [laptop] Makes the release files of built boards (make <board>-image first) in out/release/<version>/:
#   teknix-<board>-<version>.img.xz        the whole-card image, xz-compressed (Etcher, Raspberry Pi Imager and
#                                          `xz -dc | dd` write it as it is)
#   teknix-<board>-<version>.packages      the exact package versions in it
#   teknix-<board>-<version>-boot_b.img    boards booted from an Android boot image (rp4pro): the kernel, for boot_b
#   SHA256SUMS                             of every file above
# The version is the build's (out/<board>/teknix-<board>.version, YYYYMMDD). Boards built on different days can share a
# release, so that each one is the image that was tested: TEKNIX_RELEASE=<version> names it (the newest build's day),
# and each board's files keep their own version.
# The release notes and install guides are docs/releases/<version>.md and docs/install/<board>.md.
# Usage: builder/release.sh <board>...
set -euo pipefail
T=$(cd "$(dirname "$0")/.." && pwd)
[ $# -ge 1 ] || { echo "usage: $0 <board>..."; exit 2; }
V=
[ "${TEKNIX_DEV:-0}" != 1 ] || { echo "TEKNIX_DEV is set: not for a release"; exit 1; }
for b in "$@"; do
  O=$T/out/$b
  for f in "teknix-$b.img" "teknix-$b.img.sha256" "teknix-$b.version" "teknix-$b-root.packages"; do
    [ -f "$O/$f" ] || { echo "$b: no out/$b/$f (make $b-image)"; exit 1; }
  done
  v=$(cat "$O/teknix-$b.version"); eval "BV_${b//-/_}=$v"
  [ -z "$V" ] || [ "$v" = "$V" ] || [ -n "${TEKNIX_RELEASE:-}" ] \
    || { echo "$b is version $v, the others $V: TEKNIX_RELEASE=<version> to release them together"; exit 1; }
  V=$v
  (cd "$O" && sha256sum -c --quiet "teknix-$b.img.sha256") || { echo "$b: the image does not match its checksum"; exit 1; }
  # rp4pro: the Wi-Fi/BT/amp firmware is proprietary and partly one device's own: never in a release
  if [ -f "$O/teknix-$b.firmware" ] || [ "$b" = rp4pro ]; then
    [ "$(cat "$O/teknix-$b.firmware" 2>/dev/null)" = import ] \
      || { echo "$b: built with the device firmware in it (TEKNIX_RP4_FIRMWARE=include): rebuild without it"; exit 1; }
  fi
  if [ -f "$O/teknix-$b-boot_b.img" ]; then
    (cd "$O" && sha256sum -c --quiet "teknix-$b-boot_b.img.sha256") || { echo "$b: the boot_b image does not match its checksum"; exit 1; }
  fi
done
V=${TEKNIX_RELEASE:-$V}
[[ $V =~ ^[0-9]{8}(\.[0-9]+)?$ ]] || { echo "TEKNIX_RELEASE=$V: want YYYYMMDD"; exit 1; }
[ -f "$T/docs/releases/$V.md" ] || echo "note: no docs/releases/$V.md yet (the release notes)"
R=$T/out/release/$V; mkdir -p "$R"
for b in "$@"; do
  O=$T/out/$b; bv=BV_${b//-/_}; n=teknix-$b-${!bv}
  echo "$b: compressing $(du -h "$O/teknix-$b.img" | cut -f1) image"
  xz -T0 -6 -c "$O/teknix-$b.img" > "$R/$n.img.xz.part" && mv "$R/$n.img.xz.part" "$R/$n.img.xz"
  # the compressed file must give back the image it was made from
  [ "$(xz -dc "$R/$n.img.xz" | sha256sum | cut -d' ' -f1)" = "$(cut -d' ' -f1 "$O/teknix-$b.img.sha256")" ] ||
    { echo "$b: $n.img.xz does not decompress to the image"; exit 1; }
  cp "$O/teknix-$b-root.packages" "$R/$n.packages"
  [ -f "$O/teknix-$b-boot_b.img" ] && cp "$O/teknix-$b-boot_b.img" "$R/$n-boot_b.img"
done
(cd "$R" && sha256sum -- *.img.xz *.packages $(ls -- *-boot_b.img 2>/dev/null) > SHA256SUMS)
# GitHub takes at most 2 GiB per release file: a larger .img.xz goes up in parts (.part1, .part2, ...), which the
# install guide joins (cat, or copy /b). SHA256SUMS checks the parts and the joined file.
for x in "$R"/*.img.xz; do
  [ "$(stat -c %s "$x")" -gt $((2000 * 1048576)) ] || continue
  rm -f "$x".part*; split -b 1900M -d -a1 --numeric-suffixes=1 "$x" "$x.part"
  [ "$(cat "$x".part* | sha256sum | cut -d' ' -f1)" = "$(sha256sum < "$x" | cut -d' ' -f1)" ] \
    || { echo "$(basename "$x"): the parts do not join back to it"; exit 1; }
  (cd "$R" && sha256sum -- "$(basename "$x")".part* >> SHA256SUMS); rm -f "$x"
  echo "$(basename "$x"): over 2 GiB, split into $(ls "$x".part* | wc -l) parts"
done
cat "$R/SHA256SUMS"
ls -la "$R"
