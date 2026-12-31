#include "beattracker.hpp"

#ifdef CAELESTIA_AUDIO_ANALYSIS
#include "audiocollector.hpp"
#endif

#include "audioprovider.hpp"

namespace caelestia::shell::services {

#ifdef CAELESTIA_AUDIO_ANALYSIS
BeatProcessor::BeatProcessor(QObject* parent)
    : AudioProcessor(parent)
    , m_tempo(new_aubio_tempo("default", 1024, ac::k_chunkSize, ac::k_sampleRate))
    , m_in(new_fvec(ac::k_chunkSize))
    , m_out(new_fvec(2)) {};

BeatProcessor::~BeatProcessor() {
    if (m_tempo) {
        del_aubio_tempo(m_tempo);
    }
    if (m_in) {
        del_fvec(m_in);
    }
    if (m_out) {
        del_fvec(m_out);
    }
}

bool BeatProcessor::process() {
    if (!m_tempo || !m_in || AudioCollector::instance().isSilent()) {
        return false;
    }

    AudioCollector::instance().readChunk(m_in->data);

    aubio_tempo_do(m_tempo, m_in, m_out);
    if (!qFuzzyIsNull(m_out->data[0])) {
        emit beat(aubio_tempo_get_bpm(m_tempo));
    }

    return true;
}
#endif

BeatTracker::BeatTracker(QObject* parent)
    : AudioProvider(parent)
    , m_bpm(120) {}

float BeatTracker::bpm() const {
    return m_bpm;
}

#ifdef CAELESTIA_AUDIO_ANALYSIS
AudioProcessor* BeatTracker::createProcessor() {
    auto* processor = new BeatProcessor();
    connect(processor, &BeatProcessor::beat, this, &BeatTracker::updateBpm);
    return processor;
}

void BeatTracker::updateBpm(float bpm) {
    if (!qFuzzyCompare(bpm + 1.0f, m_bpm + 1.0f)) {
        m_bpm = bpm;
        emit bpmChanged();
    }
}
#endif

} // namespace caelestia::shell::services
