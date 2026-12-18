# Bloqueo Arasaka (xsecurelock) + netrunner temporal + divisiones estilo Terminator — Plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reemplazar el diálogo de bloqueo de xscreensaver por `xsecurelock` con un fondo que reproduce la captura del tema SDDM Arasaka, y añadir dos mejoras a ghostty (texto "netrunner" que desaparece, divisiones con atajos de Terminator).

**Architecture:** Tres scripts nuevos en `x11/bin` (generador de fondo, módulo saver de xsecurelock, envoltorio `arasaka-lock`) más un vigilante de inactividad. `x11/install.sh` los despliega y genera el fondo al tamaño real de la pantalla. `xss-lock` y los atajos de i3 pasan a llamar a `arasaka-lock`. Las mejoras de ghostty son cambios en el shader y en `x11-overrides.conf`.

**Tech Stack:** bash, ImageMagick (`magick`, `display`), xsecurelock 1.9, xss-lock, xscreensaver (solo saver), GLSL (ghostty), bats.

**Spec:** `docs/superpowers/specs/2026-12-18-xsecurelock-lockscreen-design.md`

## Global Constraints

- Todo vive en `x11/` y se despliega con `x11/install.sh` a `~/.config/i3-arasaka`; no se toca `~/.config/i3` ni ajustes globales.
- Paleta de `colors.toml`: rojo `#FB3048`, rojo oscuro `#B81D24`, rosa `#D85C60`, vino `#5A1A22`, negro de fondo `#000000`, cian de acento `#5DF4FE`.
- Pantalla DP-2 5120x1440 a 120 Hz: el fondo se genera al tamaño real (xrandr), nunca a tamaño fijo.
- No se copia código ni imágenes del repo SDDM; sin logos, todo dibujado con ImageMagick.
- El bloqueo nunca debe fallar abierto; las pruebas nunca bloquean la pantalla real (se usa `Xephyr :9` pequeño o un temporizador que mata el bloqueo).
- Los tests siguen el estilo de `x11/tests/*.bats` (`setup` instala en `$BATS_TEST_TMPDIR/d`).
- **Antes de empezar (lo hace el usuario):** `sudo apt install xsecurelock`.

## Review Focus

- El fondo del bloqueo falta o `magick`/`display` fallan: el saver debe caer a negro liso y el bloqueo seguir activo.
- `xsecurelock` no está instalado: `arasaka-lock` no debe dejar la pantalla desbloqueada en silencio (usa `i3lock` si existe, si no sale con error y notifica).
- Nombre de usuario con caracteres que ImageMagick interpreta (`%`, `@`, `\`): el texto `OPERATOR:` no debe romper ni leer archivos.
- `xrandr` sin salida (X caído o en pruebas): el generador acepta `--size` y falla con mensaje claro sin él.
- El vigilante de inactividad con eventos repetidos (`BLANK` dos veces, `UNBLANK` sin `BLANK`): no debe lanzar dos bloqueos ni uno espurio.

---

### Task 1: Generador del fondo `arasaka-lock-bg`

**Files:**
- Create: `x11/bin/arasaka-lock-bg`
- Test: `x11/tests/lock.bats`

**Interfaces:**
- Produces: `arasaka-lock-bg [--size WxH] [--user NOMBRE] --out ARCHIVO.png`. Sin `--size` lee la resolución de `xrandr --current` (la línea con `*`); si no hay, sale con código 1 y mensaje en stderr. `--user` por defecto `$USER`, se pasa a ImageMagick mediante `-annotate` con el texto escapado (no como `label:`), nunca como plantilla de formato.

- [ ] **Step 1: Escribir tests en `x11/tests/lock.bats`** (nuevo, mismo `setup` que `saver.bats`): `bg: genera PNG del tamaño pedido` (`--size 1280x360`, `identify -format %wx%h` igual a `1280x360`); `bg: barra roja a la izquierda` (píxel en x=6, y=mitad es `#E60012`-rojo vivo: canal R > 200, G < 80); `bg: el centro queda negro para el diálogo` (píxel en el centro exacto es negro puro); `bg: hay texto claro a la izquierda del centro` (algún píxel con R,G,B > 200 entre x=0.2W y x=0.45W); `bg: usuario con % y @ no rompe` (`--user 'a%b@c'` sale 0); `bg: sin --size y sin xrandr falla con mensaje` (`PATH` sin xrandr, estado 1, salida contiene `--size`).
- [ ] **Step 2: Ejecutar** `bats x11/tests/lock.bats` y comprobar que fallan por falta del script.
- [ ] **Step 3: Implementar `x11/bin/arasaka-lock-bg`** con ImageMagick: lienzo negro; barra roja de 16 px de ancho a la izquierda; wordmark `ARASAKA` (blanco, negrita) y `CORPORATION` (gris, tracking amplio) a la izquierda del centro; línea de barras `//////////` y línea fina blanca; `OPERATOR: <usuario>` en rojo/blanco; texto vertical rojo de versión (`ARASAKA OS V024.11.980`) abajo a la izquierda; `アラサカ社` abajo a la derecha; sesión arriba a la derecha (`SESSION: I3 (ARASAKA)`). Fuente monoespaciada Noto Sans Mono; para el kanji una fuente con japonés (`fc-match :lang=ja`). Todo en coordenadas relativas a `W`x`H`; el centro (zona del diálogo, ~480x300 px) queda negro.
- [ ] **Step 4: Ejecutar** `bats x11/tests/lock.bats` → todos pasan. Abrir el PNG de 1600x420 y revisar la composición a ojo.
- [ ] **Step 5: Commit** `feat(x11): generador del fondo de bloqueo Arasaka`.

### Task 2: Saver de xsecurelock y envoltorio `arasaka-lock`

**Files:**
- Create: `x11/bin/arasaka-lock-saver`, `x11/bin/arasaka-lock`
- Test: `x11/tests/lock.bats`

**Interfaces:**
- Consumes: `$BASE/lock-bg.png` generado por Task 1 (`BASE` = carpeta padre de `bin/`, igual que `arasaka-saver`).
- Produces: `arasaka-lock` (sin argumentos): exporta `XSECURELOCK_SAVER=$BASE/bin/arasaka-lock-saver`, `XSECURELOCK_FONT`, `XSECURELOCK_AUTH_BACKGROUND_COLOR=black`, `XSECURELOCK_AUTH_FOREGROUND_COLOR=#FB3048`, `XSECURELOCK_AUTH_WARNING_COLOR=#B81D24`, `XSECURELOCK_AUTH_TIMEOUT=600`, `XSECURELOCK_SHOW_DATETIME=1` y hace `exec xsecurelock`. Si `xsecurelock` no existe: `exec i3lock -c 000000` si hay `i3lock`; si no, `notify-send` y `exit 1`. `arasaka-lock-saver` usa `$XSCREENSAVER_WINDOW` (variable que xsecurelock define para sus savers).

- [ ] **Step 1: Escribir tests**: `lock: exporta fuente, colores y saver del tema` (stub `xsecurelock` en `PATH` que vuelca `env` a un archivo; assertions sobre `XSECURELOCK_SAVER` terminado en `arasaka-lock-saver`, `XSECURELOCK_AUTH_FOREGROUND_COLOR=#FB3048`, `XSECURELOCK_AUTH_TIMEOUT=600`); `lock: sin xsecurelock usa i3lock` (stub de `i3lock` que registra args, sin `xsecurelock` en `PATH`; args contienen `-c`); `lock: sin xsecurelock ni i3lock sale con 1` (estado 1, nunca 0); `saver: sin PNG cae a negro y sale 0` (`display` stub que registra args, sin `lock-bg.png`; el stub se invoca con `-window` y color negro); `saver: con PNG lo dibuja en la ventana` (con `lock-bg.png`, el stub recibe `-window $XSCREENSAVER_WINDOW` y la ruta del PNG).
- [ ] **Step 2: Ejecutar** `bats x11/tests/lock.bats`, confirmar que fallan.
- [ ] **Step 3: Implementar los dos scripts.** El saver sin ventana (`XSCREENSAVER_WINDOW` vacío) sale con 1 y mensaje, como `arasaka-saver`. El envoltorio deduce `BASE` con `readlink -f "$0"`, no con `$HOME`.
- [ ] **Step 4: Ejecutar** `bats x11/tests/lock.bats` → pasan.
- [ ] **Step 5: Commit** `feat(x11): saver y envoltorio de xsecurelock`.

### Task 3: Instalación, i3 y xscreensaver sin bloqueo

**Files:**
- Modify: `x11/install.sh` (`REQUIRED` línea 6; tras el bloque del screensaver, ~línea 66), `x11/i3/config` (líneas 30, 140, 141), `x11/saver/xscreensaver.in` (`lock:` y `lockTimeout`), `x11/tests/deps.bats`, `x11/tests/install.bats` si lista scripts, `x11/README.md`
- Test: `x11/tests/lock.bats`

**Interfaces:**
- Consumes: `arasaka-lock-bg`, `arasaka-lock`, `arasaka-lock-saver` (Tasks 1–2).
- Produces: `$DEST/lock-bg.png` generado en cada instalación con `--size` tomado de `ARASAKA_LOCK_SIZE` si está definida (los tests usan `1280x360` para ir rápido) y, si no, de xrandr; si el generador falla la instalación continúa con aviso (el saver cae a negro).

- [ ] **Step 1: Escribir tests**: `install: genera lock-bg.png`; `i3: xss-lock y atajos usan arasaka-lock` (`grep` de `xss-lock .* -- .*arasaka-lock`, `\$mod+Escape` y `Ctrl+Mod1+l` apuntan a `arasaka-lock`, y ninguna línea de bloqueo contiene `xscreensaver-command -lock`); `xscreensaver: su bloqueo está desactivado` (`xshome/.xscreensaver` contiene `lock:\s*False`).
- [ ] **Step 2: Ejecutar** y ver fallar.
- [ ] **Step 3: Implementar**: añadir `xsecurelock` a `REQUIRED`; generar el fondo en `install.sh` con `ARASAKA_LOCK_SIZE`; en `x11/i3/config` sustituir `xscreensaver-command -lock` por `$HOME/.config/i3-arasaka/bin/arasaka-lock` en las tres líneas; en `xscreensaver.in` poner `lock: False`. Actualizar `deps.bats` si enumera las dependencias.
- [ ] **Step 4: Ejecutar** `bats x11/tests` completo → todo pasa; `i3 -C -c x11/i3/config` sin errores.
- [ ] **Step 5: Commit** `feat(x11): xss-lock y atajos usan el bloqueo Arasaka`.

### Task 4: Vigilante de inactividad `arasaka-idle-lock`

**Files:**
- Create: `x11/bin/arasaka-idle-lock`
- Modify: `x11/i3/config` (nueva línea `exec --no-startup-id` junto a la de xscreensaver)
- Test: `x11/tests/lock.bats`

**Interfaces:**
- Consumes: `arasaka-lock` (Task 2) y `xscreensaver-command -watch` (emite líneas `BLANK ...`, `UNBLANK ...`, `LOCK ...`, `RUN ...`).
- Produces: `arasaka-idle-lock` lee eventos de stdin si `ARASAKA_WATCH_STDIN=1` (para tests) o de `xscreensaver-command -watch`; al `BLANK` arranca un temporizador de `ARASAKA_IDLE_LOCK_SECS` (por defecto 300) y al vencer ejecuta `arasaka-lock` una sola vez; `UNBLANK` lo cancela; un segundo `BLANK` sin `UNBLANK` no lo duplica; `UNBLANK` sin `BLANK` se ignora.

- [ ] **Step 1: Escribir tests** (stub `arasaka-lock` que cuenta llamadas; `ARASAKA_IDLE_LOCK_SECS=1`): `idle: BLANK y espera lanza el bloqueo una vez`; `idle: UNBLANK antes de vencer lo cancela`; `idle: dos BLANK seguidos lanzan un solo bloqueo`; `idle: UNBLANK sin BLANK no hace nada`.
- [ ] **Step 2: Ejecutar** y ver fallar.
- [ ] **Step 3: Implementar** el script (bucle `while read` con un PID de temporizador en segundo plano; limpiar con `trap`). Añadirlo al `i3/config` como `exec --no-startup-id $HOME/.config/i3-arasaka/bin/arasaka-idle-lock`.
- [ ] **Step 4: Ejecutar** `bats x11/tests` → pasan.
- [ ] **Step 5: Commit** `feat(x11): bloqueo automático tras el saver`.

### Task 5: Verificación segura del bloqueo (sin tocar tu pantalla)

**Files:** ninguno (solo comprobaciones; los hallazgos van a la memoria).

- [ ] **Step 1:** Con `xsecurelock` instalado por el usuario, correr `x11/install.sh` y abrir `Xephyr :9 -screen 1600x420`. En él: `DISPLAY=:9 XSECURELOCK_SAVER=... timeout 25 x11/bin/arasaka-lock`; capturar con `xwd -root | magick xwd:- ...` (no con `maim`, sale negro) y revisar que se ve el fondo con la barra roja y el wordmark.
- [ ] **Step 2:** Prueba en la pantalla real con salida garantizada: `( sleep 30; pkill -x xsecurelock ) & ~/.config/i3-arasaka/bin/arasaka-lock`; el usuario confirma que ve el diseño y que escribir la contraseña desbloquea.
- [ ] **Step 3:** Comprobar que `loginctl lock-session` lanza el bloqueo y que, tras `xscreensaver-command -activate` y 5 min (o `ARASAKA_IDLE_LOCK_SECS` bajo), aparece el bloqueo.

### Task 6: El texto "netrunner" desaparece a los 15 s

**Files:**
- Modify: `x11/ghostty/arasaka-hud-x11.glsl` (función `netrunnerText` y su llamada en `mainImage`)
- Test: `x11/tests/terminal.bats`

**Interfaces:**
- Consumes: uniform `iTime` de ghostty (segundos desde que se abrió la superficie).
- Produces: el texto se pinta mientras `iTime < 15.0`; entre 15 y 16 s se desvanece (`1.0 - smoothstep(15.0, 16.0, iTime)` multiplicando la opacidad `0.92`). Como `custom-shader-animation = false`, el cambio se verá en el primer redibujado posterior a los 15 s; esto es lo acordado con el usuario.

- [ ] **Step 1: Test** `shader: el texto netrunner depende de iTime con fundido de 15 a 16 s` (`grep` de `smoothstep(15.0, 16.0, iTime)` dentro del shader instalado).
- [ ] **Step 2:** Ejecutar y ver fallar.
- [ ] **Step 3: Implementar** el desvanecido en `mainImage` sin tocar el resto del shader; confirmar que compila abriendo ghostty con el config instalado (sin líneas `spirv error` en el log).
- [ ] **Step 4:** Ejecutar `bats x11/tests`; verificar en una captura que a los 3 s el texto está y que tras 16 s y un redibujado (escribir algo) ya no.
- [ ] **Step 5: Commit** `feat(x11): el estado netrunner desaparece a los 15 s`.

### Task 7: Divisiones de terminal con atajos de Terminator

**Files:**
- Modify: `x11/ghostty/x11-overrides.conf`
- Test: `x11/tests/terminal.bats`

**Interfaces:**
- Produces: en el config instalado, las líneas `keybind` (las últimas ganan sobre las del repo): `ctrl+shift+o=new_split:down`, `ctrl+shift+e=new_split:right`, `alt+arrow_up|down|left|right=goto_split:up|down|left|right`, `ctrl+shift+x=toggle_split_zoom`. Se conservan `ctrl+shift+w` (cerrar) y las de `resize_split` del repo.

- [ ] **Step 1: Test** `ghostty: atajos de división estilo Terminator` (cada línea `keybind` anterior aparece en `$D/ghostty/config`).
- [ ] **Step 2:** Ejecutar y ver fallar.
- [ ] **Step 3: Implementar** las líneas en `x11-overrides.conf` con un comentario que avise de que `Alt+flechas` choca con el salto de palabra de readline.
- [ ] **Step 4:** Ejecutar `bats x11/tests`; abrir una terminal nueva, dividir con `Ctrl+Shift+O` y `Ctrl+Shift+E`, moverse con `Alt+flechas`, y confirmar con el usuario.
- [ ] **Step 5: Commit** `feat(x11): divisiones de terminal con atajos de Terminator`.

### Task 8: Documentación y cierre

**Files:**
- Modify: `x11/README.md`, memoria del proyecto.

- [ ] **Step 1:** Documentar en el README el bloqueo (xsecurelock, fondo generado, cómo regenerarlo con `x11/install.sh`), el vigilante, el desvanecido de netrunner y los atajos de división.
- [ ] **Step 2:** Correr `bats x11/tests` completo, desplegar con `x11/install.sh`, commit `docs(x11): bloqueo, netrunner temporal y divisiones`.
- [ ] **Step 3:** Actualizar la memoria del proyecto con lo hecho y lo pendiente.

---

## Self-review

- **Cobertura del spec:** fondo (Task 1), saver y envoltorio (2), `xss-lock`/atajos/xscreensaver sin bloqueo/instalación/dependencia (3), bloqueo por inactividad (4), pruebas seguras (5), más las dos ideas nuevas (6 y 7) y documentación (8). El `OPERATOR:` está en Task 1; `LOCAL_TIME` lo muestra el diálogo (`XSECURELOCK_SHOW_DATETIME=1`, Task 2).
- **Consistencia de nombres:** `arasaka-lock-bg`, `arasaka-lock-saver`, `arasaka-lock`, `arasaka-idle-lock`, `lock-bg.png` y `ARASAKA_LOCK_SIZE` se usan igual en todas las tareas.
- **Riesgo conocido:** el desvanecido a los 15 s depende de un redibujado (animación apagada); es lo acordado. Las variables `XSECURELOCK_*` se verifican contra `man xsecurelock` instalado antes de fijar sus nombres (Task 2, Step 3).
