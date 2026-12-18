#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

# valor 0-255 de un canal en un píxel: px <png> <x> <y> <r|g|b>
px() { magick "$1" -format "%[fx:int(255*p{$2,$3}.$4)]" info:; }

# ---------- arasaka-lock-bg ----------

@test "bg: genera PNG del tamaño pedido" {
  run "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$status" -eq 0 ]
  [ "$(identify -format %wx%h "$BATS_TEST_TMPDIR/bg.png")" = "1280x360" ]
}

@test "bg: barra roja a la izquierda" {
  "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$(px "$BATS_TEST_TMPDIR/bg.png" 6 180 r)" -gt 200 ]
  [ "$(px "$BATS_TEST_TMPDIR/bg.png" 6 180 g)" -lt 80 ]
}

@test "bg: el centro queda negro para el diálogo" {
  "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  for c in r g b; do [ "$(px "$BATS_TEST_TMPDIR/bg.png" 640 180 $c)" -eq 0 ]; done
}

@test "bg: hay texto claro a la izquierda del centro" {
  "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  m=$(magick "$BATS_TEST_TMPDIR/bg.png" -crop 320x360+256+0 +repage -fx 'min(r,min(g,b))' -format "%[fx:int(255*maxima)]" info:)
  [ "$m" -gt 200 ]
}

@test "bg: usuario con % y @ no rompe" {
  run "$D/bin/arasaka-lock-bg" --size 800x300 --user 'a%b@c\d' --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$status" -eq 0 ]
  [ -s "$BATS_TEST_TMPDIR/bg.png" ]
}

@test "bg: sin --size y sin xrandr falla con mensaje" {
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  run env PATH="$BATS_TEST_TMPDIR/empty" "$D/bin/arasaka-lock-bg" --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$status" -eq 1 ]
  [[ "$output" == *"--size"* ]]
}

# ---------- arasaka-lock y arasaka-lock-saver ----------

# PATH mínimo (solo lo que usan los scripts) + los stubs que pida cada test; así no se cuelan los binarios reales
mkpath() { # mkpath <stub>...
  P="$BATS_TEST_TMPDIR/pbin"; mkdir -p "$P"
  for c in dirname readlink cat sleep env; do ln -sf "$(command -v $c)" "$P/$c"; done
  for s in "$@"; do
    printf '#!/bin/bash\n{ echo "ARGS:$*"; env; } > "%s/%s.out"\n' "$BATS_TEST_TMPDIR" "$s" > "$P/$s"; chmod +x "$P/$s"
  done
}

@test "lock: exporta fuente, colores y saver del tema" {
  mkpath xsecurelock
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  out="$BATS_TEST_TMPDIR/xsecurelock.out"
  grep -q '^XSECURELOCK_SAVER=.*/arasaka-lock-saver$' "$out"
  grep -q '^XSECURELOCK_AUTH_FOREGROUND_COLOR=#FB3048$' "$out"
  grep -q '^XSECURELOCK_AUTH_BACKGROUND_COLOR=black$' "$out"
  grep -q '^XSECURELOCK_AUTH_TIMEOUT=600$' "$out"
  grep -q '^XSECURELOCK_SHOW_DATETIME=1$' "$out"
  grep -q '^XSECURELOCK_BURNIN_MITIGATION=0$' "$out"
  grep -q '^XSECURELOCK_FONT=.*Mono' "$out"
}

@test "lock: sin xsecurelock usa i3lock" {
  mkpath i3lock
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  grep -q '^ARGS:.*-c' "$BATS_TEST_TMPDIR/i3lock.out"
}

@test "lock: sin xsecurelock ni i3lock sale con 1, nunca con 0" {
  mkpath
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 1 ]
  [[ "$output" == *"xsecurelock"* ]]
}

@test "saver: sin PNG se queda vivo (ventana negra) y no llama a display" {
  mkpath display
  rm -f "$D/lock-bg.png"
  run timeout 1 env -i PATH="$P" HOME="$HOME" XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 124 ]
  [ ! -e "$BATS_TEST_TMPDIR/display.out" ]
}

@test "saver: con PNG lo dibuja en la ventana de xsecurelock" {
  mkpath display
  "$D/bin/arasaka-lock-bg" --size 400x200 --out "$D/lock-bg.png"
  run env -i PATH="$P" HOME="$HOME" XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 0 ]
  grep -q -- "^ARGS:.*-window 0x123.*$D/lock-bg.png" "$BATS_TEST_TMPDIR/display.out"
}

@test "saver: sin XSCREENSAVER_WINDOW falla con mensaje" {
  mkpath
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 1 ]
  [[ "$output" == *"xsecurelock"* ]]
}
