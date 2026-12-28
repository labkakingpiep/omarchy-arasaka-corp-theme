#!/bin/bash
# Despliega x11/ a la sesión aislada ~/.config/i3-arasaka (no toca ~/.config/i3 ni ajustes globales).
set -euo pipefail
SRC="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
DEST="$HOME/.config/i3-arasaka"
REQUIRED="xdotool eww picom ghostty dunst rofi feh magick jq xscreensaver xsecurelock xss-lock tte i3 xrandr curl python3"

check_deps() {
  local missing=() c
  for c in $REQUIRED; do command -v "$c" >/dev/null 2>&1 || missing+=("$c"); done
  if [ ${#missing[@]} -gt 0 ]; then echo "Faltan: ${missing[*]}" >&2; return 1; fi
  echo "Dependencias OK"
}

# eww sin Wayland (la sesión es X11)
build_eww() {
  command -v cargo >/dev/null || { echo "falta cargo" >&2; exit 1; }
  cargo install --locked --git https://github.com/elkowar/eww --no-default-features --features x11 --root "$HOME/.local" eww
}

MODE=install
while [ $# -gt 0 ]; do
  case "$1" in
    --dest) DEST="$2"; shift 2 ;;
    --check) MODE=check; shift ;;
    --build-eww) MODE=build-eww; shift ;;
    *) echo "uso: $0 [--dest DIR] | --check | --build-eww" >&2; exit 2 ;;
  esac
done
[ "$MODE" = check ] && { check_deps; exit $?; }
[ "$MODE" = build-eww ] && { build_eww; exit $?; }

mkdir -p "$DEST/bin"

# copia un archivo; si el destino existe y difiere, lo respalda una vez (<archivo>.bak-<fecha>)
put() { # put <origen> <destino>
  if [ -f "$2" ] && ! cmp -s "$1" "$2"; then
    cp -p "$2" "$2.bak-$(date +%Y%m%d-%H%M%S)"
  fi
  cmp -s "$1" "$2" 2>/dev/null || install -m "$(stat -c %a "$1")" "$1" "$2"
}

put "$SRC/i3/config" "$DEST/config"
# ajustes por máquina: se crea vacío una vez y nunca se pisa (ver i3/local.conf.example)
[ -e "$DEST/local.conf" ] || : > "$DEST/local.conf"
[ -f "$SRC/i3/i3status.conf" ] && put "$SRC/i3/i3status.conf" "$DEST/i3status.conf"

for f in "$SRC"/bin/*; do put "$f" "$DEST/bin/$(basename "$f")"; done

# resto de componentes (eww, picom, kitty, dunst, rofi, saver, ...), si existen
for d in eww picom kitty dunst rofi saver; do
  [ -d "$SRC/$d" ] || continue
  while IFS= read -r -d '' f; do
    rel="${f#$SRC/}"; mkdir -p "$DEST/$(dirname "$rel")"; put "$f" "$DEST/$rel"
  done < <(find "$SRC/$d" -type f -print0)
done
mkdir -p "$DEST/backgrounds"
put "$SRC/../backgrounds/00-arasaka-1920x1080.png" "$DEST/backgrounds/00-arasaka-1920x1080.png"
# ghostty aislado: config/CSS del repo con __CONFIG_DIR__ resuelto + overrides X11
mkdir -p "$DEST/ghostty/assets" "$DEST/ghostty/shaders"
for f in "$SRC"/../ghostty/assets/*; do put "$f" "$DEST/ghostty/assets/$(basename "$f")"; done
tmp=$(mktemp)
# versiones viejas de ghostty rechazan opciones del repo: se adapta la copia instalada (ARASAKA_GHOSTTY_VERSION fuerza una)
GV="${ARASAKA_GHOSTTY_VERSION:-$(ghostty --version 2>/dev/null | sed -nE '1s/^Ghostty ([0-9]+(\.[0-9]+)+).*/\1/p' || true)}"
ghostty_menor_que() { [ -n "$GV" ] && [ "$GV" != "$1" ] && [ "$(printf '%s\n' "$GV" "$1" | sort -V | head -n1)" = "$GV" ]; }
# iFocus no existe antes de 1.3: sin él el shader entero no compila (se pierde solo el cambio de esquinas por foco)
if ghostty_menor_que 1.3; then sed 's/(iFocus > 0) ? 1.0 : 0.0/1.0/; /iFocus/d' "$SRC/ghostty/arasaka-hud-x11.glsl" > "$tmp"
else cat "$SRC/ghostty/arasaka-hud-x11.glsl" > "$tmp"; fi
put "$tmp" "$DEST/ghostty/shaders/arasaka-hud.glsl"
sed -e "s#__CONFIG_DIR__#$DEST/ghostty#g" -e "/netrunner-status.png/d" -e "/background-repeat: no-repeat;/d" -e "/background-position: calc(100%/d" "$SRC/../ghostty/gtk-arasaka.css" > "$tmp"; put "$tmp" "$DEST/ghostty/gtk-arasaka.css"
{ sed "s#__CONFIG_DIR__#$DEST/ghostty#g" "$SRC/../ghostty/config"; cat "$SRC/ghostty/x11-overrides.conf"
  echo "# Ajustes propios de este equipo: install.sh nunca toca ese archivo (puede no existir)"
  echo "config-file = ?\"$DEST/ghostty/local.conf\""; } > "$tmp"
if ghostty_menor_que 1.2; then
  sed -i -E -e 's/^(gtk-toolbar-style|async-backend|background-image[a-z-]*) = /# (requiere ghostty 1.2) &/' \
    -e 's/^(shell-integration-features = no-cursor),ssh-env$/\1/' -e '/^keybind = /s/arrow_(up|down|left|right)/\1/' "$tmp"
  echo "aviso: ghostty $GV es anterior a 1.2; se desactivaron el logo de fondo y otras opciones que no admite" >&2
fi
put "$tmp" "$DEST/ghostty/config"

# screensaver: logo del repo + .xscreensaver aislado (HOME de la sesión = $DEST/xshome)
put "$SRC/../screensaver/screensaver.txt" "$DEST/screensaver.txt"
mkdir -p "$DEST/xshome"
sed "s#@DEST@#$DEST#g" "$SRC/saver/xscreensaver.in" > "$tmp"; put "$tmp" "$DEST/xshome/.xscreensaver"; rm -f "$tmp"

# fondo del bloqueo (xsecurelock): se genera al tamaño real de la pantalla; ARASAKA_LOCK_SIZE=WxH fuerza uno (tests)
if "$DEST/bin/arasaka-lock-bg" ${ARASAKA_LOCK_SIZE:+--size "$ARASAKA_LOCK_SIZE"} --out "$DEST/lock-bg.tmp.png" 2>/dev/null; then
  mv -f "$DEST/lock-bg.tmp.png" "$DEST/lock-bg.png"
else
  rm -f "$DEST/lock-bg.tmp.png"
  echo "aviso: no se pudo generar el fondo del bloqueo; se usará fondo negro (reintente con x11/install.sh dentro de la sesión X)" >&2
fi

# assets de eww: SVG de omawidgets + esquina inferior derecha (hud-corner rotada 180°)
mkdir -p "$DEST/eww/assets"
for f in hud-corner hud-divider arasaka-crest; do put "$SRC/../omawidgets/assets/$f.svg" "$DEST/eww/assets/$f.svg"; done
sed -e 's#<path#<g transform="rotate(180 8 8)"><path#' -e 's#</svg>#</g></svg>#' "$SRC/../omawidgets/assets/hud-corner.svg" > "$DEST/eww/assets/hud-corner-br.svg"
echo "Instalado en $DEST"
