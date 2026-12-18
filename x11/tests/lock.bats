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

@test "saver: sin PNG se queda vivo (ventana negra) y no lanza el dibujante" {
  mkpath python3
  rm -f "$D/lock-bg.png"
  run timeout 1 env -i PATH="$P" HOME="$HOME" XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 124 ]
  [ ! -e "$BATS_TEST_TMPDIR/python3.out" ]
}

@test "saver: sin python3 se queda vivo (ventana negra)" {
  mkpath
  run timeout 1 env -i PATH="$P" HOME="$HOME" XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 124 ]
}

@test "saver: con PNG lo dibuja en la ventana de xsecurelock (Gtk.Plug)" {
  mkpath python3
  "$D/bin/arasaka-lock-bg" --size 400x200 --out "$D/lock-bg.png"
  run timeout 3 env -i PATH="$P" HOME="$HOME" XSCREENSAVER_WINDOW=0x123 "$D/bin/arasaka-lock-saver"
  [ "$status" -eq 0 ]
  grep -q -- "^ARGS:.*/bin/arasaka-lock-plug.py 0x123 $D/lock-bg.png" "$BATS_TEST_TMPDIR/python3.out"
  [ -f "$D/bin/arasaka-lock-plug.py" ]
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
  grep -q '^exec --no-startup-id xss-lock .* -- .*/bin/arasaka-lock$' "$D/config"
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
