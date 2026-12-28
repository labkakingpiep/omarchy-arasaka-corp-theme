#!/usr/bin/env bats
# arasaka-monitor con un xrandr simulado: lee la muestra $T/xrandr.txt y anota los comandos en $T/cmds
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
BIN="$ROOT/x11/bin"

setup() {
  T="$BATS_TEST_TMPDIR"; mkdir -p "$T/ps" "$T/stub" "$T/run"; : > "$T/cmds"
  cat > "$T/stub/xrandr" <<EOS
#!/bin/bash
[ "\$1" = --verbose ] && exec cat "$T/xrandr.txt"
echo "\$*" >> "$T/cmds"
EOS
  # sin i3, avisos ni refresco real durante los tests
  for c in i3-msg notify-send rofi; do printf '#!/bin/bash\nexit 1\n' > "$T/stub/$c"; done
  chmod +x "$T/stub/"*
  export PATH="$T/stub:$PATH" ARASAKA_XRANDR="$T/stub/xrandr" ARASAKA_MONITOR_CONF="$T/monitores.json" \
         ARASAKA_PS="$T/ps" XDG_RUNTIME_DIR="$T/run"
  mkdir -p "$T/base/bin"; cp "$BIN/arasaka-monitor" "$T/base/bin/"
  printf '#!/bin/bash\nexit 0\n' > "$T/base/bin/arasaka-monitor-hotplug"; chmod +x "$T/base/bin/arasaka-monitor-hotplug"
  MON="$T/base/bin/arasaka-monitor"
}
portatil() { mkdir -p "$T/ps/BAT0"; }

# salida <nombre> <mm> <geometría|-> ; modo <res> <id> <hz> [marcas]
salida() { local g=""; [ "$3" = - ] || g=" $3"; echo "$1 connected$g (0x1) normal (normal left inverted) $2"; }
modo() { echo "  $1 ($2) 100.000MHz +HSync -VSync $4"; echo "        h: width  100 start 1 end 2 total 3 skew    0 clock 137.28KHz"; echo "        v: height 100 start 1 end 2 total 3           clock $3Hz"; }

# ultrawide que declara 1x1 mm y prefiere 3840x1080 (caso real)
uw() { salida "$1" "1mm x 1mm" "$2"; modo 3840x1080 0x10 120.00 "+preferred"; modo 5120x1440 0x11 119.98 "$3"; modo 5120x1440 0x12 60.00 "$4"; }
fhd() { salida "$1" "530mm x 300mm" "$2"; modo 1920x1080 0x20 60.00 "$3 +preferred"; modo 1920x1080 0x21 144.00 "$4"; }

@test "monitor: reconoce el ultrawide por su modo 5120x1440 aunque declare 1x1 mm" {
  uw DP-2 5120x1440+0+0 "*current" > "$T/xrandr.txt"
  run "$MON" restaurar --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--output DP-2 --mode 5120x1440"* ]]
}

@test "monitor: aplicar una distribución no baja la frecuencia que ya está en uso" {
  uw DP-2 5120x1440+0+0 "*current" > "$T/xrandr.txt"
  run "$MON" restaurar --dry-run
  [[ "$output" == *"--mode 5120x1440 --rate 119.98"* ]]
}

@test "monitor: recuerda la frecuencia y la usa cuando el monitor estaba apagado" {
  uw DP-2 5120x1440+0+0 "*current" > "$T/xrandr.txt"
  "$MON" externo --si
  uw DP-2 - > "$T/xrandr.txt"
  run "$MON" restaurar --dry-run
  [[ "$output" == *"--mode 5120x1440 --rate 119.98"* ]]
}

@test "monitor: una frecuencia recordada que ya no existe no se pide" {
  uw DP-2 5120x1440+0+0 "*current" > "$T/xrandr.txt"
  "$MON" externo --si
  { salida DP-2 "1mm x 1mm" -; modo 5120x1440 0x12 60.00; } > "$T/xrandr.txt"
  run "$MON" restaurar --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--mode 5120x1440"* ]]
  [[ "$output" != *"--rate"* ]]
}

@test "monitor: un monitor normal conserva también su frecuencia" {
  fhd DP-2 1920x1080+0+0 "" "*current" > "$T/xrandr.txt"
  run "$MON" restaurar --dry-run
  [[ "$output" == *"--mode 1920x1080 --rate 144.00"* ]]
}

@test "monitor: DP-4 es un externo cualquiera en un equipo sin batería" {
  fhd DP-4 1920x1080+0+0 "*current" > "$T/xrandr.txt"
  run "$MON" laptop --dry-run
  [ "$status" -ne 0 ]
  [[ "$output" == *"integrada"* ]]
}

@test "monitor: DP-4 es la pantalla integrada en un portátil sin salidas eDP" {
  portatil; fhd DP-4 1920x1080+0+0 "*current" > "$T/xrandr.txt"
  run "$MON" laptop --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--output DP-4"* ]]
}

@test "monitor: con laptop y externo, 'externo' apaga la integrada" {
  { salida eDP-1 "340mm x 190mm" 1920x1080+0+0; modo 1920x1080 0x30 60.00 "*current +preferred"; fhd HDMI-1 -; } > "$T/xrandr.txt"
  run "$MON" externo --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--output HDMI-1"*"--primary"*"--output eDP-1 --off"* ]]
}

@test "monitor: por defecto un externo normal se extiende a la derecha de la integrada" {
  { salida eDP-1 "340mm x 190mm" 1920x1080+0+0; modo 1920x1080 0x30 60.00 "*current +preferred"; fhd HDMI-1 -; } > "$T/xrandr.txt"
  run "$MON" restaurar --dry-run
  [[ "$output" == *"--output eDP-1"*"--primary --output HDMI-1"*"--right-of eDP-1"* ]]
}

@test "monitor: olvidar borra la distribución recordada" {
  uw DP-2 5120x1440+0+0 "*current" > "$T/xrandr.txt"
  "$MON" externo --si
  run "$MON" olvidar; [ "$output" = "Olvidado." ]
  run "$MON" olvidar; [ "$output" = "No había nada recordado." ]
}

@test "monitor-hotplug: sin i3 ni DISPLAY sale sin tocar nada" {
  printf '#!/bin/bash\nexit 1\n' > "$T/stub/pgrep"; chmod +x "$T/stub/pgrep"
  run env -u DISPLAY ARASAKA_HOME="$T/base" "$BIN/arasaka-monitor-hotplug"
  [ "$status" -eq 0 ]; [ ! -s "$T/cmds" ]
}
