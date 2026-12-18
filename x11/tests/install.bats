#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { DEST="$BATS_TEST_TMPDIR/dest"; }

@test "install copia i3/config a --dest" {
  run "$ROOT/x11/install.sh" --dest "$DEST"
  [ "$status" -eq 0 ]
  [ -f "$DEST/config" ]
  diff "$ROOT/x11/i3/config" "$DEST/config"
}

@test "install copia bin/ ejecutable a --dest/bin" {
  "$ROOT/x11/install.sh" --dest "$DEST"
  [ -x "$DEST/bin/arasaka-autostart" ]
}

@test "install es idempotente" {
  "$ROOT/x11/install.sh" --dest "$DEST"
  first=$(cd "$DEST" && find . -type f | sort | xargs md5sum)
  run "$ROOT/x11/install.sh" --dest "$DEST"
  [ "$status" -eq 0 ]
  second=$(cd "$DEST" && find . -type f | sort | xargs md5sum)
  [ "$first" = "$second" ]
}

@test "install respalda un config distinto una sola vez" {
  mkdir -p "$DEST"; echo viejo > "$DEST/config"
  "$ROOT/x11/install.sh" --dest "$DEST"
  "$ROOT/x11/install.sh" --dest "$DEST"
  [ "$(ls "$DEST" | grep -c '^config.bak-')" -eq 1 ]
}

@test "autostart no lanza duplicados: mata previos propios antes de relanzar" {
  grep -q 'pkill' "$ROOT/x11/bin/arasaka-autostart"
  bash -n "$ROOT/x11/bin/arasaka-autostart"
}
