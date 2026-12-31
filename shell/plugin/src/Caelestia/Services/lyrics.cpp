#include "lyrics.hpp"

#include <algorithm>

#include "config/rootnodes.hpp"
#include "config/serviceconfig.hpp"
#include "config/userpaths.hpp"

namespace caelestia::shell::services {

namespace {

constexpr int k_loadDebounceMs = 50;
constexpr qreal k_indexFudge = 0.1;

[[nodiscard]] auto* serviceConfig() {
    return config::ConfigSingleton::instance()->services();
}

} // namespace

Lyrics::Lyrics(QObject* parent)
    : QObject(parent) {
    m_soon.setSingleShot(true);
    m_soon.setInterval(k_loadDebounceMs);
    QObject::connect(&m_soon, &QTimer::timeout, this, &Lyrics::load);

    QObject::connect(serviceConfig(), &config::ServiceConfig::lyricsBackendChanged, this, [this] {
        emit preferredBackendChanged();
        m_soon.start();
    });
    QObject::connect(config::ConfigSingleton::instance()->paths(), &config::UserPaths::lyricsDirChanged, this, [this] {
        m_soon.start();
    });
}

Lyrics::State Lyrics::state() const {
    return m_state;
}

bool Lyrics::loading() const {
    return m_state == State::Looking;
}

bool Lyrics::hasLyrics() const {
    return m_state == State::There;
}

QStringList Lyrics::lyrics() const {
    QStringList texts;
    texts.reserve(m_lines.size());
    for (const auto& line : m_lines) {
        texts.append(line.text);
    }
    return texts;
}

LyricsBackend Lyrics::backend() const {
    return m_backend;
}

LyricsBackend Lyrics::preferredBackend() const {
    return serviceConfig()->lyricsBackend();
}

void Lyrics::setPreferredBackend(LyricsBackend value) {
    serviceConfig()->set_lyricsBackend(value);
}

LyricCandidate Lyrics::selectedCandidate() const {
    return m_selected;
}

qreal Lyrics::offset() const {
    return m_offset;
}

int Lyrics::indexForTime(qreal time) const {
    const auto after = std::ranges::upper_bound(m_lines, time - m_offset + k_indexFudge, {}, &LyricLine::time);
    return static_cast<int>(after - m_lines.begin()) - 1;
}

qreal Lyrics::timeForIndex(int index) const {
    return index < 0 || index >= m_lines.size() ? -1.0 : m_lines.at(index).time + m_offset;
}

void Lyrics::setTrack(const QString& artist, const QString& title, const QString& album, qreal duration) {
    change({ .artist = artist.trimmed(), .title = title.trimmed(), .album = album, .duration = duration });
}

void Lyrics::clearTrack() {
    change({});
}

void Lyrics::change(const LyricsTrack& track) {
    if (track == m_track) {
        return;
    }
    m_track = track;
    m_soon.start();
}

void Lyrics::setState(State value) {
    if (m_state != value) {
        m_state = value;
        emit stateChanged();
    }
}

void Lyrics::setBackend(LyricsBackend value) {
    if (m_backend != value) {
        m_backend = value;
        emit backendChanged();
    }
}

void Lyrics::load() {
    m_net.cancel();
    m_failed = false;
    if (m_track.artist.isEmpty() && m_track.title.isEmpty()) {
        setState(State::None);
        return;
    }
    setState(State::Looking);

    const auto wanted = preferredBackend();
    m_left = wanted == LyricsBackend::Auto
                 ? QList{ LyricsBackend::Local, LyricsBackend::LRCLIB, LyricsBackend::NetEase }
                 : QList{ wanted };

    const auto kept = m_store.kept(m_track);
    if (!qFuzzyCompare(m_offset + 1.0, kept.offset + 1.0)) {
        m_offset = kept.offset;
        emit offsetChanged();
    }
    if (kept.id.isEmpty() || !m_left.contains(kept.backend)) {
        next();
        return;
    }
    const LyricCandidate song(kept.backend, kept.id, m_track.title, m_track.artist, m_track.album, m_track.duration);
    if (show(song, LyricsStore::text(kept.backend, kept.id))) {
        return;
    }
    if (kept.backend == LyricsBackend::Local) {
        next();
        return;
    }
    setBackend(kept.backend);
    m_net.fetch(song, [this](const LyricsFound& found) {
        answered(found);
    });
}

void Lyrics::next() {
    if (m_left.isEmpty()) {
        setState(m_failed ? State::Failed : State::None);
        return;
    }
    const auto source = m_left.takeFirst();
    setBackend(source);
    if (source != LyricsBackend::Local) {
        m_net.search(source, m_track, [this](const LyricsFound& found) {
            answered(found);
        });
        return;
    }
    for (const QString& path : LyricsStore::localFiles(m_track)) {
        const LyricCandidate song(source, path, m_track.title, m_track.artist, m_track.album, m_track.duration);
        if (show(song, LyricsStore::text(source, path))) {
            return;
        }
    }
    next();
}

void Lyrics::answered(const LyricsFound& found) {
    m_failed = m_failed || found.failed;
    if (!show(found.song, found.text)) {
        next();
        return;
    }
    LyricsStore::saveText(found.song, found.text);
}

bool Lyrics::show(const LyricCandidate& song, const QString& text) {
    auto lines = readLyricLines(text);
    if (lines.isEmpty()) {
        return false;
    }
    m_lines = std::move(lines);
    m_selected = song;
    m_store.keep(m_track, song);
    setBackend(song.backend());
    emit selectedCandidateChanged();
    emit lyricsChanged();
    setState(State::There);
    return true;
}

} // namespace caelestia::shell::services
