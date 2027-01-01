#include "sparklineitem.hpp"

#include <qpainter.h>
#include <qpainterpath.h>
#include <qpen.h>

namespace caelestia::shell::components {

SparklineItem::SparklineItem(QQuickItem* parent)
    : QQuickPaintedItem(parent) {
    for (const auto signal : {
             &SparklineItem::line1ColorChanged, &SparklineItem::line2ColorChanged,
             &SparklineItem::line1FillAlphaChanged, &SparklineItem::line2FillAlphaChanged,
             &SparklineItem::maxValueChanged, &SparklineItem::slideProgressChanged,
             &SparklineItem::historyLengthChanged
         })
        connect(this, signal, this, [this] {
            update();
        });
    setAntialiasing(true);
}

void SparklineItem::paint(QPainter* painter) {
    const bool has1 = m_line1 && m_line1->count() >= 2;
    const bool has2 = m_line2 && m_line2->count() >= 2;
    if (!has1 && !has2)
        return;

    painter->setRenderHint(QPainter::Antialiasing, true);

    // Draw line1 first (behind), then line2 (in front)
    if (has1)
        drawLine(painter, m_line1, m_line1Color, m_line1FillAlpha);
    if (has2)
        drawLine(painter, m_line2, m_line2Color, m_line2FillAlpha);
}

void SparklineItem::drawLine(QPainter* painter, CircularBuffer* buffer, const QColor& color, qreal fillAlpha) {
    if (m_historyLength < 2)
        return;

    const qreal w = width();
    const qreal h = height();
    const int len = buffer->count();
    const qreal stepX = w / static_cast<qreal>(m_historyLength - 1);
    const qreal startX = w - (len - 1) * stepX - stepX * m_slideProgress + stepX;

    // Build line path
    QPainterPath linePath;
    linePath.moveTo(startX, h - (buffer->at(0) / m_maxValue) * h);
    for (int i = 1; i < len; ++i) {
        const qreal x = startX + i * stepX;
        const qreal y = h - (buffer->at(i) / m_maxValue) * h;
        linePath.lineTo(x, y);
    }

    // Stroke the line
    QPen pen(color, 2);
    pen.setCapStyle(Qt::RoundCap);
    pen.setJoinStyle(Qt::RoundJoin);
    painter->setPen(pen);
    painter->setBrush(Qt::NoBrush);
    painter->drawPath(linePath);

    // Fill under the line
    QPainterPath fillPath = linePath;
    fillPath.lineTo(startX + (len - 1) * stepX, h);
    fillPath.lineTo(startX, h);
    fillPath.closeSubpath();

    QColor fillColor = color;
    fillColor.setAlphaF(static_cast<float>(fillAlpha));
    painter->setPen(Qt::NoPen);
    painter->setBrush(fillColor);
    painter->drawPath(fillPath);
}

void SparklineItem::connectBuffer(CircularBuffer* buffer) {
    if (!buffer)
        return;

    connect(buffer, &CircularBuffer::valuesChanged, this, [this] {
        update();
    });
    connect(buffer, &QObject::destroyed, this, [this, buffer] {
        if (m_line1 == buffer) {
            m_line1 = nullptr;
            emit line1Changed();
        }
        if (m_line2 == buffer) {
            m_line2 = nullptr;
            emit line2Changed();
        }
        update();
    });
}

void SparklineItem::setLine1(CircularBuffer* buffer) {
    if (m_line1 == buffer)
        return;
    if (m_line1)
        disconnect(m_line1, nullptr, this, nullptr);
    m_line1 = buffer;
    connectBuffer(buffer);
    emit line1Changed();
    update();
}

void SparklineItem::setLine2(CircularBuffer* buffer) {
    if (m_line2 == buffer)
        return;
    if (m_line2)
        disconnect(m_line2, nullptr, this, nullptr);
    m_line2 = buffer;
    connectBuffer(buffer);
    emit line2Changed();
    update();
}

} // namespace caelestia::shell::components
