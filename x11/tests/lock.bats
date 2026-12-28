#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { export ARASAKA_LOCK_SIZE=640x180; D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

# valor 0-255 de un canal en un píxel: px <png> <x> <y> <r|g|b>
px() { magick "$1" -format "%[fx:int(255*p{$2,$3}.$4)]" info:; }

# ---------- arasaka-lock-bg ----------

@test "bg: genera PNG del tamaño pedido" {
  run "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$status" -eq 0 ]
  [ "$(identify -format %wx%h "$BATS_TEST_TMPDIR/bg.png")" = "1280x360" ]
}

@test "bg: barra roja a la izquierda" {
  "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$(px "$BATS_TEST_TMPDIR/bg.png" 6 180 r)" -gt 200 ]
  [ "$(px "$BATS_TEST_TMPDIR/bg.png" 6 180 g)" -lt 80 ]
}

@test "bg: el centro queda negro para el diálogo" {
  "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  for c in r g b; do [ "$(px "$BATS_TEST_TMPDIR/bg.png" 640 180 $c)" -eq 0 ]; done
}

@test "bg: hay texto claro a la izquierda del centro" {
  "$D/bin/arasaka-lock-bg" --size 1280x360 --out "$BATS_TEST_TMPDIR/bg.png"
  m=$(magick "$BATS_TEST_TMPDIR/bg.png" -crop 320x360+256+0 +repage -fx 'min(r,min(g,b))' -format "%[fx:int(255*maxima)]" info:)
  [ "$m" -gt 200 ]
}

@test "bg: en pantallas angostas el nombre no se monta sobre la barra roja" {
  for z in 1366x768 1500x800 1920x1080; do
    "$D/bin/arasaka-lock-bg" --size $z --out "$BATS_TEST_TMPDIR/bg.png"
    [ "$(magick "$BATS_TEST_TMPDIR/bg.png" -crop "16x${z#*x}+0+0" +repage -format %k info:)" -eq 1 ]
  done
}

@test "bg: usuario con % y @ no rompe" {
  run "$D/bin/arasaka-lock-bg" --size 800x300 --user 'a%b@c\d' --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$status" -eq 0 ]
  [ -s "$BATS_TEST_TMPDIR/bg.png" ]
}

@test "bg: sin --size y sin xrandr falla con mensaje" {
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  run env PATH="$BATS_TEST_TMPDIR/empty" "$D/bin/arasaka-lock-bg" --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$status" -eq 1 ]
  [[ "$output" == *"--size"* ]]
}

# ---------- arasaka-lock y arasaka-lock-saver ----------

# PATH mínimo (solo lo que usan los scripts) + los stubs que pida cada test; así no se cuelan los binarios reales
mkpath() { # mkpath <stub>...
  P="$BATS_TEST_TMPDIR/pbin"; mkdir -p "$P"
  for c in dirname readlink cat sleep env; do ln -sf "$(command -v $c)" "$P/$c"; done
  for s in "$@"; do
    printf '#!/bin/bash\n{ echo "ARGS:$*"; env; } > "%s/%s.out"\n' "$BATS_TEST_TMPDIR" "$s" > "$P/$s"; chmod +x "$P/$s"
  done
}

@test "lock: exporta fuente, colores y saver del tema" {
  mkpath xsecurelock
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  out="$BATS_TEST_TMPDIR/xsecurelock.out"
  grep -q '^XSECURELOCK_SAVER=.*/arasaka-lock-saver$' "$out"
  grep -q '^XSECURELOCK_AUTH_FOREGROUND_COLOR=#FB3048$' "$out"
  grep -q '^XSECURELOCK_AUTH_BACKGROUND_COLOR=black$' "$out"
  grep -q '^XSECURELOCK_AUTH_TIMEOUT=600$' "$out"
  grep -q '^XSECURELOCK_SHOW_DATETIME=0$' "$out"
  grep -q '^XSECURELOCK_SHOW_KEYBOARD_LAYOUT=0$' "$out"
  grep -q '^XSECURELOCK_BURNIN_MITIGATION=0$' "$out"
  grep -q '^XSECURELOCK_SHOW_USERNAME=0$' "$out"
  grep -q '^XSECURELOCK_SHOW_HOSTNAME=0$' "$out"
  grep -q '^XSECURELOCK_FONT=.*Mono' "$out"
}

@test "lock: xsecurelock reemplaza al script (si no, retrasa la suspensión) y no cambia los DPI" {
  mkpath xrandr xdpyinfo
  printf '#!/bin/bash\necho $$ > "%s/pid"\nexit 7\n' "$BATS_TEST_TMPDIR" > "$P/xsecurelock"; chmod +x "$P/xsecurelock"
  env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock" & p=$!
  r=0; wait "$p" || r=$?
  [ "$r" -eq 7 ]
  [ "$(cat "$BATS_TEST_TMPDIR/pid")" = "$p" ]
  [ ! -e "$BATS_TEST_TMPDIR/xrandr.out" ]
}

@test "lock: la fuente va en píxeles, para que no dependa de los DPI" {
  grep -q 'XSECURELOCK_FONT=.*:pixelsize=' "$D/bin/arasaka-lock"
  grep -q ':dpi=96' "$D/bin/arasaka-saver"
}

@test "bg: acepta modos de xrandr con sufijo (5120x1440_60)" {
  mkdir -p "$BATS_TEST_TMPDIR/s"; printf '#!/bin/bash\necho "   800x300_60  60.00*"\n' > "$BATS_TEST_TMPDIR/s/xrandr"; chmod +x "$BATS_TEST_TMPDIR/s/xrandr"
  PATH="$BATS_TEST_TMPDIR/s:$PATH" "$D/bin/arasaka-lock-bg" --out "$BATS_TEST_TMPDIR/bg.png"
  [ "$(identify -format %wx%h "$BATS_TEST_TMPDIR/bg.png")" = "800x300" ]
}

@test "lock: desactiva xscreensaver antes de bloquear (si no, retiene el teclado y el mouse)" {
  mkpath
  ORD="$BATS_TEST_TMPDIR/orden"; : > "$ORD"
  printf '#!/bin/bash\necho "xscreensaver-command $*" >> "%s"\n' "$ORD" > "$P/xscreensaver-command"
  printf '#!/bin/bash\necho xsecurelock >> "%s"\n' "$ORD" > "$P/xsecurelock"
  chmod +x "$P/xscreensaver-command" "$P/xsecurelock"
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  [ "$(tr '\n' '|' < "$ORD")" = "xscreensaver-command -deactivate|xsecurelock|" ]
}

@test "lock: sin xsecurelock usa i3lock" {
  mkpath i3lock
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  grep -q '^ARGS:.*-c' "$BATS_TEST_TMPDIR/i3lock.out"
}

@test "lock: sin xsecurelock ni i3lock sale con 1, nunca con 0" {
  mkpath
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 1 ]
  [[ "$output" == *"xsecurelock"* ]]
}

# saver simulado: la "animación" y el "login" son scripts que anotan su arranque en $M y duermen
saver_up() {
  M="$BATS_TEST_TMPDIR/m"; : > "$M"
  for n in anim login; do
    printf '#!/bin/bash\necho "%s $$ $XSCREENSAVER_WINDOW" >> "%s"\nexec sleep 300\n' "$n" "$M" > "$BATS_TEST_TMPDIR/$n"
    chmod +x "$BATS_TEST_TMPDIR/$n"
  done
  export ARASAKA_LOCK_PIDFILE="$BATS_TEST_TMPDIR/saver.pid" ARASAKA_LOCK_ANIM="$BATS_TEST_TMPDIR/anim" \
         ARASAKA_LOCK_LOGIN="$BATS_TEST_TMPDIR/login" ARASAKA_LOCK_RETURN_SECS="${RETSECS-1}"
  XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver" & SP=$!
}
waitfor() { for _ in $(seq 60); do grep -q "$1" "$M" && return 0; sleep 0.1; done; return 1; }
count() { grep -c "^$1 " "$M" || true; }
alive() { kill -0 "$(grep "^$1 " "$M" | tail -1 | cut -d' ' -f2)" 2>/dev/null; }
teardown() { [ -n "$SP" ] && kill "$SP" 2>/dev/null; wait 2>/dev/null; true; }

@test "saver: arranca la animación en la ventana de xsecurelock" {
  saver_up
  waitfor "^anim .* 0x123"
  [ "$(cat "$ARASAKA_LOCK_PIDFILE")" = "$SP" ]
}

@test "saver: USR1 detiene la animación y muestra el login" {
  saver_up; waitfor "^anim "
  kill -USR1 "$SP"; waitfor "^login .* 0x123"
  sleep 0.3; ! alive anim
}

@test "saver: USR2 vuelve a la animación y detiene el login" {
  saver_up; waitfor "^anim "
  kill -USR1 "$SP"; waitfor "^login "
  kill -USR2 "$SP"; for _ in $(seq 60); do [ "$(count anim)" -ge 2 ] && break; sleep 0.1; done
  [ "$(count anim)" -ge 2 ]; ! alive login
}

@test "saver: por defecto Escape (USR2) devuelve la animación sin esperar" {
  RETSECS= saver_up; waitfor "^anim "
  kill -USR1 "$SP"; waitfor "^login "
  kill -USR2 "$SP"; for _ in $(seq 8); do [ "$(count anim)" -ge 2 ] && break; sleep 0.1; done
  [ "$(count anim)" -ge 2 ]
}

@test "saver: USR2 y USR1 seguidos (reintento de contraseña) no relanzan la animación" {
  saver_up; waitfor "^anim "
  kill -USR1 "$SP"; waitfor "^login "
  kill -USR2 "$SP"; sleep 0.3; kill -USR1 "$SP"; sleep 2
  [ "$(count anim)" -eq 1 ]; alive login
}

@test "saver: al terminar mata a sus hijos y borra el pid" {
  saver_up; waitfor "^anim "
  kill -TERM "$SP"; wait "$SP" 2>/dev/null || true; sleep 0.3
  ! alive anim; [ ! -e "$ARASAKA_LOCK_PIDFILE" ]
}

@test "saver: sin PNG ni python3 el login se queda vivo en negro" {
  saver_up; unset ARASAKA_LOCK_LOGIN; kill "$SP"; wait "$SP" 2>/dev/null || true
  rm -f "$D/lock-bg.png"
  M="$BATS_TEST_TMPDIR/m"; : > "$M"
  ARASAKA_LOCK_PIDFILE="$BATS_TEST_TMPDIR/saver.pid" ARASAKA_LOCK_ANIM="$BATS_TEST_TMPDIR/anim" XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver" & SP=$!
  waitfor "^anim "; kill -USR1 "$SP"; sleep 0.8
  kill -0 "$SP"; ! alive anim
}

@test "saver: sin XSCREENSAVER_WINDOW falla con mensaje" {
  mkpath
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 1 ]
  [[ "$output" == *"xsecurelock"* ]]
}

# ---------- instalación, i3 y xscreensaver ----------

@test "install: genera lock-bg.png con el tamaño de ARASAKA_LOCK_SIZE" {
  [ "$(identify -format %wx%h "$D/lock-bg.png")" = "640x180" ]
}

@test "install: si el generador del fondo falla, instala igual y avisa" {
  run env ARASAKA_LOCK_SIZE=roto "$ROOT/x11/install.sh" --dest "$BATS_TEST_TMPDIR/d2"
  [ "$status" -eq 0 ]
  [[ "$output" == *"fondo del bloqueo"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/d2/lock-bg.png" ]
  [ -x "$BATS_TEST_TMPDIR/d2/bin/arasaka-lock" ]
}

@test "i3: xss-lock y los atajos de bloqueo usan arasaka-lock" {
  grep -q '^exec --no-startup-id .*/bin/arasaka-xss-lock$' "$D/config"
  grep -q 'xss-lock --transfer-sleep-lock -- .*/bin/arasaka-lock"' "$D/bin/arasaka-xss-lock"
  grep -q '^bindsym \$mod+Escape exec --no-startup-id .*/bin/arasaka-lock$' "$D/config"
  grep -q '^bindsym --release Ctrl+Mod1+l exec --no-startup-id .*/bin/arasaka-lock$' "$D/config"
  ! grep -v '^\s*#' "$D/config" | grep -q 'xscreensaver-command -lock'
}

@test "xscreensaver: su bloqueo propio está desactivado" {
  grep -q -E '^lock:[[:space:]]*False' "$D/xshome/.xscreensaver"
}

@test "deps: xsecurelock figura entre las dependencias" {
  grep -q 'REQUIRED=.*xsecurelock' "$ROOT/x11/install.sh"
}

@test "bg: la salida es determinista (sin fechas en el PNG)" {
  "$D/bin/arasaka-lock-bg" --size 400x200 --user x --out "$BATS_TEST_TMPDIR/a.png"
  sleep 1.1
  "$D/bin/arasaka-lock-bg" --size 400x200 --user x --out "$BATS_TEST_TMPDIR/b.png"
  cmp "$BATS_TEST_TMPDIR/a.png" "$BATS_TEST_TMPDIR/b.png"
}

# ---------- arasaka-idle-lock ----------

# ejecuta el vigilante con los eventos de stdin; el "bloqueador" es un stub que anota una línea por llamada
idle() { # idle <entrada-por-stdin>   (cuenta de llamadas en $CALLS)
  CALLS="$BATS_TEST_TMPDIR/calls"; : > "$CALLS"
  printf '#!/bin/bash\necho lock >> "%s"\n' "$CALLS" > "$BATS_TEST_TMPDIR/fakelock"; chmod +x "$BATS_TEST_TMPDIR/fakelock"
  eval "$1" | env ARASAKA_WATCH_STDIN=1 ARASAKA_IDLE_LOCK_SECS=1 ARASAKA_LOCK_CMD="$BATS_TEST_TMPDIR/fakelock" "$D/bin/arasaka-idle-lock"
}

@test "idle: BLANK y espera lanza el bloqueo una vez" {
  idle "printf 'BLANK Fri\n'"
  [ "$(wc -l < "$CALLS")" -eq 1 ]
}

@test "idle: UNBLANK antes de vencer lo cancela" {
  idle "(echo 'BLANK a'; sleep 0.3; echo 'UNBLANK b'; sleep 1.5)"
  [ "$(wc -l < "$CALLS")" -eq 0 ]
}

@test "idle: dos BLANK seguidos lanzan un solo bloqueo" {
  idle "printf 'BLANK a\nBLANK b\n'"
  [ "$(wc -l < "$CALLS")" -eq 1 ]
}

@test "idle: UNBLANK sin BLANK no hace nada" {
  idle "printf 'UNBLANK a\n'"
  [ "$(wc -l < "$CALLS")" -eq 0 ]
}

@test "i3: el vigilante de inactividad se lanza con la sesión" {
  grep -q '^exec --no-startup-id .*/bin/arasaka-idle-lock$' "$D/config"
}

@test "idle: con un bloqueo ya en curso, UNBLANK + BLANK no lanza un segundo" {
  CALLS="$BATS_TEST_TMPDIR/calls"; : > "$CALLS"
  printf '#!/bin/bash\necho lock >> "%s"\nsleep 4\n' "$CALLS" > "$BATS_TEST_TMPDIR/slowlock"; chmod +x "$BATS_TEST_TMPDIR/slowlock"
  (echo 'BLANK a'; sleep 1.6; echo 'UNBLANK b'; echo 'BLANK c'; sleep 1.6) | \
    env ARASAKA_WATCH_STDIN=1 ARASAKA_IDLE_LOCK_SECS=1 ARASAKA_LOCK_CMD="$BATS_TEST_TMPDIR/slowlock" "$D/bin/arasaka-idle-lock"
  [ "$(wc -l < "$CALLS")" -eq 1 ]
}

@test "bg: el usuario se dibuja en el campo UID (otro usuario, otra imagen)" {
  "$D/bin/arasaka-lock-bg" --size 1200x800 --user alfa --out "$BATS_TEST_TMPDIR/a.png"
  "$D/bin/arasaka-lock-bg" --size 1200x800 --user omega --out "$BATS_TEST_TMPDIR/b.png"
  ! cmp -s "$BATS_TEST_TMPDIR/a.png" "$BATS_TEST_TMPDIR/b.png"
}

# ---------- arasaka-authproto (intermediario que vacía el texto "Password:") ----------

# módulo "real" simulado: imprime los paquetes de $FAKE_OUT, guarda lo que recibe en $FAKE_IN y sale con $FAKE_RC
mkfake() {
  cat > "$BATS_TEST_TMPDIR/fakereal" <<'EOS'
#!/bin/bash
printf "$FAKE_OUT"
cat > "$FAKE_IN"
exit "${FAKE_RC:-0}"
EOS
  chmod +x "$BATS_TEST_TMPDIR/fakereal"
  export ARASAKA_AUTHPROTO_REAL="$BATS_TEST_TMPDIR/fakereal" FAKE_IN="$BATS_TEST_TMPDIR/fake-in"
  export ARASAKA_LOCK_PIDFILE="$BATS_TEST_TMPDIR/no-hay-saver.pid"
}

@test "authproto: el prompt de contraseña sale vacío" {
  mkfake
  FAKE_OUT='P 10\nPassword: \n' run "$D/bin/arasaka-authproto" < /dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "P 0" ]
}

@test "authproto: los demás paquetes pasan sin cambios" {
  mkfake
  FAKE_OUT='i 5\nhello\ne 3\nbad\n' run "$D/bin/arasaka-authproto" < /dev/null
  [ "$output" = $'i 5\nhello\ne 3\nbad' ]
}

@test "authproto: lo que llega del cuadro se reenvía intacto al módulo real" {
  mkfake
  printf 'P 6\nsecret\n' | FAKE_OUT='' "$D/bin/arasaka-authproto"
  [ "$(cat "$FAKE_IN")" = $'P 6\nsecret' ]
}

@test "authproto: propaga el código de salida del módulo real" {
  mkfake
  FAKE_OUT='' FAKE_RC=3 run "$D/bin/arasaka-authproto" < /dev/null
  [ "$status" -eq 3 ]
}

@test "authproto: sin módulo real falla con código distinto de 0" {
  ARASAKA_AUTHPROTO_REAL=/no/existe run "$D/bin/arasaka-authproto" < /dev/null
  [ "$status" -ne 0 ]
}

@test "lock: con python3 usa el intermediario como módulo de autenticación" {
  mkpath xsecurelock python3
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  grep -q "^XSECURELOCK_AUTHPROTO=$D/bin/arasaka-authproto\$" "$BATS_TEST_TMPDIR/xsecurelock.out"
}

@test "lock: sin python3 no cambia el módulo de autenticación" {
  mkpath xsecurelock
  run env -i PATH="$P" HOME="$HOME" "$D/bin/arasaka-lock"
  [ "$status" -eq 0 ]
  ! grep -q '^XSECURELOCK_AUTHPROTO=' "$BATS_TEST_TMPDIR/xsecurelock.out"
}

@test "authproto: avisa al saver (USR1 al abrirse el cuadro, USR2 al cerrarse)" {
  mkfake
  mkdir -p "$BATS_TEST_TMPDIR/sv"; LOG="$BATS_TEST_TMPDIR/sv.log"; : > "$LOG"
  cat > "$BATS_TEST_TMPDIR/sv/arasaka-lock-saver" <<EOS
#!/bin/bash
trap 'echo USR1 >> "$LOG"' USR1
trap 'echo USR2 >> "$LOG"' USR2
while :; do sleep 0.1; done
EOS
  chmod +x "$BATS_TEST_TMPDIR/sv/arasaka-lock-saver"
  "$BATS_TEST_TMPDIR/sv/arasaka-lock-saver" & SVP=$!
  echo "$SVP" > "$ARASAKA_LOCK_PIDFILE"; sleep 0.3
  FAKE_OUT='' run "$D/bin/arasaka-authproto" < /dev/null
  sleep 0.5; kill "$SVP"; wait "$SVP" 2>/dev/null || true
  [ "$status" -eq 0 ]
  [ "$(tr '\n' ' ' < "$LOG")" = "USR1 USR2 " ]
}

@test "authproto: no avisa a un proceso que no es el saver" {
  mkfake
  sleep 30 & OTRO=$!
  echo "$OTRO" > "$ARASAKA_LOCK_PIDFILE"
  FAKE_OUT='' run "$D/bin/arasaka-authproto" < /dev/null
  kill -0 "$OTRO"; kill "$OTRO"; wait "$OTRO" 2>/dev/null || true
  [ "$status" -eq 0 ]
}
