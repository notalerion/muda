#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Prints a text through the print dialog of GTK, which knows the printers of the system and PDF.

  print.py NAME FONT SIZE dark|light     text on stdin; the name stands above each page, its number below
Ends with 0 when sent or cancelled, 3 without GTK, 1 with a reason on stderr when it failed.
"""
import sys

try:
    import gi
    gi.require_version("Gtk", "4.0")
    gi.require_version("PangoCairo", "1.0")
    from gi.repository import GLib, Gtk, Pango, PangoCairo
except (ImportError, ValueError):
    sys.exit(3)

name, family, size = sys.argv[1], sys.argv[2], float(sys.argv[3])
text = sys.stdin.buffer.read().decode("utf-8", "replace").replace("\0", "")
font = Pango.FontDescription()
font.set_family(family)
font.set_size(int(size * Pango.SCALE))
pages = []      # [(line of the layout, height above it)]


def layout_of(context, words):
    layout = context.create_pango_layout()
    layout.set_font_description(font)
    layout.set_width(int(context.get_width() * Pango.SCALE))
    layout.set_text(words, -1)
    return layout


def begin(job, context):
    global body, edge
    body = layout_of(context, text)
    body.set_wrap(Pango.WrapMode.WORD_CHAR)
    tall = layout_of(context, "X").get_pixel_size()[1]
    edge = 2 * tall                     # for the name and the number
    room = context.get_height() - 2 * edge
    used = room + 1
    for n in range(body.get_line_count()):
        line = body.get_line_readonly(n)
        high = line.get_height() / Pango.SCALE
        if used + high > room:
            pages.append([])
            used = 0
        pages[-1].append((line, used))
        used += high
    job.set_n_pages(len(pages))


def draw(job, context, number):
    cr = context.get_cairo_context()
    cr.set_source_rgb(0, 0, 0)
    for words, y in ((name, 0), (f"{number + 1}", context.get_height() - edge / 2)):
        layout = layout_of(context, words)
        layout.set_alignment(Pango.Alignment.CENTER)
        layout.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
        cr.move_to(0, y)
        PangoCairo.show_layout(cr, layout)
    for line, y in pages[number]:
        cr.move_to(0, edge + y - line.get_pixel_extents()[1].y)
        PangoCairo.show_layout_line(cr, line)


GLib.set_prgname("muda-notepad")
if not Gtk.init_check():
    sys.exit("no display")
Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", sys.argv[4] == "dark")
job = Gtk.PrintOperation(job_name=name, unit=Gtk.Unit.POINTS, embed_page_setup=True)
setup = Gtk.PageSetup()
for side, wide in (("left", 54), ("right", 54), ("top", 54), ("bottom", 54)):
    getattr(setup, f"set_{side}_margin")(wide, Gtk.Unit.POINTS)
job.set_default_page_setup(setup)
# Where "Print to File" goes unless another place is picked
settings = Gtk.PrintSettings()
settings.set(Gtk.PRINT_SETTINGS_OUTPUT_DIR, GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOCUMENTS) or GLib.get_home_dir())
settings.set(Gtk.PRINT_SETTINGS_OUTPUT_BASENAME, name.rsplit(".", 1)[0].replace("/", "-") or "output")
job.set_print_settings(settings)
job.connect("begin-print", begin)
job.connect("draw-page", draw)
try:
    job.run(Gtk.PrintOperationAction.PRINT_DIALOG, None)
except GLib.Error as e:
    sys.exit(e.message)
