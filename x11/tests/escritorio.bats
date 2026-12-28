#!/usr/bin/env bats
# red, márgenes, Alt+Tab, eww y vigilante de tarjetas, con programas simulados en el PATH
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
BIN="$ROOT/x11/bin"

setup() { T="$BATS_TEST_TMPDIR"; mkdir -p "$T/stub" "$T/run"; export PATH="$T/stub:$PATH" XDG_RUNTIME_DIR="$T/run"; }
stub() { printf '#!/bin/bash\n%s\n' "$2" > "$T/stub/$1"; chmod +x "$T/stub/$1"; }

# ---------- arasaka-net ----------
net() { stub nmcli "printf '$1'"; stub curl "printf $2"; run "$BIN/arasaka-net"; }

@test "net: loopback conectado no tapa el wifi" { net 'wifi:connected\nloopback:connected\n' 204; [ "$output" = "󰖩" ]; }
@test "net: con cable y wifi gana el cable" { net 'wifi:connected\nethernet:connected\n' 204; [ "$output" = "󰈀" ]; }
@test "net: solo loopback es sin red" { net 'loopback:connected\nwifi:disconnected\n' 204; [ "$output" = "󰖪" ]; }
@test "net: red sin internet agrega !" { net 'wifi:connected\n' 000; [ "$output" = "󰖩!" ]; }
@test "net: un portal cautivo (200) también agrega !" { net 'ethernet:connected\n' 200; [ "$output" = "󰈀!" ]; }

# ---------- toggle-gaps ----------
gaps() { # gaps <margen actual>
  stub i3-msg 'case "$*" in
    "-t get_workspaces") echo "[{\"name\":\"9\",\"focused\":false,\"output\":\"A\"},{\"name\":\"a \\\"b\",\"focused\":true,\"output\":\"B\"}]" ;;
    "-t get_outputs") echo "[{\"name\":\"A\",\"rect\":{\"width\":5120}},{\"name\":\"B\",\"rect\":{\"width\":1920}}]" ;;
    "-t get_tree") echo "{\"type\":\"root\",\"nodes\":[{\"type\":\"workspace\",\"name\":\"a \\\"b\",\"gaps\":{\"left\":'"$1"'}}]}" ;;
    *) echo "$*" >> "'"$T"'/i3" ;; esac'
}

@test "toggle-gaps: 20 % del ancho del monitor enfocado, no del primero" {
  gaps 0; run "$BIN/toggle-gaps"; [ "$status" -eq 0 ]
  [ "$(cat "$T/i3")" = "gaps left current set 384, gaps right current set 384" ]
}
@test "toggle-gaps: con márgenes puestos los quita" {
  gaps 384; "$BIN/toggle-gaps"
  [ "$(cat "$T/i3")" = "gaps left current set 0, gaps right current set 0" ]
}
@test "toggle-gaps: acepta otra fracción y no necesita bc" {
  gaps 0; stub bc 'exit 1'; "$BIN/toggle-gaps" 0.08
  [ "$(cat "$T/i3")" = "gaps left current set 153, gaps right current set 153" ]
}

# ---------- ciclar-ventanas ----------
@test "Alt+Tab omite el scratchpad" {
  stub i3-msg 'case "$*" in
    "-t get_tree") echo "{\"id\":1,\"type\":\"root\",\"nodes\":[
      {\"id\":2,\"type\":\"output\",\"name\":\"__i3\",\"nodes\":[{\"id\":10,\"type\":\"con\",\"window\":5,\"focused\":false,\"fullscreen_mode\":0,\"marks\":[],\"nodes\":[],\"floating_nodes\":[]}],\"floating_nodes\":[]},
      {\"id\":11,\"type\":\"con\",\"window\":6,\"focused\":true,\"fullscreen_mode\":0,\"marks\":[],\"nodes\":[],\"floating_nodes\":[]},
      {\"id\":12,\"type\":\"con\",\"window\":7,\"focused\":false,\"fullscreen_mode\":0,\"marks\":[],\"nodes\":[],\"floating_nodes\":[]}],\"floating_nodes\":[]}" | tr -d "\n" ;;
    *) echo "$*" >> "'"$T"'/i3" ;; esac'
  "$BIN/ciclar-ventanas"; [ "$(tail -1 "$T/i3")" = "[con_id=12] focus" ]
  sed -i 's/window\\":6,\\"focused\\":true/window\\":6,\\"focused\\":false/; s/window\\":7,\\"focused\\":false/window\\":7,\\"focused\\":true/' "$T/stub/i3-msg"
  "$BIN/ciclar-ventanas"; [ "$(tail -1 "$T/i3")" = "[con_id=11] focus" ]
}

# ---------- eww ----------
@test "eww: dos arranques a la vez no se pisan (antes quedaban dos barras)" {
  stub pkill 'exit 0'; stub pgrep 'exit 1'; stub sleep 'exit 0'; stub xdotool 'exit 0'
  stub eww 'case "$*" in *open-many*) echo abre >> "'"$T"'/eww"; /bin/sleep 0.4; echo listo >> "'"$T"'/eww" ;; esac'
  mkdir -p "$T/base/bin"
  ARASAKA_HOME="$T/base" "$BIN/arasaka-eww" & a=$!
  ARASAKA_HOME="$T/base" "$BIN/arasaka-eww" & b=$!
  wait "$a" "$b"
  [ "$(tr '\n' ' ' < "$T/eww")" = "abre listo abre listo " ]
}
@test "eww: autostart y el cambio de monitor usan el mismo arranque" {
  for s in arasaka-autostart arasaka-monitor-hotplug; do
    grep -q 'bin/arasaka-eww"' "$BIN/$s"; ! grep -q 'open-many' "$BIN/$s"
  done
}
@test "eww: si no hay monitor primario las ventanas usan el primero" {
  [ "$(grep -c "^(defwindow .*:monitor '\[\"<primary>\", 0\]'" "$ROOT/x11/eww/eww.yuck")" -eq 3 ]
}

# ---------- vigilante de tarjetas ----------
@test "cartas-fondo: sin servidor X falla con mensaje claro (no se cuelga)" {
  run env DISPLAY=:99 timeout 5 "$BIN/arasaka-cartas-fondo"
  [ "$status" -eq 1 ]; [[ "$output" == *"no puedo abrir"* ]]
}
@test "cartas-fondo: con otro ya en marcha sale con 0" {
  run env DISPLAY=:99 flock "$T/run/arasaka-cartas-fondo:99.lock" timeout 5 "$BIN/arasaka-cartas-fondo"
  [ "$status" -eq 0 ]
}
@test "cartas-fondo: viene en la instalación y lo lanza el autostart" {
  ARASAKA_LOCK_SIZE=640x180 "$ROOT/x11/install.sh" --dest "$T/d" >/dev/null
  [ -x "$T/d/bin/arasaka-cartas-fondo" ]
  grep -q 'arasaka-cartas-fondo' "$T/d/bin/arasaka-autostart"
}

# ---------- arasaka-xss-lock ----------
@test "xss-lock: se relanza si se cae" {
  stub sleep 'exit 0'; stub logger 'exit 0'
  stub xset '[ "$(wc -l < "'"$T"'/n" 2>/dev/null || echo 0)" -lt 3 ]'
  stub xss-lock 'echo x >> "'"$T"'/n"; exit 134'
  run timeout 10 "$BIN/arasaka-xss-lock"
  [ "$status" -eq 0 ]; [ "$(wc -l < "$T/n")" -eq 3 ]
}
@test "xss-lock: si no está instalado falla con mensaje en vez de girar sin fin" {
  mkdir -p "$T/min"; for c in bash dirname readlink flock; do ln -s "$(command -v $c)" "$T/min/$c"; done
  for c in xset sleep logger; do printf '#!/bin/bash\nexit 0\n' > "$T/min/$c"; chmod +x "$T/min/$c"; done
  run env PATH="$T/min" /usr/bin/timeout 3 "$BIN/arasaka-xss-lock"
  [ "$status" -eq 1 ]; [[ "$output" == *"xss-lock"* ]]
}
@test "xss-lock: al terminarlo termina también su hijo" {
  stub xset 'exit 0'; stub logger 'exit 0'; stub xss-lock 'echo $$ > "'"$T"'/pid"; exec /bin/sleep 60'
  "$BIN/arasaka-xss-lock" & p=$!
  for _ in $(seq 40); do [ -s "$T/pid" ] && break; sleep 0.1; done
  kill "$p"; wait "$p" || true
  ! kill -0 "$(cat "$T/pid")" 2>/dev/null
}
