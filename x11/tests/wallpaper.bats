#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
WP="$ROOT/x11/bin/arasaka-wallpaper"

dims() { identify -format '%wx%h' "$1"; }

@test "genera PNG 5120x1440 (ultrawide)" {
  run "$WP" --size 5120x1440 --out "$BATS_TEST_TMPDIR/w.png"
  [ "$status" -eq 0 ]
  [ "$(dims "$BATS_TEST_TMPDIR/w.png")" = "5120x1440" ]
}

@test "genera PNG 1920x1080 (16:9)" {
  "$WP" --size 1920x1080 --out "$BATS_TEST_TMPDIR/w.png"
  [ "$(dims "$BATS_TEST_TMPDIR/w.png")" = "1920x1080" ]
}

@test "genera PNG 1920x1200 (más alto que 16:9) sin fallar" {
  "$WP" --size 1920x1200 --out "$BATS_TEST_TMPDIR/w.png"
  [ "$(dims "$BATS_TEST_TMPDIR/w.png")" = "1920x1200" ]
}

@test "el borde derecho conserva el logo: pixel rojo brillante en el cuarto inferior derecho" {
  "$WP" --size 5120x1440 --out "$BATS_TEST_TMPDIR/w.png"
  # logo ARASAKA original ocupa x 1516-1856 / y 985-1025 de 1920x1080 -> region a escala 1.333 anclada a la derecha
  n=$(magick "$BATS_TEST_TMPDIR/w.png" -crop 600x120+4380+1290 +repage -fx 'r>0.8&&g<0.35?1:0' -format '%[fx:mean*1000]' info:)
  [ "${n%.*}" -gt 20 ]
}

@test "sin --size lee la resolución de xrandr o falla con mensaje claro" {
  run env PATH="$BATS_TEST_TMPDIR/nope:/usr/bin" "$WP" --out "$BATS_TEST_TMPDIR/w.png"
  [ "$status" -eq 0 ] || [[ "$output" == *"xrandr"* ]]
}
