#!/bin/bash
# Despliega x11/ a la sesión aislada ~/.config/i3-arasaka (no toca ~/.config/i3 ni ajustes globales).
set -euo pipefail
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$HOME/.config/i3-arasaka"
while [ $# -gt 0 ]; do
  case "$1" in
    --dest) DEST="$2"; shift 2 ;;
    *) echo "uso: $0 [--dest DIR]" >&2; exit 2 ;;
  esac
done

mkdir -p "$DEST/bin"

# copia un archivo; si el destino existe y difiere, lo respalda una vez (<archivo>.bak-<fecha>)
put() { # put <origen> <destino>
  if [ -f "$2" ] && ! cmp -s "$1" "$2"; then
    cp -p "$2" "$2.bak-$(date +%Y%m%d-%H%M%S)"
  fi
  cmp -s "$1" "$2" 2>/dev/null || install -m "$(stat -c %a "$1")" "$1" "$2"
}

put "$SRC/i3/config" "$DEST/config"
[ -f "$SRC/i3/i3status.conf" ] && put "$SRC/i3/i3status.conf" "$DEST/i3status.conf"

for f in "$SRC"/bin/*; do put "$f" "$DEST/bin/$(basename "$f")"; done

# resto de componentes (eww, picom, kitty, dunst, rofi, saver, ...), si existen
for d in eww picom kitty dunst rofi saver ghostty; do
  [ -d "$SRC/$d" ] || continue
  while IFS= read -r -d '' f; do
    rel="${f#$SRC/}"; mkdir -p "$DEST/$(dirname "$rel")"; put "$f" "$DEST/$rel"
  done < <(find "$SRC/$d" -type f -print0)
done
mkdir -p "$DEST/backgrounds"
put "$SRC/../backgrounds/00-arasaka-1920x1080.png" "$DEST/backgrounds/00-arasaka-1920x1080.png"
echo "Instalado en $DEST"
