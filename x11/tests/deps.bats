#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

@test "--check con PATH vacío sale 1 y lista eww entre los faltantes" {
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  run env PATH="$BATS_TEST_TMPDIR/empty" /bin/bash "$ROOT/x11/install.sh" --check
  [ "$status" -eq 1 ]
  [[ "$output" == *"eww"* ]]
  [[ "$output" == *"ghostty"* ]]
}

@test "--check con todo disponible (stubs) sale 0" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  for c in xdotool eww picom ghostty dunst rofi feh magick jq xscreensaver xsecurelock xss-lock tte i3 xrandr curl python3; do
    printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/bin/$c"; chmod +x "$BATS_TEST_TMPDIR/bin/$c"
  done
  run env PATH="$BATS_TEST_TMPDIR/bin" /bin/bash "$ROOT/x11/install.sh" --check
  [ "$status" -eq 0 ]
}
