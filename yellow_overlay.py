#!/usr/bin/env python3
"""
yellow_overlay.py - A click-through yellow tint overlay for Wayland compositors
that support the wlr-layer-shell protocol (COSMIC's compositor does).

Install dependencies (Pop!_OS / Debian-based):
    sudo apt install python3-gi gir1.2-gtk-3.0 gir1.2-gtklayershell-0.1

Usage:
    python3 yellow_overlay.py            # default opacity 0.25
    python3 yellow_overlay.py 0.4        # stronger tint (0.0 - 1.0)
"""
import sys
import gi

gi.require_version("Gtk", "3.0")
try:
    gi.require_version("GtkLayerShell", "0.1")
except ValueError:
    gi.require_version("GtkLayerShell", "1.0")

from gi.repository import Gtk, GtkLayerShell, Gdk
import cairo


def draw(widget, cr, opacity):
    cr.set_operator(cairo.OPERATOR_SOURCE)
    cr.set_source_rgba(1.0, 0.75, 0.0, opacity)  # warm yellow
    cr.paint()
    return False


def make_click_through(widget, *_args):
    win = widget.get_window()
    if win is None:
        return False
    # A truly empty cairo.Region (no rectangles at all) means "no clickable
    # area anywhere" -> every click/hover event passes through to whatever
    # is underneath. Re-applied on every resize because layer-shell resizes
    # the window (to fill the screen) *after* it's first realized, which
    # would otherwise wipe out the shape we set too early.
    empty_region = cairo.Region()
    win.input_shape_combine_region(empty_region, 0, 0)
    return False


def main():
    opacity = float(sys.argv[1]) if len(sys.argv) > 1 else 0.25
    opacity = max(0.0, min(1.0, opacity))

    win = Gtk.Window()
    GtkLayerShell.init_for_window(win)
    GtkLayerShell.set_layer(win, GtkLayerShell.Layer.OVERLAY)
    GtkLayerShell.set_exclusive_zone(win, -1)
    for edge in (GtkLayerShell.Edge.TOP, GtkLayerShell.Edge.BOTTOM,
                 GtkLayerShell.Edge.LEFT, GtkLayerShell.Edge.RIGHT):
        GtkLayerShell.set_anchor(win, edge, True)

    win.set_app_paintable(True)
    screen = win.get_screen()
    visual = screen.get_rgba_visual()
    if visual is not None:
        win.set_visual(visual)

    win.connect("draw", draw, opacity)
    win.connect("realize", make_click_through)
    win.connect("configure-event", make_click_through)
    win.show_all()

    try:
        Gtk.main()
    except KeyboardInterrupt:
        Gtk.main_quit()


if __name__ == "__main__":
    main()
