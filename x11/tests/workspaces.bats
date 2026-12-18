#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
WS="$ROOT/x11/bin/arasaka-workspaces"

setup() {
  mkdir -p "$BATS_TEST_TMPDIR/stub"
  cat > "$BATS_TEST_TMPDIR/stub/i3-msg" <<'S'
#!/bin/sh
[ "$1" = "-t" ] && [ "$2" = "get_workspaces" ] && cat <<'J'
[{"num":1,"name":"1","visible":true,"focused":true,"urgent":false,"output":"DP-2"},
 {"num":3,"name":"3","visible":false,"focused":false,"urgent":true,"output":"DP-2"}]
J
S
  chmod +x "$BATS_TEST_TMPDIR/stub/i3-msg"
  export PATH="$BATS_TEST_TMPDIR/stub:$PATH"
}

@test "--once emite los workspaces existentes con focused/urgent/visible" {
  run "$WS" --once
  [ "$status" -eq 0 ]
  echo "$output" | jq -e 'length==2 and .[0].focused==true and .[0].num==1 and .[1].urgent==true and .[1].num==3'
}

@test "--once emite una sola línea (JSON compacto)" {
  run "$WS" --once
  [ "$(echo "$output" | wc -l)" -eq 1 ]
  echo "$output" | jq -e "type==\"array\"" >/dev/null
}

@test "si i3-msg falla emite [] y no rompe" {
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/stub/i3-msg"
  run "$WS" --once
  [ "$status" -eq 0 ]; [ "$output" = "[]" ]
}
