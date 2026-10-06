#!/usr/bin/env python3
"""macOS-style screenshots for Hyprland.

  macshot.py full  [--clip]   Super+Ctrl+Shift+3      one file per monitor
  macshot.py area  [--clip]   Super+Ctrl+Shift+4      drag a region
  macshot.py window [--clip]                       start in window mode
  macshot.py menu             Super+Ctrl+Shift+5      picker (rofi)

Inside the area/window overlay:
  drag            select region
  Space           toggle window mode (camera); while dragging, move selection
  Alt (drag)      resize from center
  Ctrl            hold on release/click -> copy to clipboard instead of file
  Esc / right     cancel

The screen is frozen with grim before the overlay appears, so nothing is
focused or raised and the captured pixels are exactly what was on screen.
"""
import json
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk, GtkLayerShell  # noqa: E402

SAVE_DIR = os.path.expanduser(
    os.environ.get("MACSHOT_DIR")
    or os.path.join(
        subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip()
        or "~/Pictures",
        "Screenshots",
    )
)
SOUND = os.path.expanduser("~/.config/hypr/scripts/Sounds.sh")
MIN_DRAG = 4  # logical px; smaller drags count as a click


def hypr(*args):
    return json.loads(subprocess.run(["hyprctl", "-j", *args], capture_output=True, text=True).stdout)


class Monitor:
    def __init__(self, m):
        self.name = m["name"]
        self.scale = m["scale"]
        w, h = m["width"], m["height"]
        if m.get("transform", 0) % 2 == 1:
            w, h = h, w
        self.pw, self.ph = w, h
        self.x, self.y = m["x"], m["y"]
        self.w, self.h = round(w / self.scale), round(h / self.scale)
        self.focused = m.get("focused", False)
        self.workspaces = {m["activeWorkspace"]["id"]}
        sw = m.get("specialWorkspace", {}).get("id", 0)
        if sw:
            self.workspaces.add(sw)
        self.pixbuf = None

    def grab(self):
        out = subprocess.run(["grim", "-o", self.name, "-t", "ppm", "-"], capture_output=True, check=True).stdout
        loader = GdkPixbuf.PixbufLoader()
        loader.write(out)
        loader.close()
        self.pixbuf = loader.get_pixbuf()

    def rect(self):
        return (self.x, self.y, self.w, self.h)


def intersect(a, b):
    x1, y1 = max(a[0], b[0]), max(a[1], b[1])
    x2, y2 = min(a[0] + a[2], b[0] + b[2]), min(a[1] + a[3], b[1] + b[3])
    return (x1, y1, x2 - x1, y2 - y1) if x2 > x1 and y2 > y1 else None


def compose(monitors, rect):
    """Crop a global logical rect from the frozen monitor images at native res."""
    parts = [(m, intersect(m.rect(), rect)) for m in monitors]
    parts = [(m, r) for m, r in parts if r]
    if not parts:
        return None
    s = max(m.scale for m, _ in parts)
    out = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, max(1, round(rect[2] * s)), max(1, round(rect[3] * s)))
    out.fill(0x000000ff)
    for m, r in parts:
        dx, dy = round((r[0] - rect[0]) * s), round((r[1] - rect[1]) * s)
        dw = min(round(r[2] * s), out.get_width() - dx)
        dh = min(round(r[3] * s), out.get_height() - dy)
        if dw <= 0 or dh <= 0:
            continue
        k = s / m.scale
        # dest = src * k + offset, with both sides expressed in global logical coords
        m.pixbuf.scale(out, dx, dy, dw, dh, (m.x - rect[0]) * s, (m.y - rect[1]) * s,
                       k, k, GdkPixbuf.InterpType.BILINEAR)
    return out


def deliver(pixbufs, clip):
    if not pixbufs:
        return
    if clip:
        ok, data = pixbufs[0].save_to_bufferv("png", [], [])
        subprocess.run(["wl-copy", "--type", "image/png"], input=data)
        notify("Screenshot copied to clipboard", None)
    else:
        os.makedirs(SAVE_DIR, exist_ok=True)
        stamp = time.strftime("%Y-%m-%d at %H.%M.%S")
        path = None
        for i, pb in enumerate(pixbufs):
            suffix = f" ({i + 1})" if len(pixbufs) > 1 else ""
            path = os.path.join(SAVE_DIR, f"Screenshot {stamp}{suffix}.png")
            pb.savev(path, "png", [], [])
        notify("Screenshot saved", path)
    if os.access(SOUND, os.X_OK):
        subprocess.Popen([SOUND, "--screenshot"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def notify(title, path):
    args = ["notify-send", "-a", "macshot", "-h", "string:x-canonical-private-synchronous:macshot"]
    if path:
        args += ["-i", path, title, path]
    else:
        args += [title]
    subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class Overlay:
    def __init__(self, monitors, clients, window_mode, clip):
        self.monitors = monitors
        self.clients = clients
        self.window_mode = window_mode
        self.force_clip = clip
        self.ctrl = False
        self.alt = False
        self.pointer = None  # global logical
        self.start = None
        self.end = None
        self.moving_from = None
        self.result = None
        self.windows = []
        display = Gdk.Display.get_default()
        gdk_mons = [display.get_monitor(i) for i in range(display.get_n_monitors())]
        for m in monitors:
            gm = next((g for g in gdk_mons if (g.get_geometry().x, g.get_geometry().y) == (m.x, m.y)), None)
            self.windows.append(self._make_window(m, gm))

    def _make_window(self, mon, gdk_mon):
        win = Gtk.Window()
        GtkLayerShell.init_for_window(win)
        GtkLayerShell.set_namespace(win, "macshot")
        GtkLayerShell.set_layer(win, GtkLayerShell.Layer.OVERLAY)
        for edge in (GtkLayerShell.Edge.TOP, GtkLayerShell.Edge.BOTTOM, GtkLayerShell.Edge.LEFT, GtkLayerShell.Edge.RIGHT):
            GtkLayerShell.set_anchor(win, edge, True)
        GtkLayerShell.set_exclusive_zone(win, -1)
        GtkLayerShell.set_keyboard_mode(win, GtkLayerShell.KeyboardMode.EXCLUSIVE)
        if gdk_mon:
            GtkLayerShell.set_monitor(win, gdk_mon)
        area = Gtk.DrawingArea()
        area.set_events(Gdk.EventMask.POINTER_MOTION_MASK | Gdk.EventMask.BUTTON_PRESS_MASK
                        | Gdk.EventMask.BUTTON_RELEASE_MASK)
        area.connect("draw", self.on_draw, mon)
        area.connect("motion-notify-event", self.on_motion, mon)
        area.connect("button-press-event", self.on_press, mon)
        area.connect("button-release-event", self.on_release, mon)
        win.add(area)
        win.connect("key-press-event", self.on_key, True)
        win.connect("key-release-event", self.on_key, False)
        win.connect("realize", self.on_realize)
        win.show_all()
        return win

    def on_realize(self, win):
        self.set_cursor(win)

    def set_cursor(self, win):
        gw = win.get_window()
        if gw:
            gw.set_cursor(Gdk.Cursor.new_from_name(win.get_display(), "pointer" if self.window_mode else "crosshair"))

    def redraw(self):
        for w in self.windows:
            w.queue_draw()

    # geometry -------------------------------------------------------------
    def selection(self):
        if not (self.start and self.end):
            return None
        (x1, y1), (x2, y2) = self.start, self.end
        if self.alt:
            dx, dy = abs(x2 - x1), abs(y2 - y1)
            return (x1 - dx, y1 - dy, 2 * dx, 2 * dy)
        return (min(x1, x2), min(y1, y2), abs(x2 - x1), abs(y2 - y1))

    def window_under_pointer(self):
        if not self.pointer:
            return None
        px, py = self.pointer
        for c in self.clients:
            x, y = c["at"]
            w, h = c["size"]
            if x <= px < x + w and y <= py < y + h:
                return (x, y, w, h)
        return None

    # events ---------------------------------------------------------------
    def _update_mods(self, state):
        self.ctrl = bool(state & Gdk.ModifierType.CONTROL_MASK)
        self.alt = bool(state & Gdk.ModifierType.MOD1_MASK)

    def on_motion(self, area, ev, mon):
        self._update_mods(ev.state)
        self.pointer = (mon.x + ev.x, mon.y + ev.y)
        if self.moving_from and self.start:
            dx, dy = self.pointer[0] - self.moving_from[0], self.pointer[1] - self.moving_from[1]
            self.start = (self.start[0] + dx, self.start[1] + dy)
            self.end = (self.end[0] + dx, self.end[1] + dy)
            self.moving_from = self.pointer
        elif self.start:
            self.end = self.pointer
        self.redraw()
        return True

    def on_press(self, area, ev, mon):
        self._update_mods(ev.state)
        if ev.button == 3:
            self.finish(None)
            return True
        if ev.button != 1:
            return True
        self.pointer = (mon.x + ev.x, mon.y + ev.y)
        if self.window_mode:
            self.finish(self.window_under_pointer())
        else:
            self.start = self.end = self.pointer
        return True

    def on_release(self, area, ev, mon):
        self._update_mods(ev.state)
        if ev.button != 1 or self.window_mode or not self.start:
            return True
        self.end = (mon.x + ev.x, mon.y + ev.y) if not self.moving_from else self.end
        sel = self.selection()
        if sel and sel[2] >= MIN_DRAG and sel[3] >= MIN_DRAG:
            self.finish(tuple(round(v) for v in sel))
        else:
            self.start = self.end = None
            self.redraw()
        return True

    def on_key(self, win, ev, pressed):
        name = Gdk.keyval_name(ev.keyval) or ""
        if name.startswith("Control"):
            self.ctrl = pressed
        elif name.startswith("Alt"):
            self.alt = pressed
        elif pressed and name == "Escape":
            self.finish(None)
        elif name == "space":
            if self.start:  # dragging: hold space to move the selection
                self.moving_from = self.pointer if pressed else None
            elif pressed:
                self.window_mode = not self.window_mode
                for w in self.windows:
                    self.set_cursor(w)
        self.redraw()
        return True

    def finish(self, rect):
        self.result = (rect, self.ctrl or self.force_clip)
        for w in self.windows:
            w.hide()
        Gtk.main_quit()

    # drawing --------------------------------------------------------------
    def on_draw(self, area, cr, mon):
        cr.save()
        cr.scale(1 / mon.scale, 1 / mon.scale)
        Gdk.cairo_set_source_pixbuf(cr, mon.pixbuf, 0, 0)
        cr.paint()
        cr.restore()

        if self.window_mode:
            hl = self.window_under_pointer()
            if hl:
                cr.set_source_rgba(0.35, 0.55, 1.0, 0.35)
                cr.rectangle(hl[0] - mon.x, hl[1] - mon.y, hl[2], hl[3])
                cr.fill()
            return

        sel = self.selection()
        if sel:
            x, y, w, h = sel[0] - mon.x, sel[1] - mon.y, sel[2], sel[3]
            cr.set_source_rgba(0.5, 0.5, 0.5, 0.3)
            cr.rectangle(x, y, w, h)
            cr.fill_preserve()
            cr.set_source_rgba(1, 1, 1, 0.8)
            cr.set_line_width(1)
            cr.stroke()
        if self.pointer:
            px, py = self.pointer[0] - mon.x, self.pointer[1] - mon.y
            label = f"{round(sel[2])}  {round(sel[3])}" if sel else f"{round(self.pointer[0])}  {round(self.pointer[1])}"
            cr.select_font_face("monospace")
            cr.set_font_size(11)
            cr.move_to(px + 14, py + 22)
            cr.text_path(label)
            cr.set_source_rgba(0, 0, 0, 0.8)
            cr.set_line_width(3)
            cr.stroke_preserve()
            cr.set_source_rgb(1, 1, 1)
            cr.fill()


def load_state():
    monitors = [Monitor(m) for m in hypr("monitors") if not m.get("disabled")]
    with ThreadPoolExecutor() as ex:
        list(ex.map(Monitor.grab, monitors))
    visible = set().union(*(m.workspaces for m in monitors))
    clients = [c for c in hypr("clients")
               if c.get("mapped") and not c.get("hidden") and c["workspace"]["id"] in visible]
    # topmost first: fullscreen, pinned, floating, then most recently focused
    clients.sort(key=lambda c: (not c.get("fullscreen"), not c.get("pinned"), not c.get("floating"),
                                c.get("focusHistoryID", 99)))
    return monitors, clients


def run_overlay(window_mode, clip):
    monitors, clients = load_state()
    ov = Overlay(monitors, clients, window_mode, clip)
    Gtk.main()
    rect, clip = ov.result or (None, False)
    if rect:
        pb = compose(monitors, rect)
        deliver([pb] if pb else [], clip)


def run_full(clip):
    monitors, _ = load_state()
    if clip:
        mon = next((m for m in monitors if m.focused), monitors[0])
        deliver([mon.pixbuf], True)
    else:
        deliver([m.pixbuf for m in monitors], False)


def run_menu():
    options = {
        "Capture Entire Screen": ["full"],
        "Capture Selected Window": ["window"],
        "Capture Selected Portion": ["area"],
        "Copy Entire Screen": ["full", "--clip"],
        "Copy Selected Window": ["window", "--clip"],
        "Copy Selected Portion": ["area", "--clip"],
        "Entire Screen in 5s": ["full", "--delay", "5"],
        "Entire Screen in 10s": ["full", "--delay", "10"],
        "Open Screenshots Folder": None,
    }
    choice = subprocess.run(["rofi", "-dmenu", "-i", "-p", "Screenshot"], input="\n".join(options),
                            capture_output=True, text=True).stdout.strip()
    if choice not in options:
        return
    if options[choice] is None:
        os.makedirs(SAVE_DIR, exist_ok=True)
        subprocess.Popen(["xdg-open", SAVE_DIR])
        return
    time.sleep(0.2)  # let rofi disappear from the frame
    main(options[choice])


def main(argv):
    mode = argv[0] if argv else "area"
    clip = "--clip" in argv
    if "--delay" in argv:
        time.sleep(float(argv[argv.index("--delay") + 1]))
    if mode == "full":
        run_full(clip)
    elif mode in ("area", "window"):
        run_overlay(mode == "window", clip)
    elif mode == "menu":
        run_menu()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
