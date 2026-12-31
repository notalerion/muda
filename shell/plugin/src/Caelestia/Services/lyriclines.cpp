// From: lyrics.cpp beside this (Caelestia), where it was one class with the state
#include "lyriclines.hpp"

#include <qregularexpression.h>
#include <qstringlist.h>

#include <algorithm>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr qreal k_creditsUntil = 20.0;

[[nodiscard]] bool isCredit(const QString& text) {
    static const QStringList k_words = {
        u"作词"_s,
        u"作曲"_s,
        u"编曲"_s,
        u"制作"_s,
        u"收录"_s,
        u"演奏"_s,
        u"词："_s,
        u"曲："_s,
        u"Lyricist"_s,
        u"Composer"_s,
        u"Arranger"_s,
        u"Producer"_s,
        u"Mixing"_s,
        u"Mastering"_s,
    };
    const bool named = std::ranges::any_of(k_words, [&text](const QString& word) {
        return text.contains(word, Qt::CaseInsensitive);
    });
    return named && (text.contains(u':') || text.contains(QChar(0xFF1A)) || text.size() < 25);
}

} // namespace

QList<LyricLine> readLyricLines(const QString& text) {
    static const QRegularExpression k_time(u"\\[(\\d+):(\\d+(?:\\.\\d+)?)\\]"_s);

    QList<LyricLine> result;
    for (const QString& line : text.split(u'\n')) {
        QList<qreal> times;
        for (const auto& match : k_time.globalMatch(line)) {
            times.append(match.captured(1).toInt() * 60.0 + match.captured(2).toDouble());
        }
        const QString words = QString(line).remove(k_time).trimmed();
        if (times.isEmpty() || (times.first() < k_creditsUntil && isCredit(words))) {
            continue;
        }
        for (const qreal time : std::as_const(times)) {
            result.append({ .time = time, .text = words });
        }
    }
    std::ranges::stable_sort(result, {}, &LyricLine::time);
    return result;
}

} // namespace caelestia::shell::services
