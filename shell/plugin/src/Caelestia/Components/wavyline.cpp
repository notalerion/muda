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
    const int xStart = static_cast<int>(m_lineWidth / 2);
    if (xStart > drawEnd)
        return;

    const int step = (m_frequency > 0 && len / m_frequency >= 16.0) ? 2 : 1;
    const auto omega = m_frequency * 2 * M_PI / len;
    const auto theta0 = omega * (xStart + m_startX) + phase;
    const auto dTheta = omega * step;
    auto sinT = qSin(theta0);
    auto cosT = qCos(theta0);
    const auto dSin = qSin(dTheta);
    const auto dCos = qCos(dTheta);

    QPainterPath path;
    path.moveTo(xStart, centerY + amplitude * sinT);

    int lastX = xStart;
    for (int x = xStart + step; x <= drawEnd; x += step) {
        const auto nextSin = sinT * dCos + cosT * dSin;
        const auto nextCos = cosT * dCos - sinT * dSin;
        sinT = nextSin;
        cosT = nextCos;
        path.lineTo(x, centerY + amplitude * sinT);
        lastX = x;
    }
    if (drawEnd > lastX)
        path.lineTo(drawEnd, centerY + amplitude * qSin(omega * (drawEnd + m_startX) + phase));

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
    const auto dPhi = (m_frequency * 2 * M_PI * radius * dTheta) / len;
    const auto phi0 = m_frequency * 2 * M_PI * m_startX / len + phase;

    auto sinTh = qSin(m_startAngleRad);
    auto cosTh = qCos(m_startAngleRad);
    const auto dSinTh = qSin(dTheta);
    const auto dCosTh = qCos(dTheta);

    auto sinPh = qSin(phi0);
    auto cosPh = qCos(phi0);
    const auto dSinPh = qSin(dPhi);
    const auto dCosPh = qCos(dPhi);

    QPainterPath path;
    const auto r0 = radius + amplitude * sinPh;
    path.moveTo(cx + r0 * cosTh, cy + r0 * sinTh);

    for (int i = 1; i <= segments; ++i) {
        const auto nextSinPh = sinPh * dCosPh + cosPh * dSinPh;
        const auto nextCosPh = cosPh * dCosPh - sinPh * dSinPh;
        sinPh = nextSinPh;
        cosPh = nextCosPh;

        const auto nextSinTh = sinTh * dCosTh + cosTh * dSinTh;
        const auto nextCosTh = cosTh * dCosTh - sinTh * dSinTh;
        sinTh = nextSinTh;
        cosTh = nextCosTh;

        const auto r = radius + amplitude * sinPh;
        path.lineTo(cx + r * cosTh, cy + r * sinTh);
    }

    painter->drawPath(path);
}

} // namespace caelestia::shell::components
