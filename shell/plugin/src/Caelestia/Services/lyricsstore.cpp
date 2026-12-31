// From: lyrics.cpp beside this (Caelestia), where it was one class with the state
#include "lyricsstore.hpp"

#include <qdir.h>
#include <qdiriterator.h>
#include <qfileinfo.h>
#include <qjsondocument.h>
#include <qloggingcategory.h>
#include <qmetaobject.h>
#include <qsavefile.h>

#include "config/rootnodes.hpp"
#include "config/userpaths.hpp"

namespace {

Q_LOGGING_CATEGORY(lcLyricsStore, "caelestia.lyrics.store", QtInfoMsg)

} // namespace

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr qint64 k_maxFileBytes = 1024ll * 1024;

[[nodiscard]] QString under(const char* variable, const QString& usual) {
    const QString base = qEnvironmentVariable(variable);
    return (base.isEmpty() ? QDir::homePath() + usual : base) + u"/caelestia/lyrics"_s;
}

[[nodiscard]] QString songsFile() {
    return under("XDG_STATE_HOME", u"/.local/state"_s) + u"/lyrics_map.json"_s;
}

[[nodiscard]] QMetaEnum backends() {
    return QMetaEnum::fromType<LyricsBackend>();
}

[[nodiscard]] QString cachedFile(LyricsBackend backend, const QString& id) {
    return u"%1/%2/%3.lrc"_s.arg(
        under("XDG_CACHE_HOME", u"/.cache"_s), QLatin1StringView(backends().valueToKey(static_cast<int>(backend))), id);
}

[[nodiscard]] QString songKey(const LyricsTrack& track) {
    return u"%1 - %2"_s.arg(track.artist, track.title);
}

[[nodiscard]] QByteArray read(const QString& path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.read(k_maxFileBytes) : QByteArray();
}

void write(const QString& path, const QByteArray& bytes) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit()) {
        qCWarning(lcLyricsStore) << "cannot write" << path << ":" << file.errorString();
    }
}

} // namespace

LyricsStore::LyricsStore() {
    QFile file(songsFile());
    if (file.open(QIODevice::ReadOnly)) {
        m_songs = QJsonDocument::fromJson(file.readAll()).object();
    }
}

LyricsStore::Kept LyricsStore::kept(const LyricsTrack& track) const {
    const QJsonObject entry = m_songs.value(songKey(track)).toObject();
    bool known = false;
    const int backend = backends().keyToValue(entry.value(u"backend").toString().toLatin1().constData(), &known);
    return {
        .backend = known ? static_cast<LyricsBackend>(backend) : LyricsBackend::Auto,
        .id = entry.value(u"id").toString(),
        .offset = entry.value(u"offset").toDouble(0.0),
    };
}

void LyricsStore::keep(const LyricsTrack& track, const LyricCandidate& song) {
    const QString key = songKey(track);
    const QJsonObject before = m_songs.value(key).toObject();
    QJsonObject entry = before;
    entry.insert(u"offset"_s, before.value(u"offset").toDouble(0.0));
    entry.insert(u"backend"_s, QString::fromLatin1(backends().valueToKey(static_cast<int>(song.backend()))));
    entry.insert(u"id"_s, song.id());
    if (entry == before) {
        return;
    }
    m_songs.insert(key, entry);
    write(songsFile(), QJsonDocument(m_songs).toJson(QJsonDocument::Compact));
}

QString LyricsStore::text(LyricsBackend backend, const QString& id) {
    if (backend == LyricsBackend::Local) {
        return QString::fromUtf8(read(id));
    }
    return LyricsNet::isId(id) ? QString::fromUtf8(read(cachedFile(backend, id))) : QString();
}

void LyricsStore::saveText(const LyricCandidate& song, const QString& text) {
    if (song.backend() != LyricsBackend::Local && LyricsNet::isId(song.id())) {
        write(cachedFile(song.backend(), song.id()), text.toUtf8());
    }
}

QStringList LyricsStore::localFiles(const LyricsTrack& track) {
    QString dir = config::ConfigSingleton::instance()->paths()->lyricsDir();
    if (dir.isEmpty()) {
        return {};
    }
    if (dir == u"~" || dir.startsWith(u"~/")) {
        dir.replace(0, 1, QDir::homePath());
    }

    QStringList files;
    const QString named = QDir(dir).filePath(songKey(track).replace(u'/', u'_') + u".lrc"_s);
    if (QFile::exists(named)) {
        files.append(named);
    }
    QDirIterator it(dir, { u"*.lrc"_s }, QDir::Files | QDir::NoDotAndDotDot,
        QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
    while (it.hasNext()) {
        const QString path = it.next();
        const QString name = it.fileName();
        if (name.contains(track.artist, Qt::CaseInsensitive) && name.contains(track.title, Qt::CaseInsensitive)) {
            files.append(path);
            break;
        }
    }
    return files;
}

} // namespace caelestia::shell::services
