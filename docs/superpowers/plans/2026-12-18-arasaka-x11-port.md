# Arasaka X11 (i3) Port Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Entrada "i3 Arasaka" en el login (GDM) que reproduce el escritorio del tema `arasaka-corp` (barra, 3 cartas HUD, wallpaper, terminal, rofi, dunst, screensaver) sobre X11, visualmente igual a `screenshots/clean-workspace.png`.

**Architecture:** Las fuentes viven en el repo bajo `x11/` y `x11/install.sh` las despliega a `~/.config/i3-arasaka/` (sesión aislada, sin tocar `~/.config/i3`, `~/.xscreensaver`, terminator/rofi globales). eww (compilado sin Wayland) dibuja barra y cartas; los datos salen de scripts shell que emiten JSON y tienen tests. Todo se lanza con `exec` desde el config i3 de la sesión.

**Tech Stack:** i3, eww (x11), picom, kitty, rofi, dunst, feh, ImageMagick, xscreensaver + tte, bash, bats (tests de scripts).

**Spec:** `docs/superpowers/specs/2026-12-16-arasaka-x11-port-design.md`

## Global Constraints

- Sesión aislada en `~/.config/i3-arasaka/`; NO tocar `~/.config/i3`, `~/.xscreensaver`, config global de terminator/rofi.
- NO ejecutar `install.sh` del repo raíz (es Hyprland/Wayland).
- Paleta verbatim de `colors.toml`: card bg `#14101F`, borde `#FB3048`, bg `#210E15`, muted `#331319`, texto `#D85C60`, brillante `#FCFCFC`, cyan `#5DF4FE`, crimson `#B81D24`, selection `#5A1A22`.
- Fuente: JetBrainsMono Nerd Font (ya instalada).
- Assets reutilizados tal cual: `omawidgets/assets/{hud-corner,hud-divider,arasaka-crest}.svg`, `backgrounds/*.png`, `ghostty/assets/*`, `screensaver/screensaver.txt`.
- Mod key del config i3 de la sesión: `Mod1` (defaults de `/etc/i3/config`); no añadir atajos/gaps/scripts personales no pedidos (ver memoria `i3-arasaka-session`).
- Instalar paquetes requiere sudo: lo ejecuta el usuario con `! sudo apt install ...`.
- **Monitor actual: `DP-2` 5120x1440** (la memoria decía 3840x1080; verificar con `xrandr --listmonitors` al ejecutar y usar el valor real).
- Diferencias aceptadas y a documentar: shader CRT (sin glow idéntico), anillos animados por polling, terminal sin shader.

## Review Focus

- Monitor distinto al asumido (resolución/nombre cambia): wallpaper, barra y cartas deben calcularse desde `xrandr`, no hardcodear 5120x1440.
- GPU sin NVIDIA activa / `nvidia-smi` ausente o lento: la fila GPU muestra `—` y el poll no cuelga.
- Sin batería (sobremesa, `/sys/class/power_supply/BAT*` ausente): carta Battery muestra "AC" y no rompe el JSON.
- `powerprofilesctl` ausente o daemon parado: carta Power deshabilita botones y muestra mensaje, no error.
- Reinicio de sesión i3 (`Mod1+Shift+r`) o recarga: no deben quedar eww/picom/dunst duplicados.

---

## File Structure

```
x11/
  install.sh                 # despliega x11/ -> ~/.config/i3-arasaka, checks de deps
  i3/config                  # config de sesión (migrado desde ~/.config/i3-arasaka/config)
  i3/i3status.conf           # solo respaldo; la barra real es eww
  bin/arasaka-session        # launcher (copiado a /usr/local/bin por el usuario)
  bin/arasaka-stats          # JSON: cpu/ram/swap/gpu/historial
  bin/arasaka-battery        # JSON: batería
  bin/arasaka-power          # get/set perfil de energía
  bin/arasaka-workspaces     # stream JSON de workspaces desde i3-msg subscribe
  bin/arasaka-wallpaper      # compone y aplica wallpaper según xrandr
  bin/arasaka-autostart      # mata duplicados y arranca eww/picom/dunst
  eww/eww.yuck, eww.scss     # barra + cartas
  picom/picom.conf
  kitty/kitty.conf
  dunst/dunstrc
  rofi/arasaka.rasi
  saver/arasaka-saver
  tests/*.bats               # tests de scripts de datos
```

---

### Task 1: Esqueleto en el repo e instalador idempotente

**Files:**
- Create: `x11/install.sh`, `x11/i3/config`, `x11/bin/arasaka-session`, `x11/bin/arasaka-autostart`, `x11/tests/install.bats`
- Modify: `.gitignore` no aplica; no se toca el `install.sh` raíz.

**Interfaces:**
- Produces: `x11/install.sh [--dest DIR]` (default `~/.config/i3-arasaka`) que copia `x11/*` y `x11/bin/*` a `DIR/bin`; exit 0 idempotente. `arasaka-autostart` sin args: termina procesos previos propios (`eww`, `picom`, `dunst`) y los relanza, nunca dos instancias.

- [ ] **Step 1: Test `install.bats`:** `@test "install copia i3/config a --dest"` (usa `$BATS_TMPDIR`, afirma que `$dest/config` existe y `diff` con `x11/i3/config` vacío) y `@test "install es idempotente"` (dos ejecuciones, exit 0 ambas, mismo árbol).
- [ ] **Step 2:** `bats x11/tests/install.bats` → FAIL (sin install.sh).
- [ ] **Step 3: Implementar `x11/install.sh`** respaldando cualquier `config` previo del destino a `config.bak-<fecha>` solo si difiere. Migrar a `x11/i3/config` el config actual de `~/.config/i3-arasaka/config` (ya basado en `/etc/i3/config`, paleta repo) y añadir `exec_always --no-startup-id ~/.config/i3-arasaka/bin/arasaka-autostart` (exec_always cubre reload sin duplicar porque autostart mata previos).
- [ ] **Step 4:** `bats x11/tests/install.bats` → PASS; `i3 -C -c x11/i3/config` sin errores.
- [ ] **Step 5: Commit** `feat(x11): scaffold i3 session sources and idempotent installer`

### Task 2: Wallpaper compuesto al monitor real

**Files:**
- Create: `x11/bin/arasaka-wallpaper`, `x11/tests/wallpaper.bats`

**Interfaces:**
- Produces: `arasaka-wallpaper [--size WxH] [--out FILE] [--apply]`. Sin `--size` lee `xrandr` (monitor primario). Genera PNG de exactamente `WxH` con ImageMagick a partir de `backgrounds/00-arasaka-1920x1080.png`: fondo `#14101F` a tamaño completo, imagen escalada por altura (sin recortar logo ni cartas) anclada a la derecha/centro según capturas; con `--apply` ejecuta `feh --bg-fill`.

- [ ] **Step 1: Test:** `@test "genera PNG con tamaño pedido"`: `arasaka-wallpaper --size 5120x1440 --out $T/w.png` y `identify -format %wx%h $T/w.png` == `5120x1440`; y `--size 1920x1080` == `1920x1080`.
- [ ] **Step 2:** correr → FAIL.
- [ ] **Step 3: Implementar** con `magick`/`convert`; decisión: `-resize x${H}` + `-gravity center -extent WxH` sobre fondo `#14101F`, y en ultrawide extender con el mismo degradado lateral (copiar columna de borde con `-virtual-pixel Edge -distort`). Comparar visualmente con `screenshots/clean-workspace.png` (el usuario aprueba el resultado).
- [ ] **Step 4:** tests PASS; abrir el PNG con la herramienta Read y verificar que el logo ARASAKA y DAEMON no están recortados.
- [ ] **Step 5: Commit** `feat(x11): compose wallpaper to detected monitor size`

### Task 3: Scripts de datos con tests

**Files:**
- Create: `x11/bin/arasaka-stats`, `x11/bin/arasaka-battery`, `x11/bin/arasaka-power`, `x11/tests/data.bats`, `x11/tests/fixtures/{meminfo,stat1,stat2,BAT0/*}`

**Interfaces:**
- `arasaka-stats` → una línea JSON: `{"cpu":int,"cpu_temp":int|null,"cpu_mhz":int,"load":float,"threads":int,"cpu_model":str,"cores":[int...],"history":[int x40],"mem":{"used_kib":int,"total_kib":int,"pct":int},"swap":{"used_kib":int,"pct":int},"gpu":{"name":str,"pct":int|null}}`. Mantiene historial en `$XDG_RUNTIME_DIR/arasaka-cpu-history`. Env `ARASAKA_PROC` (default `/proc`) para fixtures.
- `arasaka-battery` → `{"present":bool,"pct":int,"state":"charging|discharging|full|ac","remaining":"3h 33m","watts":float,"cycles":int}`; env `ARASAKA_PS` (default `/sys/class/power_supply`).
- `arasaka-power get` → `saver|balanced|performance|unavailable`; `arasaka-power set <perfil>`.

- [ ] **Step 1: Tests (`data.bats`):** con fixtures, `arasaka-stats | jq -e '.mem.pct==42'`; dos lecturas `/proc/stat` fixture dan `.cpu==8`; sin `nvidia-smi` en PATH `.gpu.pct==null` y el script termina en <2 s; `arasaka-battery` con `ARASAKA_PS` vacío da `.present==false and .state=="ac"`; con fixture BAT0 al 47% descargando `.pct==47 and .state=="discharging"`; `arasaka-power get` con `powerprofilesctl` ausente imprime `unavailable` y exit 0.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3: Implementar** los tres scripts (bash + jq; `nvidia-smi` con `timeout 1`). Temperatura desde `/sys/class/hwmon` (k10temp/coretemp).
- [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(x11): data scripts for stats, battery and power profile`

### Task 4: Instalar eww (x11) y Nerd Font verificada

**Files:**
- Modify: `x11/install.sh` (función `check_deps`), Create: `x11/tests/deps.bats`

**Interfaces:**
- Produces: `x11/install.sh --check` imprime faltantes (`eww picom kitty dunst rofi feh magick jq bats xscreensaver tte`) y sale 1 si falta alguno; `x11/install.sh --build-eww` compila eww con `cargo install --git https://github.com/elkowar/eww --no-default-features --features x11` a `~/.local/bin`.

- [ ] **Step 1: Test:** `--check` con PATH vacío sale 1 y lista `eww`.
- [ ] **Step 2:** FAIL. **Step 3:** implementar. 
- [ ] **Step 4:** pedir al usuario `! sudo apt install libgtk-3-dev libdbusmenu-gtk3-dev libpango1.0-dev jq bats` si faltan; ejecutar `--build-eww`; verificar `eww --version`. Confirmar `fc-list | grep -i "JetBrainsMono Nerd"`.
- [ ] **Step 5: Commit** `feat(x11): dependency check and eww build helper`

### Task 5: Cartas HUD en eww (Performance, Battery, Power profile)

**Files:**
- Create: `x11/eww/eww.yuck` (ventanas `card-sys`, `card-bat`, `card-pwr`), `x11/eww/eww.scss`, `x11/eww/assets/` (copia/symlink de los SVG del repo en el instalador)

**Interfaces:**
- Consumes: `arasaka-stats`, `arasaka-battery`, `arasaka-power` (Task 3) vía `defpoll` (stats 2s, battery 10s, power 5s).
- Produces: ventanas `card-sys` 268px de ancho (medidas de `SystemCard.qml`/`Card.qml`: sin radio, borde 1-2px `#FB3048`, fondo `#14101F`, `hud-corner.svg` 12px en esquinas TL y BR(180°), etiqueta "ARASAKA // SYS|PWR|MODE" 8px bold letterspacing + `arasaka-crest.svg`), apiladas bajo la barra a la izquierda con la separación de la captura. Anillo CPU = `circular-progress` color `#FB3048` (`#FDF500` si temp ≥85°C); filas MEMORY/SWAP/GPU como barras; selector de perfil con 3 botones que llaman `arasaka-power set`.

- [ ] **Step 1:** definir variables y `eww open card-sys` con datos fixture: `ARASAKA_PROC=x11/tests/fixtures` para screenshot reproducible.
- [ ] **Step 2:** Implementar las tres ventanas con geometría calculada para el monitor (x=44, y bajo barra; comparar con la captura escalando por `monitor_h/1546`).
- [ ] **Step 3:** Verificar en Xephyr (`Xephyr :2 -screen 5120x1440` + i3-arasaka) con `import -window root` y comparar lado a lado con `screenshots/clean-workspace.png` usando Read. El usuario aprueba.
- [ ] **Step 4:** Caso GPU ausente y batería ausente: la carta Battery muestra "AC" (Review Focus); capturar ambos.
- [ ] **Step 5: Commit** `feat(x11): eww HUD cards matching omawidgets`

### Task 6: Barra superior eww con workspaces i3

**Files:**
- Create: `x11/bin/arasaka-workspaces`, `x11/tests/workspaces.bats`; Modify: `x11/eww/eww.yuck`, `eww.scss`

**Interfaces:**
- Produces: `arasaka-workspaces` stream (una línea JSON por evento): `[{"num":int,"focused":bool,"urgent":bool,"visible":bool}]`, vía `i3-msg -t subscribe -m '["workspace"]'` + `get_workspaces`. Ventana eww `bar` (`:windowtype "dock"`, `:reserve (struts :side "top" :distance "50px")`, ancho completo, fondo `#14101F`/`#210E15`) con: workspaces a la izquierda, reloj/fecha centro-derecha, stats (RAM %, volumen, red) y bandeja básica a la derecha. Iconos de estado según `clean-workspace.png`; lo no portable (módulos Waybar específicos de Omarchy) se omite y se lista en el README.

- [ ] **Step 1: Test:** con `i3-msg` stub (función en PATH) que devuelve 2 workspaces, `arasaka-workspaces --once | jq -e 'length==2 and .[0].focused==true'`.
- [ ] **Step 2:** FAIL. **Step 3:** implementar script y ventana `bar`. **Step 4:** PASS + captura Xephyr: ventanas normales no se solapan con la barra (strut). 
- [ ] **Step 5: Commit** `feat(x11): eww top bar with i3 workspaces`

### Task 7: picom + terminal (ghostty ya compilado; kitty solo de respaldo)

> **Actualización 2026-12-18:** ghostty 1.4.0 compilado e instalado en `~/.local/bin/ghostty` (zig 0.17.1 en `~/.local/opt`, build: `zig build -Doptimize=ReleaseFast -Dgtk-wayland=false -Dgtk-x11=true -p ~/.local`; sin `-Dgtk-wayland=false` pide `gtk4-layer-shell`). Arranca en X11 con el config del repo. Por tanto `arasaka-term` debe lanzar `ghostty --config-file=<ghostty/config del repo instalado>` y usar el shader `arasaka-hud.glsl`; kitty queda solo si el shader falla en X11. Pendiente: verificar visualmente shader, esquinas HUD y `gtk-arasaka.css`.

(Texto original, versión kitty:)
### Task 7 (kitty)

**Files:**
- Create: `x11/picom/picom.conf`, `x11/kitty/kitty.conf`, `x11/bin/arasaka-term`

**Interfaces:**
- Produces: `arasaka-term` = `kitty --config ~/.config/i3-arasaka/kitty/kitty.conf "$@"`. kitty: paleta del repo (`ghostty` via `colors.toml`), `background_opacity 0.92`, `background_image` = `ghostty/assets/samurai-logo.png` con `background_image_layout cscaled`, `background_tint 0.92`, fuente Liberation Mono 9 como el config de ghostty, padding 14. picom: backend `glx`, sin sombras en `dock`/eww, borde no soportado por picom → borde 1px vía i3 `client.focused #FB3048`. Terminator del config i3 se reemplaza por `arasaka-term` en `bindsym Mod1+Return`.

- [ ] **Step 1:** Escribir configs. **Step 2:** `picom --config … --diagnostics` y `kitty --config … --debug-config` sin errores. **Step 3:** captura Xephyr/real de la terminal y comparar con `screenshots/ghostty-terminal.png`; documentar que esquinas HUD/estado netrunner no son idénticos (ghostty no instalable) salvo aprobación para overlay eww decorativo.
- [ ] **Step 4:** Commit `feat(x11): picom and kitty themed like ghostty config`

### Task 8: rofi y dunst

**Files:**
- Create: `x11/rofi/arasaka.rasi`, `x11/dunst/dunstrc`

- [ ] **Step 1:** Portar `~/.config/i3-arasaka/rofi-arasaka.rasi` existente al estilo HUD (fondo `#14101F`, borde `#FB3048`, sin radio, selección `#5A1A22`, texto `#D85C60`). `Mod1+d` → `rofi -show drun -theme ~/.config/i3-arasaka/rofi/arasaka.rasi` (flag `-theme`, no config global).
- [ ] **Step 2:** dunstrc con `-conf` explícito en autostart (`dunst -conf ~/.config/i3-arasaka/dunst/dunstrc`), colores del repo, `frame_width=1`, `corner_radius=0`.
- [ ] **Step 3:** Verificar: `dunstify test "hola"` y `rofi -dump-theme` sin errores. Commit `feat(x11): rofi and dunst themes`

### Task 9: Screensaver con paleta y logo del repo

**Files:**
- Modify/Create: `x11/saver/arasaka-saver`, `~/.config/i3-arasaka/xshome/.xscreensaver` (vía install.sh)

**Interfaces:**
- `arasaka-saver` toma el logo de `screensaver/screensaver.txt` del repo (copiado a `~/.config/i3-arasaka/screensaver.txt`, no más `~/.config/i3/arasaka_logo.txt`), gradiente `#FB3048`→`#710100`, fondo `#14101F`, mismos args `tte` que `scripts/install-screensaver.sh`.

- [ ] **Step 1:** Leer `scripts/install-screensaver.sh` y replicar parámetros tte. **Step 2:** Implementar. **Step 3:** Probar en Xephyr con `xscreensaver-command -activate` y comparar con `screenshots/screensaver.png`. **Step 4:** Commit `feat(x11): port screensaver to repo palette and logo`

### Task 10: Integración, login real, docs y memoria

**Files:**
- Create: `x11/README.md`; Modify: README raíz (sección X11), memoria `i3-arasaka-session.md`

- [ ] **Step 1:** `x11/install.sh` completo sobre `~/.config/i3-arasaka`; usuario copia `arasaka-session` a `/usr/local/bin` si cambió (`! sudo cp …`).
- [ ] **Step 2:** Test de recarga: `i3-msg reload` ×3 y `pgrep -c eww`==1 (un solo daemon), `pgrep -c picom`==1, `pgrep -c dunst`==1 (Review Focus).
- [ ] **Step 3:** Usuario cierra sesión, elige "i3 Arasaka" en GDM; checklist visual contra `clean-workspace.png`: barra, 3 cartas, wallpaper, `Mod1+Return`, `Mod1+d`, notificación, saver. Registrar diferencias honestas en `x11/README.md`.
- [ ] **Step 4:** Actualizar memoria del proyecto (qué se hizo / pendiente). **Step 5:** Commit `docs(x11): README, differences and usage`
