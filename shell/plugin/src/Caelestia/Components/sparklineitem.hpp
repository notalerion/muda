#pragma once

#include <qcolor.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qquickpainteditem.h>

#include "core/circularbuffer.hpp"

namespace caelestia::shell::components {

class SparklineItem : public QQuickPaintedItem {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(caelestia::shell::CircularBuffer* line1 READ line1 WRITE setLine1 NOTIFY line1Changed)
    Q_PROPERTY(caelestia::shell::CircularBuffer* line2 READ line2 WRITE setLine2 NOTIFY line2Changed)
    Q_PROPERTY(QColor line1Color MEMBER m_line1Color NOTIFY line1ColorChanged)
    Q_PROPERTY(QColor line2Color MEMBER m_line2Color NOTIFY line2ColorChanged)
    Q_PROPERTY(qreal line1FillAlpha MEMBER m_line1FillAlpha NOTIFY line1FillAlphaChanged)
    Q_PROPERTY(qreal line2FillAlpha MEMBER m_line2FillAlpha NOTIFY line2FillAlphaChanged)
    Q_PROPERTY(qreal maxValue MEMBER m_maxValue NOTIFY maxValueChanged)
    Q_PROPERTY(qreal slideProgress MEMBER m_slideProgress NOTIFY slideProgressChanged)
    Q_PROPERTY(int historyLength MEMBER m_historyLength NOTIFY historyLengthChanged)

public:
    explicit SparklineItem(QQuickItem* parent = nullptr);

    void paint(QPainter* painter) override;

    [[nodiscard]] CircularBuffer* line1() const { return m_line1; }
    void setLine1(CircularBuffer* buffer);

    [[nodiscard]] CircularBuffer* line2() const { return m_line2; }
    void setLine2(CircularBuffer* buffer);

signals:
    void line1Changed();
    void line2Changed();
    void line1ColorChanged();
    void line2ColorChanged();
    void line1FillAlphaChanged();
    void line2FillAlphaChanged();
    void maxValueChanged();
    void slideProgressChanged();
    void historyLengthChanged();

private:
    void drawLine(QPainter* painter, CircularBuffer* buffer, const QColor& color, qreal fillAlpha);
    void connectBuffer(CircularBuffer* buffer);

    CircularBuffer* m_line1 = nullptr;
    CircularBuffer* m_line2 = nullptr;
    QColor m_line1Color;
    QColor m_line2Color;
    qreal m_line1FillAlpha = 0.15;
    qreal m_line2FillAlpha = 0.2;
    qreal m_maxValue = 1024.0;
    qreal m_slideProgress = 0.0;
    int m_historyLength = 30;
};

} // namespace caelestia::shell::components
