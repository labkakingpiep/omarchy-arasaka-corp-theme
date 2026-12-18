# Bloqueo de pantalla Arasaka (xsecurelock) para la sesión X11

Estado: propuesto, pendiente de aprobación (2026-12-18).

## Intención y por qué
El bloqueo actual es el diálogo de contraseña estándar de xscreensaver, que no combina con el
resto del escritorio. El usuario quiere que se vea como la pantalla de login del tema SDDM
`aspectZA27/sddm-arasaka-theme` (captura `screenshots/preview.png`): fondo negro, barra roja a la
izquierda, wordmark ARASAKA / CORPORATION, caja roja "SECURITY LOGIN", línea de barras, texto
vertical de versión y `アラサカ社` abajo a la derecha.

## Metas
- Bloquear con `xsecurelock` (ya empaquetado en Debian 13, sin compilar), con un fondo hecho a medida
  que reproduce la composición de la captura, en rojo/negro de `colors.toml`.
- El cuadro de contraseña de xsecurelock se tiñe (rojo sobre negro, fuente monoespaciada) y queda
  en la zona del formulario.
- Todo vive en `x11/`, se despliega con `x11/install.sh` y tiene tests bats como el resto del port.
- Atajos existentes (Super+Esc, Ctrl+Alt+l) y `xss-lock` (suspensión / `loginctl lock-session`)
  pasan a llamar al nuevo bloqueo.

## No metas
- No se copia código ni imágenes del repo SDDM (sin logos; todo se dibuja con ImageMagick).
- No se escribe un bloqueador propio ni un módulo de autenticación propio (riesgo de dejar la
  pantalla abierta).
- No se cambia el gestor de login (GDM) ni se instala SDDM.
- Fuera de alcance: cajas `UID_`/`KEY_` idénticas a la captura y `LOCAL_TIME` en vivo (el diálogo
  de xsecurelock puede mostrar fecha y hora por su cuenta).

## Anti-metas (sería un fallo aunque "funcione")
- Que el bloqueo falle abierto: si algo se rompe, la pantalla debe quedar bloqueada o ser
  recuperable desde una TTY, nunca desbloqueada sin contraseña.
- Que las pruebas bloqueen la pantalla real del usuario sin salida.

## Restricciones
- `sudo apt install xsecurelock` lo ejecuta el usuario.
- Pantalla actual DP-2 5120x1440 a 120 Hz; el fondo se genera al tamaño real (xrandr), no fijo.
- Con picom activo, xsecurelock cubre el compositor por su cuenta (no se desactiva picom).
- Fuentes: Noto Sans Mono para el texto; para el kanji, una fuente con japonés (p. ej. Droid Sans Fallback).

## Enfoques considerados
1. **xsecurelock + fondo propio (elegido por el usuario).** Fondo = PNG generado con ImageMagick,
   mostrado por un módulo `saver`; diálogo de xsecurelock tematizado por variables
   `XSECURELOCK_*`. Sin compilar, bloqueador robusto; fidelidad ~85 %.
2. `i3lock-color`: más control de anillo y hora en vivo, pero hay que compilarlo y el anillo no se
   parece a una caja de texto.
3. Bloqueador propio dibujando la captura exacta: máxima fidelidad, pero delicado en seguridad.

## Diseño
- `x11/bin/arasaka-lock-bg`: genera el PNG al tamaño de pantalla (barra roja de 16 px, wordmark,
  texto vertical, línea de barras, kanji, línea de sesión; composición alrededor del centro porque
  el diálogo de xsecurelock aparece centrado).
- `x11/bin/arasaka-lock-saver`: módulo saver de xsecurelock; dibuja el PNG en `$XSCREENSAVER_WINDOW`
  con `display -window`; si falta el PNG, cae a negro liso (nunca deja de bloquear).
- `x11/bin/arasaka-lock`: envoltorio que fija `XSECURELOCK_SAVER`, fuente, colores del diálogo,
  `XSECURELOCK_AUTH_TIMEOUT` largo (para que el diálogo no desaparezca a los 5 s) y ejecuta
  `xsecurelock`.
- `x11/i3/config`: `xss-lock ... -- arasaka-lock`; los dos atajos llaman a `arasaka-lock`.
- `x11/install.sh`: despliega los scripts y genera el fondo; el chequeo de dependencias añade
  `xsecurelock`.

## Decisiones mías (a corregir si no te cuadran)
- **xscreensaver se queda solo como salvapantallas** (logo animado a los 5 min) con su bloqueo
  desactivado (`lock: False` en `xshome/.xscreensaver`); así no vuelve a aparecer su diálogo.
- **Bloqueo por inactividad:** se conserva (bloquear ~5 min después de que empiece el saver) con un
  pequeño vigilante sobre `xscreensaver-command -watch` que lanza `arasaka-lock`.
- Las pruebas nunca bloquean la pantalla real: se hacen en un `Xephyr` y con un temporizador de
  seguridad que mata el bloqueo.
- Línea `OPERATOR:` en el fondo con el usuario actual; `LOCAL_TIME` se deja al diálogo.

## Lo que queda al implementador
Medidas exactas, espaciado de letras, nombres de variables de xsecurelock verificados contra su
página `man` instalada, texto de los mensajes del diálogo y el detalle del vigilante de inactividad.

## Cambios posteriores a la aprobación (pedidos por el usuario durante la implementación)

El diseño aprobado se ajustó así; manda esta sección sobre el texto de arriba donde haya diferencias:

- **Dos vistas en el bloqueo.** Bloqueada e inactiva, la pantalla muestra la animación ASCII del logo (`arasaka-saver`, tte). Al abrirse el cuadro de contraseña pasa al fondo de login `lock-bg.png`; con Escape (o por tiempo) vuelve la animación. `arasaka-lock-saver` alterna las vistas y `arasaka-authproto` le avisa con USR1/USR2.
- **Login tipo UID/KEY.** El fondo trae `UID` con el usuario escrito y subrayado, y `KEY` alineado con la línea de contraseña. El cuadro de xsecurelock no muestra fecha, teclado, usuario ni host, y `arasaka-authproto` vacía el texto "Password:" (reenvía todo lo demás byte a byte). No existe la línea `OPERATOR:` del diseño original.
- **El saver no usa `display -window` ni `Gtk.Plug`** (no pintan en la ventana de xsecurelock): `arasaka-lock-plug.py` reparenta una ventana GTK dentro de ella.
- **`arasaka-lock` desactiva xscreensaver** antes de bloquear: activo, retiene teclado y mouse y xsecurelock no puede agarrarlos (`loginctl lock-session` y bloqueo por inactividad).
- **Shift+Tab** pasa al panel siguiente solo cuando hay divisiones (`performable:`); no hay atajo al panel anterior.
