#!/usr/bin/env python3
"""Dibuja una imagen dentro de una ventana X ajena (la de xsecurelock).

Uso: arasaka-lock-plug.py <XID de la ventana> <imagen.png>

Se crea una ventana GTK sin decoración y se reparenta dentro de la ventana destino con el tamaño de esta
(Gtk.Plug no sirve: xsecurelock no negocia el tamaño por XEMBED y el Plug se queda en 1x1).
Si algo falla (sin GTK, imagen ilegible) se queda vivo con la ventana negra: el bloqueo sigue activo.
"""
import signal
import sys


def quedarse_negro(motivo):
    print("arasaka-lock-plug: %s; ventana negra" % motivo, file=sys.stderr)
    while True:
        signal.pause()


def main():
    if len(sys.argv) != 3:
        print("uso: arasaka-lock-plug.py <XID> <imagen.png>", file=sys.stderr)
        sys.exit(2)
    try:
        import gi
        gi.require_version("Gdk", "3.0")
        gi.require_version("GdkX11", "3.0")
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gdk, GdkX11, Gtk
        destino = GdkX11.X11Window.foreign_new_for_display(Gdk.Display.get_default(), int(sys.argv[1], 0))
        ancho, alto = destino.get_width(), destino.get_height()
        ventana = Gtk.Window(type=Gtk.WindowType.POPUP)
        ventana.set_default_size(ancho, alto)
        ventana.set_size_request(ancho, alto)
        ventana.override_background_color(Gtk.StateFlags.NORMAL, Gdk.RGBA(0, 0, 0, 1))
        imagen = Gtk.Image.new_from_file(sys.argv[2])
        imagen.set_halign(Gtk.Align.START)
        imagen.set_valign(Gtk.Align.START)
        ventana.add(imagen)
        ventana.realize()
        ventana.get_window().reparent(destino, 0, 0)
        ventana.show_all()
        ventana.get_window().move_resize(0, 0, ancho, alto)
    except Exception as e:  # noqa: BLE001 - cualquier fallo deja la ventana negra, nunca desbloquea
        quedarse_negro(str(e))
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    Gtk.main()


if __name__ == "__main__":
    main()
