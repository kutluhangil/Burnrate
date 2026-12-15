"""The panel as a tray drop-down, like the macOS menu bar panel, where the compositor allows it.

A Wayland client cannot place its own windows. Compositors with the layer-shell protocol (KDE Plasma,
wlroots ones such as Sway and Hyprland) let a surface be pinned to an edge of a chosen output: the
panel then opens in the tray's corner of the screen that was clicked, under (or above) the icon, with
no title bar, and closes when it loses focus. GNOME has no layer shell, X11 has no Wayland: there the
panel stays a normal window.

gtk4-layer-shell has to be loaded before libwayland-client, which GTK pulls in on import, and a Python
program cannot link it first. `ensure_preloaded()` therefore starts the process again with the library
in LD_PRELOAD, before anything imports GTK; `forget_preload()` takes it out of the environment once
GTK is up, so burnrate-core, agy and docker do not inherit it.

Nothing here imports GTK at module level: `placement` is plain arithmetic and tested without it."""

from __future__ import annotations

import ctypes.util
import os
import sys

LIBRARY = "libgtk4-layer-shell.so.0"
_MARK = "BURNRATE_LAYER_SHELL"      # set in the restarted process; holds the LD_PRELOAD it started with
_OFF = "BURNRATE_NO_POPUP"          # set to 1 to keep the normal window
GAP = 6                             # between the panel and the screen edge (or the system panel)


def ensure_preloaded() -> None:
    """Restarts the process once with gtk4-layer-shell preloaded, on Wayland when it is installed."""
    if _MARK in os.environ or os.environ.get(_OFF) == "1" or not os.environ.get("WAYLAND_DISPLAY"):
        return
    if not os.environ.get("GDK_BACKEND", "wayland").startswith("wayland"):
        return
    if ctypes.util.find_library("gtk4-layer-shell") is None:
        return
    env = dict(os.environ)
    env[_MARK] = env.get("LD_PRELOAD", "")
    env["LD_PRELOAD"] = " ".join(p for p in (LIBRARY, env[_MARK]) if p)
    try:
        os.execve(sys.executable, sys.orig_argv, env)
    except OSError:
        pass  # keep running as is: the panel stays a normal window


def forget_preload() -> None:
    """GTK is loaded: give child processes the LD_PRELOAD the app was started with."""
    if _MARK not in os.environ:
        return
    previous = os.environ.pop(_MARK)
    if previous:
        os.environ["LD_PRELOAD"] = previous
    else:
        os.environ.pop("LD_PRELOAD", None)


def supported() -> bool:
    """True when the panel can be a layer surface: library loaded first and the compositor has it."""
    try:
        import gi
        gi.require_version("Gtk4LayerShell", "1.0")
        from gi.repository import Gtk4LayerShell
    except (ImportError, ValueError):
        return False
    return bool(Gtk4LayerShell.is_supported())


def placement(monitor: tuple[int, int, int, int], click: tuple[int, int] | None,
              size: tuple[int, int]) -> tuple[bool, int, int]:
    """Where the panel goes on `monitor` (x, y, width, height): (at the top edge?, left margin, height).

    The click is the tray icon's position in global coordinates, as the tray host sends it. The panel
    opens at the edge nearer to it (the system panel's edge) and is centred on it horizontally, kept
    inside the screen. Without a click it goes to the top right corner."""
    mx, my, mw, mh = monitor
    width, height = size
    height = max(200, min(height, mh - 2 * GAP - 90))  # leave room for a system panel
    if click is None:
        return True, max(GAP, mw - width - GAP), height
    x, y = click
    top = y - my < mh / 2
    left = round(x - mx - width / 2)
    return top, max(GAP, min(left, mw - width - GAP)), height


def monitor_at(display, click: tuple[int, int] | None):
    """The monitor holding the click, or None."""
    if click is None:
        return None
    monitors = display.get_monitors()
    for i in range(monitors.get_n_items()):
        m = monitors.get_item(i)
        g = m.get_geometry()
        if g.x <= click[0] < g.x + g.width and g.y <= click[1] < g.y + g.height:
            return m
    return None


def init(window) -> None:
    """Makes a not yet realized window a layer surface: no title bar, keyboard focus on demand."""
    from gi.repository import Gtk4LayerShell as Layer
    Layer.init_for_window(window)
    Layer.set_namespace(window, "burnrate")
    Layer.set_layer(window, Layer.Layer.TOP)
    Layer.set_keyboard_mode(window, Layer.KeyboardMode.ON_DEMAND)
    Layer.set_exclusive_zone(window, 0)  # sit beside the system panels, never push them


def place(window, click: tuple[int, int] | None, size: tuple[int, int]) -> None:
    """Pins the panel to the clicked screen's tray corner, under or above the icon. Without a usable
    click (the Open item of the tray menu, a second launch) the compositor picks the output and the
    panel goes to its top right corner."""
    from gi.repository import Gtk4LayerShell as Layer
    display = window.get_display()
    monitor = monitor_at(display, click)
    Layer.set_monitor(window, monitor)
    if monitor is None:
        top, height = True, placement(_smallest(display), None, size)[2]
    else:
        g = monitor.get_geometry()
        top, left, height = placement((g.x, g.y, g.width, g.height), click, size)
    window.set_default_size(size[0], height)
    Layer.set_anchor(window, Layer.Edge.TOP, top)
    Layer.set_anchor(window, Layer.Edge.BOTTOM, not top)
    Layer.set_anchor(window, Layer.Edge.LEFT, monitor is not None)
    Layer.set_anchor(window, Layer.Edge.RIGHT, monitor is None)
    Layer.set_margin(window, Layer.Edge.TOP if top else Layer.Edge.BOTTOM, GAP)
    if monitor is None:
        Layer.set_margin(window, Layer.Edge.RIGHT, GAP)
    else:
        Layer.set_margin(window, Layer.Edge.LEFT, left)


def _smallest(display) -> tuple[int, int, int, int]:
    """The smallest screen, so that a panel placed without a click fits on whichever is chosen."""
    monitors = display.get_monitors()
    sizes = [monitors.get_item(i).get_geometry() for i in range(monitors.get_n_items())]
    if not sizes:
        return 0, 0, 1920, 1080
    g = min(sizes, key=lambda g: g.height)
    return 0, 0, g.width, g.height
