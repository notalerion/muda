#pragma once

#include <qqmlintegration.h>

#ifdef CAELESTIA_AUDIO_ANALYSIS
#include <aubio/aubio.h>
#endif

#include "audioprovider.hpp"

namespace caelestia::shell::services {

#ifdef CAELESTIA_AUDIO_ANALYSIS
class BeatProcessor : public AudioProcessor {
    Q_OBJECT

public:
    explicit BeatProcessor(QObject* parent = nullptr);
    ~BeatProcessor() override;

signals:
    void beat(float bpm);

protected:
    [[nodiscard]] bool process() override;

private:
    aubio_tempo_t* m_tempo;
    fvec_t* m_in;
    fvec_t* m_out;
};
#endif

class BeatTracker : public AudioProvider {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(float bpm READ bpm NOTIFY bpmChanged)

public:
    explicit BeatTracker(QObject* parent = nullptr);

    [[nodiscard]] float bpm() const;

signals:
    void bpmChanged();
    void beat(float bpm);

#ifdef CAELESTIA_AUDIO_ANALYSIS
protected:
    AudioProcessor* createProcessor() override;
#endif

private:
    float m_bpm;

#ifdef CAELESTIA_AUDIO_ANALYSIS
    void updateBpm(float bpm);
#endif
};

} // namespace caelestia::shell::services
