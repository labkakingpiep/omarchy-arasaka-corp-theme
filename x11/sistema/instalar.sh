#!/bin/bash
# Uso: sudo bash instalar.sh            instala
#      sudo bash instalar.sh --quitar   deshace
# Solo para portátiles con GDM sobre Xorg que se usan con monitor externo; install.sh nunca lo ejecuta.
set -e
cd "$(dirname "$(readlink -f "$0")")"
[ "$(id -u)" = 0 ] || { echo "Ejecutar con sudo"; exit 1; }
if [ "$1" = --quitar ]; then
  systemctl disable --now arasaka-tapa-login.service || true
  rm -f /etc/systemd/system/arasaka-tapa-login.service /usr/local/bin/arasaka-tapa-login \
        /usr/local/bin/arasaka-login-pantalla /usr/share/gdm/greeter/autostart/arasaka-login.desktop
  systemctl daemon-reload
  echo "Quitado."; exit 0
fi
GDM=/usr/share/gdm/greeter/autostart
[ -d "$GDM" ] || { echo "No existe $GDM: esto es solo para GDM. No se instaló nada."; exit 1; }
compgen -G '/sys/class/power_supply/BAT*' >/dev/null || { echo "Este equipo no tiene batería: esto es solo para portátiles. No se instaló nada."; exit 1; }
install -m 755 arasaka-login-pantalla arasaka-tapa-login /usr/local/bin/
install -m 644 arasaka-login.desktop "$GDM/"
install -m 644 arasaka-tapa-login.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable arasaka-tapa-login.service
systemctl restart arasaka-tapa-login.service
sleep 1
systemctl is-active arasaka-tapa-login.service
echo "Instalado."
