#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { export ARASAKA_LOCK_SIZE=640x180; D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

@test "rofi: el tema instalado es válido (rofi lo parsea)" {
  [ -f "$D/rofi/arasaka.rasi" ]
  run rofi -no-config -theme "$D/rofi/arasaka.rasi" -dump-theme
  [ "$status" -eq 0 ]
}

@test "rofi: paleta del repo y sin bordes redondeados" {
  for c in 14101F 210E15 5A1A22 D85C60 FCFCFC FB3048 B81D24; do grep -qi "#$c" "$D/rofi/arasaka.rasi"; done
  grep -q 'border-radius: 0' "$D/rofi/arasaka.rasi"
}

@test "i3: Super+d lanza rofi con el tema aislado de la sesión" {
  grep -q '\$mod+d exec .*rofi .*-theme \$HOME/.config/i3-arasaka/rofi/arasaka.rasi' "$ROOT/x11/i3/config"
}

@test "dunst: dunstrc con paleta del repo, sin esquinas redondeadas" {
  [ -f "$D/dunst/dunstrc" ]
  for c in 14101F FB3048 FCFCFC B81D24 5A1A22; do grep -qi "#$c" "$D/dunst/dunstrc"; done
  grep -q '^\s*corner_radius = 0' "$D/dunst/dunstrc"
}

@test "dunst: autostart lo lanza con -conf explícito (sin duplicar)" {
  grep -q 'dunst -conf' "$ROOT/x11/bin/arasaka-autostart"
  grep -q 'relaunch "dunst -conf' "$ROOT/x11/bin/arasaka-autostart"
}
