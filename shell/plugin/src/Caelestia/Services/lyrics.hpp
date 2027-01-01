#pragma once

#include <qqmlintegration.h>
#include <qstringlist.h>
#include <qtimer.h>

#include "lyriccandidate.hpp"
#include "lyriclines.hpp"
#include "lyricsnet.hpp"
#include "lyricsstore.hpp"

namespace caelestia::shell::services {

class Lyrics : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(State state READ state NOTIFY stateChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY stateChanged)
    Q_PROPERTY(bool hasLyrics READ hasLyrics NOTIFY stateChanged)
    Q_PROPERTY(QStringList lyrics READ lyrics NOTIFY lyricsChanged)
    Q_PROPERTY(caelestia::shell::config::LyricsBackend::Enum backend READ backend NOTIFY backendChanged)
    Q_PROPERTY(caelestia::shell::config::LyricsBackend::Enum preferredBackend READ preferredBackend WRITE
            setPreferredBackend NOTIFY preferredBackendChanged)
    Q_PROPERTY(caelestia::shell::services::LyricCandidate selectedCandidate READ selectedCandidate NOTIFY
            selectedCandidateChanged)
    Q_PROPERTY(qreal offset READ offset NOTIFY offsetChanged)

public:
    enum class State {
        None,
        Looking,
        There,
        Failed,
    };
    Q_ENUM(State)

    explicit Lyrics(QObject* parent = nullptr);

    [[nodiscard]] State state() const { return m_state; }
    [[nodiscard]] bool loading() const;
    [[nodiscard]] bool hasLyrics() const;
    [[nodiscard]] QStringList lyrics() const;
    [[nodiscard]] LyricsBackend backend() const { return m_backend; }
    [[nodiscard]] LyricsBackend preferredBackend() const;
    void setPreferredBackend(LyricsBackend value);
    [[nodiscard]] LyricCandidate selectedCandidate() const { return m_selected; }
    [[nodiscard]] qreal offset() const { return m_offset; }

    [[nodiscard]] Q_INVOKABLE int indexForTime(qreal time) const;
    [[nodiscard]] Q_INVOKABLE qreal timeForIndex(int index) const;
    Q_INVOKABLE void setTrack(
        const QString& artist, const QString& title, const QString& album = {}, qreal duration = 0.0);
    Q_INVOKABLE void clearTrack();

signals:
    void stateChanged();
    void lyricsChanged();
    void backendChanged();
    void preferredBackendChanged();
    void selectedCandidateChanged();
    void offsetChanged();

private:
    void setState(State value);
    void setBackend(LyricsBackend value);
    void change(const LyricsTrack& track);

    void load();
    void next();
    void answered(const LyricsFound& found);
    bool show(const LyricCandidate& song, const QString& text);

    LyricsNet m_net;
    LyricsStore m_store;
    QTimer m_soon;

    State m_state = State::None;
    QList<LyricLine> m_lines;
    LyricsBackend m_backend = LyricsBackend::Auto;
    LyricCandidate m_selected;
    qreal m_offset = 0.0;

    LyricsTrack m_track;
    QList<LyricsBackend> m_left;
    bool m_failed = false;
};

} // namespace caelestia::shell::services
