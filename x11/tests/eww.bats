#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

@test "eww.yuck define las tres ventanas de carta a 400px de ancho" {
  for w in card-sys card-bat card-pwr; do
    grep -q "(defwindow $w " "$ROOT/x11/eww/eww.yuck"
  done
  [ "$(grep -c 'width "400px"' "$ROOT/x11/eww/eww.yuck")" -ge 3 ]
}

@test "install despliega eww y los assets HUD (incluida la esquina BR rotada)" {
  "$ROOT/x11/install.sh" --dest "$BATS_TEST_TMPDIR/d" >/dev/null
  for f in eww.yuck eww.scss assets/hud-corner.svg assets/hud-corner-br.svg assets/hud-divider.svg assets/arasaka-crest.svg; do
    [ -f "$BATS_TEST_TMPDIR/d/eww/$f" ]
  done
  grep -q 'rotate(180' "$BATS_TEST_TMPDIR/d/eww/assets/hud-corner-br.svg"
}

@test "la paleta del scss coincide con colors.toml" {
  for c in 14101F 331319 5A1A22 B81D24 FB3048 5DF4FE D85C60 FCFCFC A1A9B1; do
    grep -qi "#$c" "$ROOT/x11/eww/eww.scss"
  done
}

@test "las cartas no las gestiona i3 (wm-ignore) para quedar detrás de las ventanas" {
  [ "$(grep -c ':wm-ignore true' "$ROOT/x11/eww/eww.yuck")" -ge 3 ]
}

@test "autostart baja las cartas al fondo tras abrirlas (arasaka-lower)" {
  grep -q 'arasaka-lower' "$ROOT/x11/bin/arasaka-autostart"
}

@test "la barra sí es dock gestionado (sin wm-ignore)" {
  ! sed -n '/(defwindow bar /,/(bar))/p' "$ROOT/x11/eww/eww.yuck" | grep -q 'wm-ignore'
}

@test "arasaka-lower sin servidor X alcanzable falla con mensaje claro (no se cuelga)" {
  run env DISPLAY=:99 timeout 5 "$ROOT/x11/bin/arasaka-lower" 123
  [ "$status" -eq 1 ]
  [[ "$output" == *"no puedo abrir"* ]]
}

@test "arasaka-lower sin argumentos sale 0 sin tocar X" {
  run env DISPLAY=:99 "$ROOT/x11/bin/arasaka-lower"
  [ "$status" -eq 0 ]
}
