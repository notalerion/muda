# SPDX-License-Identifier: GPL-3.0-or-later
"""The title row of Windows Terminal in kitty: tabs, +, the arrow and the caption buttons.

kitty loads this as a global watcher (documented). It is asleep unless the theme in use says
`tab_bar_style custom`, which only our windows themes do. Everything it replaces is private to
kitty, so each step is tried first: when anything is missing or fails, kitty's own tab bar
stays, and the window keeps the title bar of the desktop, because only a window whose row
could be drawn asks Hyprland to leave that bar out (tag muda-own-frame).
"""
import json
import os
import socket
import subprocess
from functools import lru_cache, wraps

from kitty import tab_bar as tb
from kitty import tabs as tabs_module
from kitty.borders import Border, BorderColor
from kitty.fast_data_types import add_timer, get_boss, get_options, pt_to_px, remove_timer, set_tab_bar_render_data, truncate_point_for_length, viewport_for_window, wcswidth
from kitty.types import WindowGeometry
from kitty.utils import color_as_int, log_error

SHELLS = {"zsh", "bash", "fish", "sh", "dash", "nu", "pwsh"}
HERE = os.path.dirname(os.path.abspath(__file__))
rows = {}       # os window id -> Row


def active():
    return get_options().tab_bar_style == "custom"


def blend(a, b, part):
    return sum(round(((a >> s) & 255) * (1 - part) + ((b >> s) & 255) * part) << s for s in (16, 8, 0))


def tell_hyprland(code):
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not sig:
        return
    xdg = os.environ.get("XDG_RUNTIME_DIR", "")
    sock_path = f"{xdg}/hypr/{sig}/.socket.sock" if xdg else ""
    if sock_path and os.path.exists(sock_path):
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(0.5)
                s.connect(sock_path)
                s.sendall(f"eval {code}".encode("utf-8"))
                s.recv(4096)
            return
        except OSError:
            pass
    subprocess.Popen(["hyprctl", "eval", code], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def own_frame(on, height=0):
    """The plugin lights the caption buttons, because kitty is not told of a pointer that only passes"""
    tell_hyprland(f"local bars = hl.plugin and hl.plugin.hyprbars; for _, w in ipairs(hl.get_windows()) do if w.pid == {os.getpid()} then "
                  f"hl.dispatch(hl.dsp.window.tag({{ tag = '{'+' if on else '-'}muda-own-frame', window = w }})) "
                  f"if bars and bars.set_own_buttons then bars.set_own_buttons(w, {height if on else 0:.2f}) end end end")


def is_maximized(width, height):
    """kitty is told it is maximized all the time, so Hyprland is asked. Of several windows the one of this shape"""
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(0.5)
            s.connect(f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket.sock")
            s.sendall(b"j/clients")
            text = b"".join(iter(lambda: s.recv(65536), b""))
        mine = [w for w in json.loads(text) if w["pid"] == os.getpid() and w["size"][1] > 0]
        return min(mine, key=lambda w: abs(w["size"][0] / w["size"][1] - width / height))["fullscreen"] == 1
    except (OSError, KeyError, ValueError):
        return False


class Row:
    """Where everything stands in one window, in pixels, and what is pressed."""

    def __init__(self, os_window_id):
        self.id = os_window_id
        self.over = None
        self.down = None
        self.parts = {}         # name -> (left, right)
        self.tabs = []          # (tab id, left, right)
        self.broken = False
        self.filled = False
        self.asked = None
        self.size = None
        self._paint_key = None
        self._paint_rects = ()

    def px(self, n):
        return max(1, round(pt_to_px(n * 0.75, self.id)))

    def ask_maximized(self, timer_id):
        self.asked = None
        manager = get_boss().os_window_map.get(self.id)
        filled = is_maximized(*self.size)
        if manager is not None and filled != self.filled:
            self.filled = filled
            redraw(manager)

    def points(self):
        """Height without the scale of the screen"""
        return getattr(self, "height", 0) * 100 / pt_to_px(75, self.id)

    def layout(self, bar):
        central, region, vw, vh, cw, ch = viewport_for_window(self.id)
        self.width, self.height, self.cw, self.ch = vw, central.top, cw, ch
        if self.size != (vw, vh):
            self.size = (vw, vh)
            if self.asked is not None:
                remove_timer(self.asked)
            self.asked = add_timer(self.ask_maximized, 0.15, False)
        px = self.px
        count = max(1, len(bar.last_laid_out_tabs))
        button = px(46)
        self.parts = {"close": (vw - button, vw), "maximize": (vw - 2 * button, vw - button), "minimize": (vw - 3 * button, vw - 2 * button)}
        left = px(8)
        room = vw - 3 * button - left - px(32 + 32 + 40)     # +, arrow and a place to grab the window
        self.columns = max(4, min(px(220) // cw, room // cw // count))
        self.tabs = []
        for i, t in enumerate(bar.last_laid_out_tabs):
            self.tabs.append((t.tab_id, left + i * self.columns * cw, left + (i + 1) * self.columns * cw))
        end = left + count * self.columns * cw
        self.parts["new"] = (end + px(4), end + px(36))
        self.parts["menu"] = (end + px(37), end + px(61))
        self.left, self.end = left, end
        self.top = region.top
        s = bar.screen
        if s.columns != count * self.columns or s.lines != 1:
            s.resize(1, count * self.columns)
            s.reset_mode(tb.DECAWM)
        bar.cell_width, bar.cell_height = cw, ch
        bar.window_geometry = g = WindowGeometry(left, region.top, end, region.top + ch, s.columns, 1)
        bar.laid_out_once = True
        bar._last_viewport = (central, region, vw, vh)
        set_tab_bar_render_data(self.id, s, *g[:4])

    def hit(self, x):
        for name, (a, b) in self.parts.items():
            if a <= x < b:
                return name
        for tab_id, a, b in self.tabs:
            if a <= x < b:
                return ("cross" if x >= b - 3 * self.cw else "tab", tab_id)
        return None

    # --- Painting. kitty draws rectangles of any colour here, so everything is made of them ---
    def paint(self, bar):
        o = get_options()
        bg = color_as_int(o.tab_bar_background or o.background)
        sheet = color_as_int(o.active_tab_background)
        ink = color_as_int(o.active_tab_foreground)
        shown = {t.tab_id: t for t in bar.last_laid_out_tabs}
        key = (self.width, self.height, bg, sheet, ink,
               tuple((tid, a, b, shown[tid].is_active) for tid, a, b in self.tabs),
               self.over, self.down, self.filled)
        if key == self._paint_key:
            bar.blank_rects = self._paint_rects
            return
        px, out = self.px, []

        def rect(l, t, r, b, c):
            if r > l and b > t:
                out.append(Border(int(l), int(t), int(r), int(b), (c << 8) | BorderColor.window_bg))

        def tone(name, base):
            if self.over != name:
                return base
            return blend(base, ink, 0.04 if self.down == name else 0.07)

        def line(points, colour, back, x, y):
            """Strokes one pixel wide with soft edges, inside a square of px(10)"""
            for i, j, part in stroke_mask(points, px(10), px(1)):
                rect(x + i, y + j, x + i + 1, y + j + 1, blend(back, colour, part))

        rect(0, 0, self.width, self.height, bg)
        radius = px(8)
        arc = corner_arc(radius)
        top = px(8)
        for n, (tab_id, a, b) in enumerate(self.tabs):
            on = shown[tab_id].is_active
            over = isinstance(self.over, tuple) and self.over[1] == tab_id
            if not (on or over):
                following = self.tabs[n + 1][0] if n + 1 < len(self.tabs) else None
                if following and not shown[following].is_active:
                    rect(b - 1, top + px(7), b, self.height - px(7), blend(bg, ink, 0.2))
                continue
            c = sheet if on else blend(bg, ink, 0.06)
            rect(a, top + radius, b, self.height, c)
            for y, whole, frac in arc:
                rect(a + whole, top + y, b - whole, top + y + 1, c)
                edge = blend(bg, c, frac)
                rect(a + whole - 1, top + y, a + whole, top + y + 1, edge)
                rect(b - whole, top + y, b - whole + 1, top + y + 1, edge)
            if on:      # the feet that run out into the bar
                foot = px(4)
                for y, w in foot_arc(foot):
                    rect(a - w, self.height - foot + y, a, self.height - foot + y + 1, c)
                    rect(b, self.height - foot + y, b + w, self.height - foot + y + 1, c)

        middle = top + (self.height - top) // 2
        half = px(10) // 2
        for name in ("new", "menu"):
            a, b = self.parts[name]
            back = tone(name, bg)
            if back != bg:
                rect(a, middle - px(12), b, middle + px(12), back)
            shape = ((0.5, 0, 0.5, 1), (0, 0.5, 1, 0.5)) if name == "new" else ((0, 0.28, 0.5, 0.78), (0.5, 0.78, 1, 0.28))
            line(shape, ink, back, (a + b) // 2 - half, middle - half)
        for name in ("minimize", "maximize", "close"):
            a, b = self.parts[name]
            colour = ink
            x, y, size, w = (a + b) // 2 - half, self.height // 2 - half, px(10), px(1)
            if name == "minimize":
                rect(x, y + size // 2, x + size, y + size // 2 + w, colour)
            elif name == "maximize" and self.filled:
                step = px(2)
                rect(x + step, y, x + size, y + w, colour)
                rect(x + size - w, y, x + size, y + size - step, colour)
                rect(x, y + step, x + size - step, y + step + w, colour)
                rect(x, y + size - w, x + size - step, y + size, colour)
                rect(x, y + step, x + w, y + size, colour)
                rect(x + size - step - w, y + step, x + size - step, y + size, colour)
            elif name == "maximize":
                rect(x, y, x + size, y + w, colour)
                rect(x, y + size - w, x + size, y + size, colour)
                rect(x, y, x + w, y + size, colour)
                rect(x + size - w, y, x + size, y + size, colour)
            else:
                line(((0, 0, 1, 1), (0, 1, 1, 0)), colour, bg, x, y)
        self._paint_key = key
        self._paint_rects = bar.blank_rects = tuple(out)

    def write(self, bar):
        """The names and crosses: ordinary letters in the one line of the bar"""
        o = get_options()
        s = bar.screen
        bg = color_as_int(o.tab_bar_background or o.background)
        ink = color_as_int(o.active_tab_foreground)
        s.cursor.x = 0
        s.erase_in_line(2, False)
        extents = []
        for i, t in enumerate(bar.last_laid_out_tabs):
            start = i * self.columns
            over = isinstance(self.over, tuple) and self.over[1] == t.tab_id
            back = color_as_int(o.active_tab_background) if t.is_active else blend(bg, ink, 0.06) if over else bg
            fore = ink if t.is_active else color_as_int(o.inactive_tab_foreground)
            s.cursor.bold = s.cursor.italic = False
            s.cursor.x = start
            s.cursor.bg, s.cursor.fg = tb.as_rgb(back), tb.as_rgb(fore)
            room = max(0, self.columns - 5)
            text = name_of(t)
            sign = text == "PowerShell" and self.columns >= 12
            room -= 3 if sign else 0
            if wcswidth(text) > room:
                text = text[:truncate_point_for_length(text, max(0, room - 1))] + "…"
            s.draw(" " * self.columns)
            s.cursor.x = min(start + 1, start + self.columns - 1)
            if sign:        # kitty brings the Nerd Font signs itself
                s.cursor.fg = tb.as_rgb(0x2D7DD2)
                s.draw("\U000f0a0a  ")      # with room after it kitty draws it larger
                s.cursor.x = start + 4
                s.cursor.fg = tb.as_rgb(fore)
            s.draw(text)
            if self.columns >= 8 and (t.is_active or over):
                s.cursor.x = start + self.columns - 2
                if self.over == ("cross", t.tab_id):
                    s.cursor.fg = tb.as_rgb(ink)
                s.draw("✕")
            s.cursor.bg = s.cursor.fg = 0
            extents.append(tb.TabExtent(tab_id=t.tab_id, x=tb.CellRange(start, start + self.columns)))
        bar.tab_extents = extents


@lru_cache(maxsize=32)
def stroke_mask(points, size, w):
    out = []
    for j in range(size + 1):
        for i in range(size + 1):
            near = min(distance(i, j, *(v * size for v in p)) for p in points)
            part = max(0.0, min(1.0, 0.5 + w / 2 * 1.05 - near))
            if part > 0.03:
                out.append((i, j, part))
    return tuple(out)


@lru_cache(maxsize=16)
def corner_arc(radius):
    out = []
    for y in range(radius):
        dx = radius - (radius ** 2 - (radius - y - 0.5) ** 2) ** 0.5
        whole = int(dx) + 1
        out.append((y, whole, whole - dx))
    return tuple(out)


@lru_cache(maxsize=8)
def foot_arc(foot):
    return tuple((y, round(foot - (foot ** 2 - (y + 0.5) ** 2) ** 0.5)) for y in range(foot))


def distance(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / (vx * vx + vy * vy)))
    return ((px - ax - t * vx) ** 2 + (py - ay - t * vy) ** 2) ** 0.5


def name_of(t):
    """Windows Terminal shows the profile until a program sets a title"""
    try:
        exe = tb.TabAccessor(t.tab_id).active_exe
    except Exception:
        exe = ""
    if os.path.basename(exe).lstrip("-") in SHELLS and not t.title.startswith(("Administrator", "root")):
        return "PowerShell"
    return t.title.replace("\n", " ")


def row_of(bar):
    r = rows.get(bar.os_window_id)
    if r is None:
        r = rows[bar.os_window_id] = Row(bar.os_window_id)
    return r


def give_up(row, error):
    import traceback
    log_error("muda: the Windows title row could not be drawn, kitty's own stays: " + "".join(traceback.format_exception(error)))
    row.broken = True
    own_frame(False)


def redraw(manager):
    manager.mark_tab_bar_dirty()
    row = rows[manager.os_window_id]
    row.paint(manager.tab_bar)
    if manager.active_tab is not None:
        manager.active_tab.relayout_borders()


def dim(manager, row):
    """A release beside the row never arrives here"""
    if rows.get(row.id) is row:
        row.over = None
        redraw(manager)


def press(manager, row, what):
    """A click that began and ended on the same thing"""
    boss = get_boss()
    if what == "close":
        boss.close_os_window()
    elif what == "maximize":
        tell_hyprland("hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))")
    elif what == "minimize":
        tell_hyprland("require('hyprland.minimize').minimize()")
    elif what == "new":
        boss.combine("launch --type=tab --cwd=current --env MUDA_NO_AUTO_FETCH=1")
    elif what == "menu":
        open_menu(boss)
    elif isinstance(what, tuple) and what[0] == "cross":
        tab = manager.tab_for_id(what[1])
        if tab is not None:
            boss.close_tab(tab)


ACTIONS = {
    "tab": "launch --type=tab --cwd=current --env MUDA_NO_AUTO_FETCH=1",
    "split": "launch --location=split --cwd=current --env MUDA_NO_AUTO_FETCH=1 --env MUDA_KITTY_SPLIT=1",
    "window": "new_os_window_with_cwd",
    "find": "show_scrollback",
    "settings": """launch --type=background hyprctl eval 'hl.dispatch(hl.dsp.event("muda-shell>>settings>>terminal"))'""",
}


def open_menu(boss):
    """windows_menu.qml shows the list at the pointer and writes the choice"""
    script = os.path.join(HERE, "windows_menu.qml")
    try:
        p = subprocess.Popen(["qs", "--no-detailed-logs", "-p", script], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    except OSError:
        return boss.combine(ACTIONS["tab"])

    def look(timer_id=None):
        if p.poll() is None:
            add_timer(look, 0.05, False)
            return
        for line in p.stdout.read().splitlines():
            if "choice:" in line:
                action = ACTIONS.get(line.split("choice:")[1].strip())
                if action:
                    boss.combine(action)
    add_timer(look, 0.1, False)


def install():
    from time import monotonic

    Bar, Manager = tb.TabBar, tabs_module.TabManager
    old_layout, old_update, old_rects, old_at = Bar.layout, Bar.update, Bar.update_blank_rects, Bar.tab_id_at
    old_mouse = Manager.handle_tab_bar_mouse

    def mine(bar):
        return active() and not row_of(bar).broken

    @wraps(old_layout)
    def layout(self):
        if mine(self):
            try:
                row = row_of(self)
                row.layout(self)
                return row.paint(self)
            except Exception as e:
                give_up(row_of(self), e)
        return old_layout(self)

    @wraps(old_update)
    def update(self, data):
        if mine(self) and self.laid_out_once:
            try:
                self.last_laid_out_tabs = tuple(t for t in data if t.tab_id > 0)
                row = row_of(self)
                row.layout(self)
                row.write(self)
                row.paint(self)
                return True
            except Exception as e:
                give_up(row_of(self), e)
                old_layout(self)
        return old_update(self, data)

    @wraps(old_rects)
    def update_blank_rects(self, *args):
        if mine(self):
            return
        return old_rects(self, *args)

    @wraps(old_mouse)
    def mouse(self, x, y, button, modifiers, action):
        try:
            return clicked(self, x, y, button, modifiers, action)
        except Exception as e:
            give_up(row_of(self.tab_bar), e)
            self.layout_tab_bar()

    def clicked(self, x, y, button, modifiers, action):
        row = row_of(self.tab_bar)
        if not mine(self.tab_bar):
            return old_mouse(self, x, y, button, modifiers, action)
        what = row.hit(x)
        now = monotonic()
        # kitty tells only of clicks here, never of the pointer passing over, so a thing is lit
        # while it is pressed
        row.over = what if action == 1 else None
        kind = what[0] if isinstance(what, tuple) else what
        if kind == "tab":       # choosing, dragging, renaming and the middle button are kitty's
            return old_mouse(self, x, y, button, modifiers, action)
        if button == -1:
            return
        if button != 0:
            return old_mouse(self, x, y, button, modifiers, action) if kind == "cross" else None
        if action == 1:
            row.down = what
            if what is None:
                if now - getattr(row, "grabbed", 0) < 0.4:
                    row.grabbed = 0
                    press(self, row, "maximize")
                else:
                    row.grabbed = now
                    tell_hyprland("local bars = hl.plugin and hl.plugin.hyprbars; if bars and bars.start_move then bars.start_move(hl.get_active_window()) end")
            else:
                redraw(self)
                if kind in ("new", "menu"):
                    add_timer(lambda _: dim(self, row), 0.2, False)
        elif action == 0:
            was, row.down = row.down, None
            redraw(self)
            if what is not None and was == what:
                press(self, row, what)

    Bar.layout, Bar.update, Bar.update_blank_rects = layout, update, update_blank_rects
    Manager.handle_tab_bar_mouse = mouse

    old_apply = Manager.apply_options

    @wraps(old_apply)
    def apply_options(self):
        row_of(self.tab_bar).broken = False
        old_apply(self)
        self.tab_bar_hidden = False if active() else self.tab_bar_hidden
        self.tab_bar.layout()
        row = row_of(self.tab_bar)
        own_frame(mine(self.tab_bar), row.points())
    Manager.apply_options = apply_options

    old_destroy = Manager.destroy

    @wraps(old_destroy)
    def destroy(self):
        rows.pop(self.os_window_id, None)
        old_destroy(self)
    Manager.destroy = destroy


def on_load(boss, data):
    try:
        install()
    except Exception as e:
        log_error(f"muda: this kitty has no place for the Windows title row: {e}")


seen = set()


def on_resize(boss, window, data):
    """The first one comes when a new window has its size"""
    if window.os_window_id in seen:
        return
    seen.add(window.os_window_id)
    manager = boss.os_window_map.get(window.os_window_id)
    if manager is not None and active() and not row_of(manager.tab_bar).broken:
        manager.layout_tab_bar()
        redraw(manager)
        own_frame(True, row_of(manager.tab_bar).points())
