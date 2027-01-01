#pragma once

#include <qqmlintegration.h>
#include <qquickpainteditem.h>

namespace caelestia::shell::components {

class WavyLine : public QQuickPaintedItem {
    Q_OBJECT
    QML_NAMED_ELEMENT(WavyLine)

    Q_PROPERTY(int lineWidth MEMBER m_lineWidth NOTIFY lineWidthChanged FINAL)
    Q_PROPERTY(qreal amplitudeMultiplier READ amplitudeMultiplier WRITE setAmplitudeMultiplier NOTIFY
            amplitudeMultiplierChanged FINAL)
    Q_PROPERTY(int frequency READ frequency WRITE setFrequency NOTIFY frequencyChanged FINAL)
    Q_PROPERTY(qreal startX MEMBER m_startX NOTIFY startXChanged FINAL)
    Q_PROPERTY(qreal fullLength MEMBER m_fullLength NOTIFY fullLengthChanged FINAL)
    Q_PROPERTY(QColor color MEMBER m_color NOTIFY colorChanged FINAL)
    Q_PROPERTY(qreal waveProgress MEMBER m_waveProgress NOTIFY waveProgressChanged FINAL)
    Q_PROPERTY(PathType pathType MEMBER m_pathType NOTIFY pathTypeChanged FINAL)
    Q_PROPERTY(qreal startAngle READ startAngle WRITE setStartAngle NOTIFY startAngleChanged FINAL)
    Q_PROPERTY(qreal fullAngle READ fullAngle WRITE setFullAngle NOTIFY fullAngleChanged FINAL)
    Q_PROPERTY(qreal radius MEMBER m_radius NOTIFY radiusChanged FINAL)
    Q_PROPERTY(qreal value READ value WRITE setValue NOTIFY valueChanged FINAL)

public:
    enum class PathType : quint8 {
        Linear,
        Arc,
    };
    Q_ENUM(PathType)

    explicit WavyLine(QQuickItem* parent = nullptr);

    [[nodiscard]] qreal amplitudeMultiplier() const { return m_amplitudeMultiplier; }
    void setAmplitudeMultiplier(qreal amplitudeMultiplier);

    [[nodiscard]] int frequency() const { return m_frequency; }
    void setFrequency(int frequency);

    [[nodiscard]] QColor color() const { return m_color; }

    [[nodiscard]] qreal startAngle() const { return m_startAngle; }
    void setStartAngle(qreal startAngle);

    [[nodiscard]] qreal fullAngle() const { return m_fullAngle; }
    void setFullAngle(qreal fullAngle);

    [[nodiscard]] qreal radius() const { return m_radius; }

    [[nodiscard]] qreal value() const { return m_value; }
    void setValue(qreal value);

    void paint(QPainter* painter) override;

signals:
    void lineWidthChanged();
    void amplitudeMultiplierChanged();
    void frequencyChanged();
    void startXChanged();
    void fullLengthChanged();
    void colorChanged();
    void waveProgressChanged();
    void pathTypeChanged();
    void startAngleChanged();
    void fullAngleChanged();
    void radiusChanged();
    void valueChanged();

private:
    void paintLinear(QPainter* painter);
    void paintArc(QPainter* painter);

    int m_lineWidth;
    qreal m_amplitudeMultiplier;
    int m_frequency;
    qreal m_startX;
    qreal m_fullLength;
    QColor m_color;
    qreal m_waveProgress;
    PathType m_pathType;
    qreal m_startAngle;
    qreal m_fullAngle;
    qreal m_radius;
    qreal m_value;
    qreal m_startAngleRad;
    qreal m_fullAngleRad;
};

} // namespace caelestia::shell::components
