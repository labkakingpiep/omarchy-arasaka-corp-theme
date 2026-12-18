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
