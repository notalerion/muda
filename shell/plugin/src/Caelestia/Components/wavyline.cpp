#include "wavyline.hpp"

#include <qpainter.h>
#include <qpainterpath.h>

namespace caelestia::shell::components {

WavyLine::WavyLine(QQuickItem* parent)
    : QQuickPaintedItem(parent)
    , m_lineWidth(4)
    , m_amplitudeMultiplier(0.5)
    , m_frequency(6)
    , m_startX(0)
    , m_fullLength(0)
    , m_color(Qt::white)
    , m_waveProgress(0)
    , m_pathType(PathType::Linear)
    , m_startAngle(0)
    , m_fullAngle(360)
    , m_radius(-1)
    , m_value(1)
    , m_startAngleRad(0)
    , m_fullAngleRad(2 * M_PI) {
    for (const auto signal : {
             &WavyLine::lineWidthChanged, &WavyLine::startXChanged, &WavyLine::fullLengthChanged,
             &WavyLine::colorChanged, &WavyLine::waveProgressChanged, &WavyLine::pathTypeChanged,
             &WavyLine::radiusChanged
         })
        connect(this, signal, this, [this] {
            update();
        });
    setAntialiasing(true);
}

void WavyLine::setAmplitudeMultiplier(qreal amplitudeMultiplier) {
    if (!qFuzzyCompare(m_amplitudeMultiplier + 1.0, amplitudeMultiplier + 1.0)) {
        m_amplitudeMultiplier = amplitudeMultiplier;
        emit amplitudeMultiplierChanged();
        update();
    }
}

void WavyLine::setFrequency(int frequency) {
    if (m_frequency != frequency) {
        m_frequency = frequency;
        emit frequencyChanged();
        update();
    }
}

void WavyLine::setStartAngle(qreal startAngle) {
    if (!qFuzzyCompare(m_startAngle + 1.0, startAngle + 1.0)) {
        m_startAngle = startAngle;
        m_startAngleRad = startAngle * M_PI / 180.0;
        emit startAngleChanged();
        update();
    }
}

void WavyLine::setFullAngle(qreal fullAngle) {
    if (!qFuzzyCompare(m_fullAngle + 1.0, fullAngle + 1.0)) {
        m_fullAngle = fullAngle;
        m_fullAngleRad = fullAngle * M_PI / 180.0;
        emit fullAngleChanged();
        update();
    }
}

void WavyLine::setValue(qreal value) {
    if (!qFuzzyCompare(m_value + 1.0, value + 1.0)) {
        m_value = value;
        emit valueChanged();
        update();
    }
}

void WavyLine::paint(QPainter* painter) {
    painter->setRenderHint(QPainter::Antialiasing);
    painter->setPen(QPen(m_color, m_lineWidth, Qt::SolidLine, Qt::RoundCap));

    if (m_pathType == PathType::Arc) {
        paintArc(painter);
    } else {
        paintLinear(painter);
    }
}

void WavyLine::paintLinear(QPainter* painter) {
    const auto amplitude = m_lineWidth * m_amplitudeMultiplier;
    const auto phase = m_waveProgress * 2 * M_PI;
    const auto centerY = height() / 2;
    const auto len = m_fullLength > 0 ? m_fullLength : 1;
    const auto start = m_lineWidth / 2.0;
    const auto fullEnd = width() - m_lineWidth / 2.0;
    const auto drawEnd = start + (fullEnd - start) * m_value;

    QPainterPath path;
    bool first = true;

    for (int x = m_lineWidth / 2; x <= drawEnd; ++x) {
        const auto theta = m_frequency * 2 * M_PI * (x + m_startX) / len + phase;
        const auto waveY = centerY + amplitude * qSin(theta);
        if (first) {
            path.moveTo(x, waveY);
            first = false;
        } else {
            path.lineTo(x, waveY);
        }
    }

    painter->drawPath(path);
}

void WavyLine::paintArc(QPainter* painter) {
    if (m_fullAngleRad <= 0) {
        return;
    }

    const auto amplitude = m_lineWidth * m_amplitudeMultiplier;
    const auto cx = width() / 2.0;
    const auto cy = height() / 2.0;
    const auto radius = m_radius > 0 ? m_radius : (qMin(width(), height()) - m_lineWidth - 2 * amplitude) / 2.0;

    if (radius <= 0) {
        return;
    }

    const auto phase = m_waveProgress * 2 * M_PI;
    const auto arcLen = radius * m_fullAngleRad;
    const auto len = m_fullLength > 0 ? m_fullLength : arcLen;
    const auto drawAngleRad = m_fullAngleRad * m_value;

    if (drawAngleRad <= 0) {
        return;
    }

    const auto segments = qMax(64, qCeil(radius * drawAngleRad));
    const auto dTheta = drawAngleRad / segments;

    QPainterPath path;

    for (int i = 0; i <= segments; ++i) {
        const auto theta = m_startAngleRad + i * dTheta;
        const auto s = i * dTheta * radius;
        const auto phi = m_frequency * 2 * M_PI * (s + m_startX) / len + phase;
        const auto r = radius + amplitude * qSin(phi);
        const auto px = cx + r * qCos(theta);
        const auto py = cy + r * qSin(theta);
        if (i == 0) {
            path.moveTo(px, py);
        } else {
            path.lineTo(px, py);
        }
    }

    painter->drawPath(path);
}

} // namespace caelestia::shell::components
