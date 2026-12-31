// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include <QtWidgets>

namespace muda {

// What the style's own file says (modules/files/styles/STYLE/explorer.json). Without it: names and This PC in the user's own Dolphin
struct Look {
    QString style, disk = QStringLiteral("system"), used, full;
    bool explorer = false, menuPictures = false; // title row, pane, search, Home and grey rows; our pictures in menus
    double markDark = 0, markLight = 0;
    int menuFont = 0, menuMargin = 0, menuRadius = 0, plateRadius = 0, buttonRadius = 0, menuRow = 0;
    struct Menu { QColor pane, border, line, plate, hint; } dark, light;

    bool plain() const { return style.isEmpty(); }
    const Menu &menu() const { return QApplication::palette().color(QPalette::Base).lightnessF() < 0.5 ? dark : light; }
};

inline Look look;

Look readLook(const QString &file);

inline QIcon icon(const char *ours, const char *theirs) { return QIcon::fromTheme(QLatin1String(ours), QIcon::fromTheme(QLatin1String(theirs))); }
inline QIcon menuIcon(const char *ours, const char *theirs) { return look.menuPictures ? icon(ours, theirs) : QIcon::fromTheme(QLatin1String(theirs)); }

inline QColor veil(const QPalette &p, qreal strength) // grey that lets the ground through
{
    QColor c = p.color(QPalette::Text);
    c.setAlphaF(strength);
    return c;
}

void drawGlyph(QPainter *p, const QRect &room, const char *picture, const QColor &ink);

} // namespace muda
