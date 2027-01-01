#pragma once

#include <qobject.h>
#include <qqmlintegration.h>

#include "config/enums.hpp"

namespace caelestia::shell::services {

using LyricsBackend = config::LyricsBackend::Enum;

struct LyricCandidate {
    Q_GADGET
    QML_VALUE_TYPE(lyricCandidate)

    Q_PROPERTY(QString title MEMBER title)
    Q_PROPERTY(QString artist MEMBER artist)
    Q_PROPERTY(QString album MEMBER album)

public:
    LyricsBackend backend = LyricsBackend::Auto;
    QString id;
    QString title;
    QString artist;
    QString album;
};

} // namespace caelestia::shell::services
