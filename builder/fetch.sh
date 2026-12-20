#!/bin/bash
# Clones the pinned sources (builder/sources.conf) into work/src. With names, only those. Runs in the box.
# An existing checkout is moved to its pinned ref if it is not there already.
set -euo pipefail
cd "${TEKNIX:-$(dirname "$0")/..}"
want=" $* "
while read -r name repo ref subs; do
  [ -z "$name" ] || [ "${name#\#}" != "$name" ] && continue
  [ $# -eq 0 ] || [ "${want/ $name /}" != "$want" ] || continue
  d=work/src/$name
  if [ ! -d "$d/.git" ]; then
    echo "fetch: $name $ref"; mkdir -p work/src
    git init -q "$d"; git -C "$d" remote add origin "$repo"
  fi
  if [ "$(cat "$d/.git/teknix-ref" 2>/dev/null)" != "$ref" ]; then
    echo "fetch: $name -> $ref"
    git -C "$d" fetch -q --depth 1 origin "$ref"
    git -C "$d" -c advice.detachedHead=false checkout -q FETCH_HEAD
    echo "$ref" > "$d/.git/teknix-ref"
  fi
  for s in ${subs//,/ }; do
    [ -e "$d/$s/.git" ] || { echo "fetch: $name submodule $s"; git -C "$d" submodule update -q --init --depth 1 -- "$s"; }
  done
done < builder/sources.conf
