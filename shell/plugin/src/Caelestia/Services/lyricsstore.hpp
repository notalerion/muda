#pragma once

#include <qjsonobject.h>
#include <qstringlist.h>

#include "lyricsnet.hpp"

namespace caelestia::shell::services {

class LyricsStore {
public:
    struct Kept {
        LyricsBackend backend = LyricsBackend::Auto;
        QString id;
        qreal offset = 0.0;
    };

    LyricsStore();

    [[nodiscard]] Kept kept(const LyricsTrack& track) const;
    void keep(const LyricsTrack& track, const LyricCandidate& song);

    [[nodiscard]] static QString text(LyricsBackend backend, const QString& id);
    static void saveText(const LyricCandidate& song, const QString& text);
    [[nodiscard]] static QStringList localFiles(const LyricsTrack& track);

private:
    QJsonObject m_songs;
};

} // namespace caelestia::shell::services
