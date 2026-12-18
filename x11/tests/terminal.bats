#!/usr/bin/env bats
ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

setup() { export ARASAKA_LOCK_SIZE=640x180; D="$BATS_TEST_TMPDIR/d"; "$ROOT/x11/install.sh" --dest "$D" >/dev/null; }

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
