# Arasaka Corp desktop on X11 (i3)

Port of the Omarchy/Hyprland `arasaka-corp` desktop to an **isolated i3 session** ("i3 Arasaka" in the login screen).
It never touches `~/.config/i3`, `~/.xscreensaver`, `~/.config/ghostty` or any global terminal/rofi config:
everything lives in `~/.config/i3-arasaka/`.

| Piece | Implementation |
|---|---|
| Top bar (workspaces, clock, stats, tray) | eww `bar` (dock, reserves 48px) fed by `i3-msg -t subscribe` |
| Performance / Battery / Power profile cards | eww `card-sys`, `card-bat`, `card-pwr`; real data via `arasaka-stats`, `arasaka-battery`, `arasaka-power` |
| Wallpaper | `arasaka-wallpaper` composes `backgrounds/00-arasaka-1920x1080.png` to the real monitor size (xrandr) without cropping the logo |
| Terminal | ghostty with the repo's config, samurai watermark, CRT/HUD shader and GTK CSS (`arasaka-term`) |
| Transparency | picom (needed to see the "netrunner" status behind ghostty) |
| Launcher / notifications | rofi (`Super+d`) and dunst with the repo palette |
| Screensaver | xscreensaver + `tte` running the repo's `screensaver.txt` |

## Install

```bash
./x11/install.sh --check        # lists missing dependencies
./x11/install.sh --build-eww    # eww without Wayland (cargo install --locked; Debian's rustc 1.85 needs the lockfile)
./x11/install.sh                # deploys to ~/.config/i3-arasaka (idempotent; differing files are backed up as *.bak-<date>)
```

Dependencies: i3, eww, picom, ghostty, dunst, rofi, feh, ImageMagick (`magick`), jq, xdotool, xscreensaver, tte, python3, bats (tests).
ghostty is not packaged for Debian: build the release tarball with zig 0.17.x using
`zig build -Doptimize=ReleaseFast -Dgtk-wayland=false -Dgtk-x11=true -p ~/.local`.

The session entry (`/usr/share/xsessions/*.desktop`) must point to `/usr/local/bin/i3-arasaka-session`
(copy of `x11/bin/arasaka-session`; the login manager cannot read a `700` home).

## Tests

```bash
bats x11/tests
```

## Differences from the Hyprland original (honest list)

- **CRT phosphor glow** (Hyprland `screen_shader`) is not portable. Only ghostty's own HUD shader is used.
- Cards are drawn with eww at **1.5x** the logical size of the QML cards (the originals are shown at 2x HiDPI). The CPU card shows one bar per thread.
- Card animations are poll-based (2s/10s/5s), not QML animations.
- Cards are override-redirect windows lowered to the bottom (`arasaka-lower`) so tiled windows cover them, as the layer-shell widgets do on Hyprland.
- No battery on desktops: the Battery card shows "AC POWER - NO BATTERY".
- Bar icons that depend on Omarchy/Waybar modules are not ported; the bar shows workspaces, clock, CPU, RAM, volume, network and the tray.
- Ghostty: `window-decoration = none`, `background-opacity = 0.95` and `font-size = 12` are X11 overrides (`x11/ghostty/x11-overrides.conf`).
- Plymouth/SDDM theming is out of scope (login manager is GDM).

## Uninstall

```bash
rm -rf ~/.config/i3-arasaka
sudo rm /usr/share/xsessions/<i3-arasaka>.desktop /usr/local/bin/i3-arasaka-session
```
