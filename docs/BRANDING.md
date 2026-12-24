# Branding

TekNix's brand is ASCII art drawn in the current theme's colours, like Omarchy's own: no fixed brand colour.
Everything is in the teknix-packages repo, `teknix-branding/`.

## The art
- `wordmark.txt`: TEKNIX, 47x7, the source of the rest.
- `logo.txt`: the wordmark doubled, 94x14. Screensaver, `omarchy-show-logo`.
- `icon.txt`: a handheld with TX on its screen, 44x19. The About box.
- `logo.svg`, `wordmark.path`: the wordmark as pixels, for the desktop's startup screen.
- `backgrounds/`, `backgrounds.list`: the theme wallpapers, made by `make-backgrounds.py <copy of /usr/share/omarchy/themes>`.
  Run it again when Omarchy adds a theme: a new theme keeps its Omarchy wallpaper until then.

To change the art, edit the glyphs in `make-art.py`, run it, and commit the outputs.

## How it reaches the desktop
Omarchy's packages put their name back on every upgrade: `omarchy-settings` rewrites `/etc/os-release` from its
install script. So `teknix-rebrand` runs from a pacman hook (`95-teknix-rebrand.hook`) after every transaction that
installs or upgrades `omarchy`, `omarchy-settings`, `omarchy-themes-backgrounds` or `teknix-branding`. Running it again changes nothing.

| Where | What it changes |
|---|---|
| `/etc/os-release`, `/etc/issue` | TekNix, version from the package |
| Screensaver, About box | Omarchy's logo.txt/icon.txt, and each user's copy while it is still Omarchy's (custom art stays) |
| Menus, bar, notifications, setup tips | "Omarchy" -> "TekNix" in all 50 translations: text values only, never lookup keys or plugin authors |
| Bar menu button | a "T" in the bar's font in place of Omarchy's glyph |
| About box | OS line "TekNix <version>"; the line under it shows the device (`/etc/teknix/board.conf`) |
| Desktop startup screen | the wordmark, shaded from the theme's accent colour |
| Theme wallpapers | the 21 "omarchy" wallpapers: TekNix's wordmark in the theme's accent on its background (colors.toml); rose-pine's plants picture keeps its plants |

If Omarchy changes the layout of a file the script edits, the script says so and leaves that file alone, so a
change upstream never breaks the desktop.

## Not rebranded
- Command names (`omarchy-*`) and the menu's internal ids.
- Messages Omarchy's own tools print in a terminal (about 70, mostly in theme, update, reset and secure-boot tools).
- Strings about Omarchy features TekNix does not use now read "TekNix" (for example "Reinstall from the TekNix
  ISO"). Those features are hidden or replaced as TekNix gets its own (teknix-update).
- Omarchy's MIT licence and plugin authorship stay as they are.

## Still to do
- Handheld mode (ES-DE) splash and theme; boot splash on the U-Boot boards.
- Check the startup screen on a device.
