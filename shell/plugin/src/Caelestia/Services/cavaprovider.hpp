#pragma once

#include <qlist.h>
#include <qqmlintegration.h>

#ifdef CAELESTIA_AUDIO_ANALYSIS
#include <cava/cavacore.h>
#endif

#include "audioprovider.hpp"

namespace caelestia::shell::services {

#ifdef CAELESTIA_AUDIO_ANALYSIS
class CavaProcessor : public AudioProcessor {
    Q_OBJECT

public:
    explicit CavaProcessor(QObject* parent = nullptr);
    ~CavaProcessor() override;

    void setBars(int bars);

signals:
    void valuesChanged(QVector<double> values);

protected:
    [[nodiscard]] bool process() override;

private:
    struct cava_plan* m_plan;
    double* m_in;
    double* m_out;

    int m_bars;
    bool m_settled = false;
    QVector<double> m_values;

    void reload();
    void initCava();
    void cleanup();
};
#endif

class CavaProvider : public AudioProvider {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(int bars READ bars WRITE setBars NOTIFY barsChanged)

    Q_PROPERTY(QVector<double> values READ values NOTIFY valuesChanged)

public:
    explicit CavaProvider(QObject* parent = nullptr);

    [[nodiscard]] int bars() const;
    void setBars(int bars);

    [[nodiscard]] QVector<double> values() const;

signals:
    void barsChanged();
    void valuesChanged();

#ifdef CAELESTIA_AUDIO_ANALYSIS
protected:
    AudioProcessor* createProcessor() override;
#endif

private:
    int m_bars;
    QVector<double> m_values;

#ifdef CAELESTIA_AUDIO_ANALYSIS
    void updateValues(const QVector<double>& values);
#endif
};

} // namespace caelestia::shell::services
