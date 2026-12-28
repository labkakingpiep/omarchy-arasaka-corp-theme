#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

# la versión se fija para que el resultado no dependa del ghostty de cada equipo
setup() { export ARASAKA_LOCK_SIZE=640x180 ARASAKA_GHOSTTY_VERSION=1.4.0; D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

@test "ghostty/config instalado no deja marcadores __CONFIG_DIR__" {
  [ -f "$D/ghostty/config" ] && [ -f "$D/ghostty/gtk-arasaka.css" ]
  run grep -c '__CONFIG_DIR__' "$D/ghostty/config" "$D/ghostty/gtk-arasaka.css"
  [ "$status" -ne 0 ] || [[ "$output" != *":"[1-9]* ]]
}

@test "las rutas de shader, imagen y css del config existen" {
  for key in custom-shader background-image gtk-custom-css; do
    path=$(awk -F' = ' -v k="$key" '$1==k{print $2; exit}' "$D/ghostty/config")
    [ -f "$path" ]
  done
}

@test "overrides X11: sin decoración GTK y opacidad de fondo < 1 (efecto cristal con picom)" {
  grep -q '^window-decoration = none' "$D/ghostty/config"
  op=$(awk -F' = ' '$1=="background-opacity"{print $2}' "$D/ghostty/config")
  [ -n "$op" ]; awk -v o="$op" 'BEGIN{exit !(o<1)}'
}

@test "la paleta de colors.toml está en el config" {
  grep -qi '^background = 210E15' "$D/ghostty/config"
  grep -qi '^foreground = D85C60' "$D/ghostty/config"
}

@test "arasaka-term usa el config aislado, no el global" {
  grep -q 'ghostty/config' "$D/bin/arasaka-term"
  grep -q -- '--config-file' "$D/bin/arasaka-term"
  grep -q 'gtk-single-instance=false' "$D/bin/arasaka-term"
}

@test "ghostty valida el config instalado" {
  command -v ghostty >/dev/null || skip "ghostty no instalado"
  env -u ARASAKA_GHOSTTY_VERSION "$ROOT/x11/install.sh" --dest "$D" >/dev/null   # con la versión real
  run ghostty +validate-config --config-file="$D/ghostty/config"
  [ "$status" -eq 0 ]
}

@test "picom.conf existe y autostart lo lanza con ese config" {
  [ -f "$D/picom/picom.conf" ]
  grep -q 'picom' "$ROOT/x11/bin/arasaka-autostart"
}

@test "el estado netrunner lo dibuja el shader y el CSS instalado ya no usa la imagen" {
  grep -q 'netrunnerText' "$D/ghostty/shaders/arasaka-hud.glsl"
  ! grep -q 'netrunner-status.png' "$D/ghostty/gtk-arasaka.css"
  ! grep -q 'background-image' "$D/ghostty/gtk-arasaka.css"
  # el CSS del repo (Hyprland) no se toca
  grep -q 'netrunner-status.png' "$ROOT/ghostty/gtk-arasaka.css"
}

@test "shader: el texto netrunner depende de iTime con fundido de 15 a 16 s" {
  grep -q 'smoothstep(15.0, 16.0, iTime)' "$D/ghostty/shaders/arasaka-hud.glsl"
}

@test "ghostty: atajos de división estilo Terminator" {
  c="$D/ghostty/config"
  for k in ctrl+shift+o=new_split:down ctrl+shift+e=new_split:right ctrl+shift+x=toggle_split_zoom \
           alt+arrow_up=goto_split:up alt+arrow_down=goto_split:down alt+arrow_left=goto_split:left alt+arrow_right=goto_split:right performable:shift+tab=goto_split:next; do
    grep -qx "keybind = $k" "$c" || { echo "falta keybind = $k"; return 1; }
  done
  grep -q 'resize_split' "$c"          # se conservan las del repo
  ! grep -q 'ctrl+shift+tab' "$c"      # solo Shift+Tab hacia el siguiente, sin atajo al anterior
}

# ---------- ghostty antiguo ----------
viejo() { V="$BATS_TEST_TMPDIR/v$1"; ARASAKA_GHOSTTY_VERSION="$1" "$ROOT/x11/install.sh" --dest "$V" >/dev/null; c="$V/ghostty/config"; }

@test "ghostty 1.1: se comentan las opciones que esa versión rechaza" {
  viejo 1.1.3
  ! grep -qE '^(gtk-toolbar-style|async-backend|background-image)' "$c"
  ! grep -v '^#' "$c" | grep -qE 'ssh-env|arrow_'
  grep -qx 'shell-integration-features = no-cursor' "$c"
  grep -qx 'keybind = alt+up=goto_split:up' "$c"
  grep -qx 'keybind = super+control+shift+alt+down=resize_split:down,100' "$c"
}

@test "ghostty 1.1 y 1.2: el shader no usa iFocus" {
  for v in 1.1.3 1.2.3; do viejo $v; ! grep -q 'iFocus' "$V/ghostty/shaders/arasaka-hud.glsl"; done
}

@test "ghostty 1.2: la configuración queda completa" {
  viejo 1.2.0; grep -q '^background-image = ' "$c"; grep -q 'arrow_up' "$c"
}

@test "ghostty actual: conserva todo, incluido el foco en el shader" {
  grep -q '^background-image = ' "$D/ghostty/config"; grep -q 'iFocus' "$D/ghostty/shaders/arasaka-hud.glsl"
}

@test "ghostty: los ajustes propios van en ghostty/local.conf y reinstalar no los toca" {
  [ "$(grep -v '^#' "$D/ghostty/config" | tail -1)" = "config-file = ?\"$D/ghostty/local.conf\"" ]
  echo 'font-size = 20' > "$D/ghostty/local.conf"
  "$ROOT/x11/install.sh" --dest "$D" >/dev/null
  [ "$(cat "$D/ghostty/local.conf")" = 'font-size = 20' ]
}

@test "i3: la terminal lleva borde para distinguir la enfocada" {
  grep -q '^for_window \[class="com.mitchellh.ghostty"\] border pixel 2$' "$D/config"
}
