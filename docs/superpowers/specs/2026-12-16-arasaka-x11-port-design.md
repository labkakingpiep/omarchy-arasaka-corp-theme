# Port del escritorio Arasaka Corp (Omarchy/Hyprland) a X11 (i3)

Fecha: 2026-12-16. Estado: pendiente de aprobación.

## Intención
El usuario quiere probar el escritorio del tema `arasaka-corp` del repo "tal como es", lo más idéntico posible a las capturas de `screenshots/`, pero en su sesión X11 (Debian 13, i3, monitor 3840x1080). No quiere su i3 personal repintado de rojo (intento anterior, rechazado). Todo es imprescindible: barra, cartas HUD, wallpaper/overlays, terminal, launcher, notificaciones, screensaver.

## Goals
- Reconstruir en X11 cada pieza visible: barra superior, 3 cartas HUD (Performance, Battery, Power profile), wallpaper, terminal con samurái y esquinas HUD, rofi, dunst, screensaver.
- Reutilizar tal cual los assets del repo (SVG/PNG) y la paleta de `colors.toml` / `ArasakaTheme.qml`.
- Sesión aislada "i3 Arasaka" en `~/.config/i3-arasaka/`; no tocar `~/.config/i3`, `~/.xscreensaver`, ni la config global de terminator/rofi.
- Datos reales en las cartas (CPU, RAM, swap, GPU, batería, perfil de energía), no maquetas.

## Non-goals / anti-goals
- No ejecutar `install.sh` del repo (es Hyprland/Wayland).
- No añadir personalizaciones del i3 personal (mod4, gaps propios, scripts, tray apps).
- Fracaso: que quede "parecido pero rojo". Si una pieza no puede ser fiel, se dice explícitamente cuál y por qué.

## Restricciones
- Quickshell/OmaWidgets (QML) y Ghostty-shader/Hyprland-shader son Wayland: no portables tal cual; se reconstruyen.
- Instalar paquetes requiere sudo: lo ejecuta el usuario (`! sudo apt install ...`).
- Sin Nerd Font instalada; sin polybar/eww/picom/kitty/ghostty.

## Enfoques considerados
- **A. eww + picom + terminal con imagen (elegido por el usuario).** Máxima fidelidad; eww se compila con cargo.
- B. polybar + conky: más rápido, menos fiel (descartado por el usuario).
- C. polybar + eww solo cartas: más mantenimiento, poca ganancia.
- Quickshell en X11: inviable.

## Diseño (A)
| Pieza del tema | Reconstrucción X11 |
|---|---|
| Barra superior (workspaces, iconos, clima, reloj, stats, bandeja) | eww window `dock` tipo barra arriba (reservando espacio con `:stacking`/`:reserve` struts), SCSS con paleta del repo, Nerd Font. Workspaces vía `i3-msg -t subscribe`. Estilo según `clean-workspace.png`. |
| Cartas Performance / Battery / Power profile | 3 ventanas eww a la izquierda, marco 0px `#14101F` borde `#FB3048`, `hud-corner.svg`, `hud-divider.svg`, `arasaka-crest.svg`, anillo de CPU, barras RAM/SWAP/GPU, selector de perfil (`powerprofilesctl`). Datos con scripts/`defpoll`. Mismas medidas que `SystemCard/BatteryCard/PowerCard.qml`. |
| Wallpaper + overlays (logo ARASAKA, DAEMON, circuitos) | `feh` con `00-arasaka-1920x1080.png` escalado/compuesto a 3840x1080 (a decidir en el plan: composición con ImageMagick para no recortar). |
| Terminal Ghostty (samurái 8% opacidad, esquinas HUD, estado netrunner) | Preferido: Ghostty si se puede instalar (su config del repo funciona igual). Fallback: kitty con `background_image`, opacidad y paleta del repo; esquinas HUD como ventana eww decorativa o aproximadas. |
| Shader CRT / glow | picom: transparencia y bordes. El glow CRT no es portable; aproximación opcional y se documenta como diferencia. |
| Launcher | rofi con `rofi-arasaka.rasi` (ya existe, ajustar a estilo HUD). |
| Notificaciones | dunst con la paleta del repo. |
| Screensaver | xscreensaver aislado con `screensaver.txt` del repo (tte), colores del tema. |
| Plymouth/SDDM | Fuera de este port salvo que el usuario lo pida (login es GDM). |

Instalación: `apt` (picom, kitty, cargo, libgtk-3-dev, libdbusmenu-gtk3-dev, libgtk-layer-shell no aplica a X11, imagemagick, playerctl, brightnessctl/powerprofiles según falten) + compilación de eww (`--no-default-features --features x11`) + JetBrainsMono Nerd Font a `~/.local/share/fonts`. Todo se arranca desde el config i3-arasaka con `exec`.

## A cargo del implementador
Medidas exactas de cada carta, lista de iconos de la barra, scripts de datos, composición del wallpaper 3840x1080, tamaño de fuente en el monitor.

## Diferencias esperadas (honestas)
- Shader CRT de Hyprland no idéntico.
- Sin animaciones QML nativas (anillos se animan por polling).
- Terminal sin shader si no hay Ghostty.
