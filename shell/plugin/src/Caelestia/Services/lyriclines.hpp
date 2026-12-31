#pragma once

#include <qlist.h>
#include <qstring.h>

namespace caelestia::shell::services {

struct LyricLine {
    qreal time = 0.0;
    QString text;
};

[[nodiscard]] QList<LyricLine> readLyricLines(const QString& text);

} // namespace caelestia::shell::services
