#!/usr/bin/env bats
# x11/sistema: login de GDM y tapa del portátil. Nada de esto toca el sistema: todo va simulado.
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
SIS="$ROOT/x11/sistema"

setup() { T="$BATS_TEST_TMPDIR"; mkdir -p "$T/stub" "$T/drm"; }
stub() { printf '#!/bin/bash\n%s\n' "$2" > "$T/stub/$1"; chmod +x "$T/stub/$1"; }
conector() { mkdir -p "$T/drm/card0-$1"; echo "$2" > "$T/drm/card0-$1/status"; }

tapa() { # arranca el servicio simulado 1 s y dice si pidió el bloqueo de la tapa
  stub pgrep 'exit 1'; stub systemd-inhibit 'echo si >> "'"$T"'/inh"; exec cat'
  PATH="$T/stub:$PATH" ARASAKA_DRM="$T/drm" timeout 1 "$SIS/arasaka-tapa-login" || true
  [ -s "$T/inh" ]
}

@test "tapa-login: con un externo conectado impide suspender" { conector eDP-1 connected; conector DP-1 connected; tapa; }
@test "tapa-login: solo con la pantalla integrada no lo impide" { conector eDP-1 connected; conector DP-1 disconnected; ! tapa; }

@test "tapa-login: cuando la sesión toma el relevo revisa cada más tiempo" {
  stub pgrep 'exit 0'; stub sleep 'echo "$1" >> "'"$T"'/s"; /bin/sleep 0.02'; stub systemd-inhibit 'exec cat'; conector DP-1 connected
  PATH="$T/stub:$PATH" ARASAKA_DRM="$T/drm" timeout 2 "$SIS/arasaka-tapa-login" || true
  [ "$(head -1 "$T/s")" = 1 ]; [ "$(sort -n "$T/s" | tail -1)" -ge 5 ]
}

login() { # login <salida de xrandr>: ejecuta una vuelta con esa salida
  printf '%s\n' "$1" > "$T/x"
  stub xrandr 'if [ "$1" = --current ]; then [ -e "'"$T"'/fin" ] && exit 1; cat "'"$T"'/x"; else echo "$*" >> "'"$T"'/c"; fi'
  stub sleep ': > "'"$T"'/fin"'
  PATH="$T/stub:$PATH" timeout 5 "$SIS/arasaka-login-pantalla"
}

@test "login: el ultrawide pasa a 5120x1440 y la integrada queda a su derecha (DP-4 o eDP)" {
  for i in DP-4 eDP-1; do
    rm -f "$T/fin" "$T/c"
    login "$i connected primary 1920x1080+0+0 (normal) 340mm x 190mm
DP-1.1 connected 2560x1440+1920+0 (normal) 1190mm x 340mm"
    grep -q -- "--output DP-1.1 --mode 5120x1440_60 --pos 0x0 --primary --output $i --pos 5120x0" "$T/c"
  done
}

@test "login: si el ultrawide es DP-4 no se le dan dos posiciones" {
  login "DP-4 connected 2560x1440+0+0 (normal) 1190mm x 340mm"
  [ "$(grep -c 'pos 5120x0' "$T/c")" -eq 0 ]; grep -q -- '--output DP-4 --mode 5120x1440_60' "$T/c"
}

@test "instalar.sh: sin root no hace nada" {
  [ "$(id -u)" -ne 0 ] || skip "se ejecuta como root"
  run bash "$SIS/instalar.sh"; [ "$status" -eq 1 ]; [[ "$output" == *"sudo"* ]]
}
