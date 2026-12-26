# handheld-mini profile hooks for builder/build-image.sh: sway + SimpleMenu / RetroArch, no ES-DE, no desktop.
# Buildbot cores as in handheld-lite: BUILDBOT_CORES (board.conf) or this profile's default.
# ROM folders: the systems this class of device plays, up to the N64, the PS1 and the PSP (ES-DE's system names; one per
# system, no regional duplicates). ROM_SYSTEMS (board.conf) overrides.
ROM_SYSTEMS=${ROM_SYSTEMS:-nes fds snes n64 gb gbc gba mastersystem gamegear sg-1000 megadrive megacd sega32x pcengine pcenginecd ngp ngpc psx psp ports tools}
BUILDBOT_CORES=${BUILDBOT_CORES:-pcsx_rearmed mednafen_ngp}
CORES=${CORES:-$W/dl/cores}; BUILDBOT=https://buildbot.libretro.com/nightly/linux/aarch64/latest

host_prepare() {
  [ -n "${BUILDBOT_CORES:-}" ] || return 0
  mkdir -p "$CORES"; local c
  for c in $BUILDBOT_CORES; do
    [ -f "$CORES/${c}_libretro.so" ] && continue
    echo "downloading $c from the libretro buildbot"
    curl -fL --retry 3 -o "$CORES/$c.zip" "$BUILDBOT/${c}_libretro.so.zip"
    bsdtar -xf "$CORES/$c.zip" -C "$CORES"; rm "$CORES/$c.zip"
    (cd "$CORES" && sha256sum "${c}_libretro.so" >> SHA256SUMS)
  done
  (cd "$CORES" && sha256sum -c --quiet SHA256SUMS) && echo "cores match ${CORES#"$T"/}/SHA256SUMS"
}

configure() {
  in_root systemctl enable teknix-handheld 2>&1 | grep -vi created || true
}

user_setup() {
  mkdir -p "$H/.config/retroarch/cores" "$H/.config/retroarch/system"
  local c; for c in $BUILDBOT_CORES; do install -m644 "$CORES/${c}_libretro.so" "$H/.config/retroarch/cores/"; done
  chown -R 1000:1000 "$H/.config/retroarch"
  # a ROM folder for each of ROM_SYSTEMS (ES-DE's paths, teknix-frontend-common); each must have a launcher here
  as_alarm python3 -I -c '
import importlib.machinery as m, importlib.util as u, os, sys
l = m.SourceFileLoader("esde", "/usr/lib/teknix/frontends/esde_setup.py")
e = u.module_from_spec(u.spec_from_loader(l.name, l)); l.exec_module(e)
f, systems, bad = e.Finder(), e.systems(), []
for sid in sys.argv[1:]:
    s = systems.get(sid)
    if not s or not any(e.to_pegasus(c, f, s) for _, c in s["commands"]):
        bad.append(sid); continue
    os.makedirs(s["path"], exist_ok=True)
print("ROM folders:", " ".join(x for x in sys.argv[1:] if x not in bad))
if bad:
    sys.exit("no emulator for: " + " ".join(bad))' $ROM_SYSTEMS
}
