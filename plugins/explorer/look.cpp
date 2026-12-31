// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#include "look.hpp"

namespace muda {

Look readLook(const QString &file)
{
    QFile from(file);
    Look out;
    if (file.isEmpty() || !from.open(QIODevice::ReadOnly)) return out;
    const QJsonObject all = QJsonDocument::fromJson(from.readAll()).object(), menu = all["menu"].toObject();
    const auto colours = [&menu](const char *mode) {
        const QJsonObject c = menu[QLatin1String(mode)].toObject();
        const auto one = [&c](const char *key) { return QColor(c[QLatin1String(key)].toString()); };
        return Look::Menu{one("pane"), one("border"), one("line"), one("plate"), one("hint")};
    };
    out.style = all["style"].toString();
    out.disk = all["disk"].toString(out.disk);
    out.used = all["used"].toString();
    out.full = all["full"].toString();
    out.explorer = all["explorer"].toBool();
    out.markDark = all["markDark"].toDouble();
    out.markLight = all["markLight"].toDouble();
    out.menuPictures = menu["pictures"].toBool();
    out.menuFont = menu["font"].toInt(13);
    out.menuMargin = menu["margin"].toInt(4);
    out.menuRadius = menu["radius"].toInt(8);
    out.plateRadius = menu["plateRadius"].toInt(4);
    out.buttonRadius = menu["buttonRadius"].toInt(4);
    out.menuRow = menu["row"].toInt(32);
    out.dark = colours("dark");
    out.light = colours("light");
    return out;
}

void drawGlyph(QPainter *p, const QRect &room, const char *picture, const QColor &ink)
{
    const qreal scale = p->device()->devicePixelRatio();
    QPixmap glyph = QIcon::fromTheme(QLatin1String(picture)).pixmap(QSize(16, 16), scale);
    QPainter tint(&glyph);
    tint.setCompositionMode(QPainter::CompositionMode_SourceIn);
    tint.fillRect(QRect(0, 0, 16, 16), ink);
    tint.end();
    p->drawPixmap(room.x() + (room.width() - 16) / 2, room.y() + (room.height() - 16) / 2, glyph);
}

} // namespace muda
