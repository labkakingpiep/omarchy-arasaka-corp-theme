#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { export ARASAKA_LOCK_SIZE=640x180; D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

@test "install copia el logo screensaver.txt del repo (no el de ~/.config/i3)" {
  cmp "$ROOT/screensaver/screensaver.txt" "$D/screensaver.txt"
}

@test "arasaka-saver: usa screensaver.txt de la sesión, tte con efecto al azar en rojo, sin rutas del i3 personal" {
  s="$D/bin/arasaka-saver"
  bash -n "$s"
  grep -q 'screensaver.txt' "$s"
  grep -q 'shuf -n1' "$s"
  ! grep -q '\.config/i3/' "$s"
  ! grep -qi 'e60012' "$s"
}

@test "arasaka-saver fuera de xscreensaver falla con mensaje claro" {
  run env -u XSCREENSAVER_WINDOW "$D/bin/arasaka-saver"
  [ "$status" -eq 1 ]
  [[ "$output" == *"xscreensaver"* ]]
}

@test "xshome/.xscreensaver apunta al saver instalado en --dest" {
  grep -q "$D/bin/arasaka-saver" "$D/xshome/.xscreensaver"
  grep -q '^programs:' "$D/xshome/.xscreensaver"
  grep -q 'mode:[[:space:]]*one' "$D/xshome/.xscreensaver"
}

@test "el .xscreensaver de la sesión no toca ~/.xscreensaver" {
  [[ "$D/xshome/.xscreensaver" != "$HOME/.xscreensaver" ]]
  grep -q 'xshome' "$ROOT/x11/i3/config"
}

@test "arasaka-saver encuentra el logo aunque xscreensaver cambie HOME (xshome)" {
  stub="$BATS_TEST_TMPDIR/stub"; mkdir -p "$stub"
  printf '#!/bin/bash\nprintf "%%s\\n" "$@" > "%s/args"\n' "$BATS_TEST_TMPDIR" > "$stub/tte"; chmod +x "$stub/tte"
  run env -u ARASAKA_HOME HOME="$D/xshome" TERM=xterm ARASAKA_SAVER_ONCE=1 XSCREENSAVER_WINDOW=1 PATH="$stub:$PATH" "$D/bin/arasaka-saver" --inner
  [ "$status" -eq 0 ]
  logo="$(grep -A1 -x -- '-i' "$BATS_TEST_TMPDIR/args" | tail -1)"
  [ -n "$logo" ]
  [ -f "$logo" ]
}

@test "arasaka-saver: todos los efectos terminan en rojo (--final-gradient-stops) y no usan cian ni violeta" {
  s="$D/bin/arasaka-saver"
  ! grep -q -- '--random-effect' "$s"
  n=$(sed -n '/^effects() {/,/^}/p' "$s" | grep -v -E '^effects\(\)' | grep -c '^[a-z]')
  [ "$n" -ge 10 ]
  sed -n '/^effects() {/,/^}/p' "$s" | grep -v -E '^effects\(\)' | grep '^[a-z]' | while read -r l; do [[ "$l" == *"--final-gradient-stops"* ]]; done
  ! grep -qi -E '5DF4FE|00ffff|8a2be2|a020f0' "$s"
}

@test "arasaka-saver redimensiona la terminal al tamaño de la ventana de xscreensaver (no 80x24)" {
  grep -q 'allowWindowOps: true' "$D/bin/arasaka-saver"
  grep -q '033\[16t' "$D/bin/arasaka-saver"
  grep -q '033\[8;' "$D/bin/arasaka-saver"
}

# fuente (en puntos a 96 DPI) que arasaka-saver pide a xterm para una ventana de <ancho> <alto>
fuente() {
  s="$BATS_TEST_TMPDIR/xt"; mkdir -p "$s"
  printf '#!/bin/bash\necho "  Width: %s"; echo "  Height: %s"\n' "$1" "$2" > "$s/xwininfo"
  printf '#!/bin/bash\nwhile [ $# -gt 0 ]; do [ "$1" = -fs ] && echo "$2"; shift; done\n' > "$s/xterm"; chmod +x "$s"/*
  XSCREENSAVER_WINDOW=1 PATH="$s:$PATH" "$D/bin/arasaka-saver"
}

@test "arasaka-saver: el logo ocupa el 75 % del ancho en cualquier monitor" {
  for z in "1366 768" "1920 1080" "2560 1440" "3840 2160" "5120 1440" "7680 2160"; do
    # 80 columnas; una celda de DejaVu Sans Mono mide 0.6021 del tamaño en píxeles (pt * 96/72)
    fuente $z | LC_ALL=C awk -v w="${z% *}" '{p=80*$1*96/72*0.6021/w; print w, p; exit !(p>0.74 && p<0.76)}'
  done
}
