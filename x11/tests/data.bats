#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
BIN="$ROOT/x11/bin"

setup() {
  T="$BATS_TEST_TMPDIR"
  export ARASAKA_PROC="$T/proc" ARASAKA_SYS="$T/sys" ARASAKA_STATE="$T/state" ARASAKA_PS="$T/ps"
  mkdir -p "$ARASAKA_PROC" "$ARASAKA_STATE" "$ARASAKA_SYS/class/hwmon/hwmon0" "$ARASAKA_PS"
  # muestra previa de /proc/stat y actual: cpu total 8% ocupado, cpu0 20%, cpu1 0%
  printf 'cpu  100 0 100 800 0 0 0 0 0 0\ncpu0 50 0 50 400 0 0 0 0 0 0\ncpu1 50 0 50 400 0 0 0 0 0 0\n' > "$ARASAKA_STATE/stat.prev"
  printf 'cpu  104 0 104 892 0 0 0 0 0 0\ncpu0 55 0 55 440 0 0 0 0 0 0\ncpu1 50 0 50 400 0 0 0 0 0 0\n' > "$ARASAKA_PROC/stat"
  printf 'MemTotal: 16000000 kB\nMemFree: 1000000 kB\nMemAvailable: 9280000 kB\nSwapTotal: 8000000 kB\nSwapFree: 7600000 kB\n' > "$ARASAKA_PROC/meminfo"
  printf 'processor : 0\nmodel name : Intel(R) Core(TM) i7-8700 CPU @ 3.20GHz\ncpu MHz : 600.123\n\nprocessor : 1\nmodel name : Intel(R) Core(TM) i7-8700 CPU @ 3.20GHz\ncpu MHz : 600.000\n' > "$ARASAKA_PROC/cpuinfo"
  echo '0.72 0.50 0.40 1/200 999' > "$ARASAKA_PROC/loadavg"
  echo coretemp > "$ARASAKA_SYS/class/hwmon/hwmon0/name"
  echo 29000 > "$ARASAKA_SYS/class/hwmon/hwmon0/temp1_input"
  mkdir -p "$T/stub"
  printf '#!/bin/sh\necho "NVIDIA GeForce GTX 1080, 5"\n' > "$T/stub/nvidia-smi"; chmod +x "$T/stub/nvidia-smi"
  export ARASAKA_NVSMI="$T/stub/nvidia-smi"
}

@test "stats: memoria usada 42% de 16 GB" {
  run "$BIN/arasaka-stats"; [ "$status" -eq 0 ]
  echo "$output" | jq -e '.mem.pct==42 and .mem.total_kib==16000000 and .mem.used_kib==6720000'
}

@test "stats: swap 5%" {
  echo "$(bash -c "$BIN/arasaka-stats")" | jq -e '.swap.pct==5 and .swap.used_kib==400000'
}

@test "stats: cpu 8% y por núcleo [20,0] a partir de dos muestras de /proc/stat" {
  run "$BIN/arasaka-stats"
  echo "$output" | jq -e '.cpu==8 and .cores==[20,0]'
}

@test "stats: threads, modelo, MHz, carga y temperatura" {
  run "$BIN/arasaka-stats"
  echo "$output" | jq -e '.threads==2 and .cpu_model=="Intel(R) Core(TM) i7-8700 CPU @ 3.20GHz" and .cpu_mhz==600 and .load==0.72 and .cpu_temp==29'
}

@test "stats: historial de 40 valores con el último = cpu actual" {
  run "$BIN/arasaka-stats"
  echo "$output" | jq -e '(.history|length)==40 and .history[39]==8'
}

@test "stats: gpu presente" {
  run "$BIN/arasaka-stats"
  echo "$output" | jq -e '.gpu.name=="NVIDIA GeForce GTX 1080" and .gpu.pct==5'
}

@test "stats: sin nvidia-smi gpu.pct es null y termina rápido" {
  export ARASAKA_NVSMI="$BATS_TEST_TMPDIR/no-existe"
  start=$SECONDS
  run "$BIN/arasaka-stats"
  [ "$status" -eq 0 ]
  [ $((SECONDS - start)) -lt 2 ]
  echo "$output" | jq -e '.gpu.pct==null'
}

@test "stats: nvidia-smi colgado no bloquea (timeout)" {
  printf '#!/bin/sh\nsleep 30\n' > "$BATS_TEST_TMPDIR/stub/nvidia-smi"
  start=$SECONDS
  run "$BIN/arasaka-stats"
  [ $((SECONDS - start)) -lt 4 ]
  echo "$output" | jq -e '.gpu.pct==null'
}

@test "battery: sin BAT* devuelve present=false state=ac" {
  run "$BIN/arasaka-battery"; [ "$status" -eq 0 ]
  echo "$output" | jq -e '.present==false and .state=="ac"'
}

@test "battery: BAT0 al 47% descargando con tiempo restante y consumo" {
  d="$ARASAKA_PS/BAT0"; mkdir -p "$d"
  echo Battery > "$d/type"; echo 47 > "$d/capacity"; echo Discharging > "$d/status"
  echo 20000000 > "$d/energy_now"; echo 8200000 > "$d/power_now"; echo 114 > "$d/cycle_count"
  run "$BIN/arasaka-battery"
  echo "$output" | jq -e '.present==true and .pct==47 and .state=="discharging" and .watts==8.2 and .cycles==114 and .remaining=="2h 26m"'
}

@test "battery: enchufado aunque la batería diga Not charging o se descargue" {
  mkdir -p "$ARASAKA_PS/BAT0" "$ARASAKA_PS/AC"
  echo 80 > "$ARASAKA_PS/BAT0/capacity"; echo Mains > "$ARASAKA_PS/AC/type"; echo 1 > "$ARASAKA_PS/AC/online"
  for s in "Not charging" Discharging; do
    echo "$s" > "$ARASAKA_PS/BAT0/status"
    "$BIN/arasaka-battery" | jq -e '.plugged==true'
  done
}

@test "battery: cargador desconectado es plugged=false" {
  mkdir -p "$ARASAKA_PS/BAT0" "$ARASAKA_PS/AC"
  echo 80 > "$ARASAKA_PS/BAT0/capacity"; echo Discharging > "$ARASAKA_PS/BAT0/status"
  echo Mains > "$ARASAKA_PS/AC/type"; echo 0 > "$ARASAKA_PS/AC/online"
  "$BIN/arasaka-battery" | jq -e '.plugged==false'
}

@test "battery: sin cargador visible se deduce del estado; sin batería es plugged=true" {
  "$BIN/arasaka-battery" | jq -e '.present==false and .plugged==true'
  mkdir -p "$ARASAKA_PS/BAT0"; echo 80 > "$ARASAKA_PS/BAT0/capacity"; echo Discharging > "$ARASAKA_PS/BAT0/status"
  "$BIN/arasaka-battery" | jq -e '.plugged==false'
}

@test "power get: mapea power-saver -> saver" {
  printf '#!/bin/sh\n[ "$1" = get ] && echo power-saver\n' > "$BATS_TEST_TMPDIR/stub/ppctl"; chmod +x "$BATS_TEST_TMPDIR/stub/ppctl"
  ARASAKA_PPCTL="$BATS_TEST_TMPDIR/stub/ppctl" run "$BIN/arasaka-power" get
  [ "$output" = saver ]
}

@test "power get: sin powerprofilesctl imprime unavailable y exit 0" {
  ARASAKA_PPCTL="$BATS_TEST_TMPDIR/no-existe" run "$BIN/arasaka-power" get
  [ "$status" -eq 0 ]; [ "$output" = unavailable ]
}

@test "power set: saver llama a 'set power-saver'" {
  printf '#!/bin/sh\necho "$@" > "%s/args"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/stub/ppctl"; chmod +x "$BATS_TEST_TMPDIR/stub/ppctl"
  ARASAKA_PPCTL="$BATS_TEST_TMPDIR/stub/ppctl" run "$BIN/arasaka-power" set saver
  [ "$(cat "$BATS_TEST_TMPDIR/args")" = "set power-saver" ]
}

@test "power set: perfil inválido falla con exit 2" {
  ARASAKA_PPCTL=true run "$BIN/arasaka-power" set turbo
  [ "$status" -eq 2 ]
}
