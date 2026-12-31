// From: lyrics.cpp beside this (Caelestia), where it was one class with the state
#include "lyricsnet.hpp"

#include <qjsonarray.h>
#include <qjsonobject.h>
#include <qloggingcategory.h>
#include <qnetworkcookiejar.h>
#include <qnetworkreply.h>
#include <qtimer.h>
#include <qurlquery.h>

#include <algorithm>
#include <chrono>
#include <limits>
#include <utility>

namespace {

Q_LOGGING_CATEGORY(lcLyricsNet, "caelestia.lyrics.net", QtInfoMsg)

} // namespace

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;
using Qt::StringLiterals::operator""_ba;

namespace {

constexpr qint64 k_maxAnswerBytes = 1024ll * 1024;
constexpr std::chrono::seconds k_answerWithin{ 15 };

[[nodiscard]] QUrl address(const QString& base, const QList<std::pair<QString, QString>>& items) {
    QUrlQuery query;
    for (const auto& [key, value] : items) {
        query.addQueryItem(key, QString::fromLatin1(QUrl::toPercentEncoding(value)));
    }
    QUrl url(base);
    url.setQuery(query);
    return url;
}

[[nodiscard]] QString idOf(const QJsonObject& song) {
    return QString::number(song.value(u"id").toInteger());
}

[[nodiscard]] QStringList artistsOf(const QJsonObject& song) {
    QStringList names;
    for (const auto& artist : song.value(u"artists").toArray()) {
        names.append(artist.toObject().value(u"name").toString());
    }
    return names;
}

[[nodiscard]] bool isBy(const QJsonObject& song, const QString& artist) {
    const QString name = artistsOf(song).value(0);
    return !name.isEmpty() &&
           (artist.contains(name, Qt::CaseInsensitive) || name.contains(artist, Qt::CaseInsensitive));
}

} // namespace

LyricsNet::LyricsNet(QObject* parent)
    : QObject(parent)
    , m_nam(new QNetworkAccessManager(this)) {}

bool LyricsNet::isId(const QString& id) {
    return !id.isEmpty() && id.size() < 20 && id != u"0" && std::ranges::all_of(id, [](QChar c) {
        return c >= u'0' && c <= u'9';
    });
}

void LyricsNet::cancel() {
    if (auto* const reply = std::exchange(m_reply, nullptr)) {
        reply->abort();
    }
}

void LyricsNet::search(LyricsBackend source, const LyricsTrack& track, const Done& done) {
    if (source == LyricsBackend::LRCLIB) {
        QList<std::pair<QString, QString>> items = {
            { u"track_name"_s, track.title },
            { u"artist_name"_s, track.artist },
        };
        if (!track.album.isEmpty()) {
            items.append({ u"album_name"_s, track.album });
        }
        if (track.duration > 0 && track.duration < std::numeric_limits<int>::max()) {
            items.append({ u"duration"_s, QString::number(qRound(track.duration)) });
        }
        get(source, address(u"https://lrclib.net/api/get"_s, items), [source, done](const QJsonDocument& doc, bool failed) {
            const QJsonObject song = doc.object();
            done({ LyricCandidate(source, idOf(song), song.value(u"trackName").toString(),
                       song.value(u"artistName").toString(), song.value(u"albumName").toString(),
                       song.value(u"duration").toDouble()),
                song.value(u"syncedLyrics").toString(), failed });
        });
        return;
    }

    m_nam->setCookieJar(new QNetworkCookieJar(m_nam));
    const QUrl url = address(u"https://music.163.com/api/search/get"_s,
        { { u"s"_s, u"%1 %2"_s.arg(track.title, track.artist) }, { u"type"_s, u"1"_s }, { u"limit"_s, u"5"_s } });
    get(source, url, [this, source, artist = track.artist, done](const QJsonDocument& doc, bool failed) {
        for (const auto& entry : doc.object().value(u"result").toObject().value(u"songs").toArray()) {
            const QJsonObject song = entry.toObject();
            if (isBy(song, artist)) {
                fetch(LyricCandidate(source, idOf(song), song.value(u"name").toString(), artistsOf(song).join(u", "_s)),
                    done);
                return;
            }
        }
        done({ {}, {}, failed });
    });
}

void LyricsNet::fetch(const LyricCandidate& song, const Done& done) {
    if (!isId(song.id())) {
        done({ song, {}, false });
        return;
    }
    const bool lrclib = song.backend() == LyricsBackend::LRCLIB;
    const QUrl url = lrclib ? QUrl(u"https://lrclib.net/api/get/"_s + song.id())
                            : address(u"https://music.163.com/api/song/lyric"_s, { { u"id"_s, song.id() },
                                                                                     { u"lv"_s, u"1"_s },
                                                                                     { u"kv"_s, u"1"_s },
                                                                                     { u"tv"_s, u"-1"_s } });
    get(song.backend(), url, [song, lrclib, done](const QJsonDocument& doc, bool failed) {
        const QJsonObject answer = doc.object();
        const QJsonValue text =
            lrclib ? answer.value(u"syncedLyrics") : answer.value(u"lrc").toObject().value(u"lyric");
        done({ song, text.toString(), failed });
    });
}

void LyricsNet::get(LyricsBackend source, const QUrl& url, const Json& done) {
    cancel();

    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setRawHeader("Cache-Control"_ba, "no-cache, no-store"_ba);
    request.setRawHeader("Pragma"_ba, "no-cache"_ba);
    request.setRawHeader("Connection"_ba, "close"_ba);
    request.setRawHeader("Accept"_ba, "application/json"_ba);
    if (source == LyricsBackend::NetEase) {
        request.setRawHeader(
            "User-Agent"_ba, "Mozilla/5.0 (X11; Linux x86_64; rv:120.0) Gecko/20100101 Firefox/120.0"_ba);
        request.setRawHeader("Referer"_ba, "https://music.163.com/"_ba);
    } else {
        request.setRawHeader("User-Agent"_ba, "caelestia-shell (https://github.com/caelestia-dots/shell)"_ba);
    }

    auto* const reply = m_nam->get(request);
    m_reply = reply;
    QTimer::singleShot(k_answerWithin, reply, &QNetworkReply::abort);
    QObject::connect(reply, &QNetworkReply::readyRead, reply, [reply] {
        if (reply->bytesAvailable() > k_maxAnswerBytes) {
            reply->abort();
        }
    });
    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, done] {
        reply->deleteLater();
        if (reply != m_reply) {
            return;
        }
        m_reply = nullptr;
        if (reply->error() == QNetworkReply::NoError) {
            done(QJsonDocument::fromJson(reply->readAll()), false);
            return;
        }
        qCDebug(lcLyricsNet) << reply->url().host() << reply->errorString();
        done({}, reply->error() != QNetworkReply::ContentNotFoundError);
    });
}

} // namespace caelestia::shell::services
