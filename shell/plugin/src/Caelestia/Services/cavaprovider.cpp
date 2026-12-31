#include "cavaprovider.hpp"

#include <qloggingcategory.h>

#ifdef CAELESTIA_AUDIO_ANALYSIS
#include <cava/cavacore.h>

#include <algorithm>
#include <cstddef>

#include "audiocollector.hpp"
#endif

#include "audioprovider.hpp"

namespace {

Q_LOGGING_CATEGORY(lcCava, "caelestia.services.cava", QtInfoMsg)
#ifdef CAELESTIA_AUDIO_ANALYSIS
Q_LOGGING_CATEGORY(lcCavaProcessor, "caelestia.services.cava.processor", QtInfoMsg)
#endif

} // namespace

namespace caelestia::shell::services {

#ifdef CAELESTIA_AUDIO_ANALYSIS
CavaProcessor::CavaProcessor(QObject* parent)
    : AudioProcessor(parent)
    , m_plan(nullptr)
    , m_in(new double[ac::k_chunkSize])
    , m_out(nullptr)
    , m_bars(0) {};

CavaProcessor::~CavaProcessor() {
    cleanup();
    delete[] m_in;
}

bool CavaProcessor::process() {
    if (!m_plan || m_bars == 0 || !m_out) {
        return false;
    }

    const bool silent = AudioCollector::instance().isSilent();
    if (silent && m_settled) {
        return false;
    }

    int count = static_cast<int>(ac::k_chunkSize);
    if (silent) {
        std::fill_n(m_in, ac::k_chunkSize, 0.0);
    } else {
        m_settled = false;
        count = static_cast<int>(AudioCollector::instance().readChunk(m_in));
    }

    // Process in data via cava
    cava_execute(m_in, count, m_out, m_plan);

    // Apply monstercat filter
    QVector<double> values(m_bars);

    // Left to right pass
    const double inv = 1.0 / 1.5;
    double carry = 0.0;
    for (int i = 0; i < m_bars; ++i) {
        carry = std::max(m_out[i], carry * inv);
        values[i] = carry;
    }

    // Right to left pass and combine
    carry = 0.0;
    for (int i = m_bars - 1; i >= 0; --i) {
        carry = std::max(m_out[i], carry * inv);
        values[i] = std::max(values[i], carry);
    }

    if (silent && std::ranges::all_of(values, [](double v) { return v < 0.0005; })) {
        values.fill(0.0);
        m_settled = true;
    }

    // Update values
    if (values != m_values) {
        m_values = std::move(values);
        emit valuesChanged(m_values);
    }

    return true;
}

void CavaProcessor::setBars(int bars) {
    if (bars < 0) {
        qCWarning(lcCavaProcessor) << "setBars: bars must be greater than 0. Setting to 0.";
        bars = 0;
    }

    if (m_bars != bars) {
        m_bars = bars;
        reload();
    }
}

void CavaProcessor::reload() {
    m_settled = false;
    cleanup();
    initCava();
}

void CavaProcessor::cleanup() {
    if (m_plan) {
        cava_destroy(m_plan);
        m_plan = nullptr;
    }

    if (m_out) {
        delete[] m_out;
        m_out = nullptr;
    }
}

void CavaProcessor::initCava() {
    if (m_plan || m_bars == 0) {
        return;
    }

    m_plan = cava_init(m_bars, ac::k_sampleRate, 1, 1, 0.85, 50, 10000);
    m_out = new double[static_cast<size_t>(m_bars)];
}
#endif

CavaProvider::CavaProvider(QObject* parent)
    : AudioProvider(parent)
    , m_bars(0)
    , m_values(m_bars, 0.0) {}

int CavaProvider::bars() const {
    return m_bars;
}

void CavaProvider::setBars(int bars) {
    if (bars < 0) {
        qCWarning(lcCava) << "setBars: bars must be greater than 0. Setting to 0.";
        bars = 0;
    }

    if (m_bars == bars) {
        return;
    }

    m_values.resize(bars, 0.0);
    m_bars = bars;
    emit barsChanged();
    emit valuesChanged();

#ifdef CAELESTIA_AUDIO_ANALYSIS
    if (m_processor) {
        QMetaObject::invokeMethod(
            static_cast<CavaProcessor*>(m_processor), &CavaProcessor::setBars, Qt::QueuedConnection, bars);
    }
#endif
}

QVector<double> CavaProvider::values() const {
    return m_values;
}

#ifdef CAELESTIA_AUDIO_ANALYSIS
AudioProcessor* CavaProvider::createProcessor() {
    auto* processor = new CavaProcessor();
    processor->setBars(m_bars);
    connect(processor, &CavaProcessor::valuesChanged, this, &CavaProvider::updateValues);
    return processor;
}

void CavaProvider::updateValues(const QVector<double>& values) {
    if (values != m_values) {
        m_values = values;
        emit valuesChanged();
    }
}
#endif

} // namespace caelestia::shell::services
