#!/bin/bash
# Rootless build sandbox (bubblewrap). The toolchain is an Arch Linux ARM tree, mounted read-only; the TekNix repo is
# /teknix, and everything built goes to /teknix/work and /teknix/out. Nothing is installed on the host.
#   TEKNIX_TOOLCHAIN  the Arch Linux ARM tree (default: the RP4 project's build container)
# Usage: builder/box.sh <command...>
set -euo pipefail
T=$(cd "$(dirname "$0")/.." && pwd)
C=${TEKNIX_TOOLCHAIN:-$HOME/Projects/RP4Linux/rp4build/buildroot}
[ "$(uname -m)" = aarch64 ] || { echo "box.sh: needs an aarch64 host (builds are native)" >&2; exit 1; }
[ -x "$C/usr/bin/gcc" ] || { echo "box.sh: no toolchain at $C (set TEKNIX_TOOLCHAIN)" >&2; exit 1; }
command -v bwrap >/dev/null || { echo "box.sh: needs bubblewrap (bwrap) on the host" >&2; exit 1; }
mkdir -p "$T/work/home" "$T/out"
exec bwrap --unshare-user --unshare-pid --die-with-parent \
  --ro-bind "$C/usr" /usr --ro-bind "$C/etc" /etc --symlink usr/bin /bin --symlink usr/bin /sbin --symlink usr/lib /lib \
  --proc /proc --dev /dev --tmpfs /tmp --tmpfs /run --bind "$T/work/home" /home/build \
  --bind "$T" /teknix --ro-bind-try "$(readlink -f /etc/resolv.conf)" /etc/resolv.conf \
  --clearenv --setenv PATH /usr/bin --setenv HOME /home/build --setenv LANG C.UTF-8 \
  --setenv PYTHONPATH /teknix/work/src/pyelftools --setenv TEKNIX /teknix \
  --chdir /teknix "$@"
