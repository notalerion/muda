#pragma once

#include <qjsondocument.h>
#include <qnetworkaccessmanager.h>
#include <qobject.h>

#include <functional>

#include "lyriccandidate.hpp"

class QNetworkReply;

namespace caelestia::shell::services {

struct LyricsTrack {
    QString artist;
    QString title;
    QString album;
    qreal duration = 0.0;

    bool operator==(const LyricsTrack&) const = default;
};

struct LyricsFound {
    LyricCandidate song;
    QString text;
    bool failed = false;
};

class LyricsNet : public QObject {
    Q_OBJECT

public:
    using Done = std::function<void(const LyricsFound&)>;

    explicit LyricsNet(QObject* parent = nullptr);

    [[nodiscard]] static bool isId(const QString& id);

    void search(LyricsBackend source, const LyricsTrack& track, const Done& done);
    void fetch(const LyricCandidate& song, const Done& done);
    void cancel();

private:
    using Json = std::function<void(const QJsonDocument&, bool failed)>;

    void get(LyricsBackend source, const QUrl& url, const Json& done);

    QNetworkAccessManager* m_nam;
    QNetworkReply* m_reply = nullptr;
};

} // namespace caelestia::shell::services
