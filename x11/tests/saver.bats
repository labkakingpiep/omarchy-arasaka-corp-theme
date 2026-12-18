#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

@test "install copia el logo screensaver.txt del repo (no el de ~/.config/i3)" {
  cmp "$ROOT/screensaver/screensaver.txt" "$D/screensaver.txt"
}

@test "arasaka-saver: usa screensaver.txt de la sesión, tte con efecto aleatorio, sin rutas del i3 personal" {
  s="$D/bin/arasaka-saver"
  bash -n "$s"
  grep -q 'screensaver.txt' "$s"
  grep -q -- '--random-effect' "$s"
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
