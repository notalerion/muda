#pragma once

#include <qelapsedtimer.h>
#include <qpointer.h>
#include <qqmlengine.h>
#include <qqmllist.h>

#include "blobshape.hpp"

namespace caelestia::shell::blobs {

class BlobRect : public BlobShape {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal stiffness MEMBER m_stiffness NOTIFY stiffnessChanged)
    Q_PROPERTY(qreal damping MEMBER m_damping NOTIFY dampingChanged)
    Q_PROPERTY(qreal deformScale MEMBER m_deformScale NOTIFY deformScaleChanged)
    Q_PROPERTY(QQmlListProperty<caelestia::shell::blobs::BlobRect> exclude READ exclude NOTIFY excludeChanged)
    Q_PROPERTY(qreal topLeftRadius MEMBER m_topLeftRadius NOTIFY topLeftRadiusChanged)
    Q_PROPERTY(qreal topRightRadius MEMBER m_topRightRadius NOTIFY topRightRadiusChanged)
    Q_PROPERTY(qreal bottomLeftRadius MEMBER m_bottomLeftRadius NOTIFY bottomLeftRadiusChanged)
    Q_PROPERTY(qreal bottomRightRadius MEMBER m_bottomRightRadius NOTIFY bottomRightRadiusChanged)

public:
    explicit BlobRect(QQuickItem* parent = nullptr);
    ~BlobRect() override;

    QQmlListProperty<BlobRect> exclude();

signals:
    void stiffnessChanged();
    void dampingChanged();
    void deformScaleChanged();
    void excludeChanged();
    void topLeftRadiusChanged();
    void topRightRadiusChanged();
    void bottomLeftRadiusChanged();
    void bottomRightRadiusChanged();

protected:
    void updatePolish() override;
    void updatePhysics() override;

    [[nodiscard]] bool isExcluded(const BlobShape* other) const override;
    void cornerRadii(float out[4]) const override;

private:
    void checkAtRest(float speed);
    void comeToRest();

    // Physics state
    QPointF m_prevScenePos;
    QElapsedTimer m_elapsed;
    bool m_physicsActive = false;
    bool m_hasPrevPos = false;

    // Symmetric 2x2 deformation matrix components (3 independent: m00, m01,
    // m11) Rest state is identity: m00=1, m01=0, m11=1
    float m_dm00 = 1.0f;
    float m_dm01 = 0.0f;
    float m_dm11 = 1.0f;

    // Spring velocities for each component
    float m_dmVel00 = 0.0f;
    float m_dmVel01 = 0.0f;
    float m_dmVel11 = 0.0f;

    qreal m_stiffness = 200.0;
    qreal m_damping = 16.0;
    qreal m_deformScale = 0.0005;

    qreal m_topLeftRadius = -1;
    qreal m_topRightRadius = -1;
    qreal m_bottomLeftRadius = -1;
    qreal m_bottomRightRadius = -1;

    QList<QPointer<BlobRect>> m_exclude;

    static void excludeAppend(QQmlListProperty<BlobRect>* prop, BlobRect* rect);
    static qsizetype excludeCount(QQmlListProperty<BlobRect>* prop);
    static BlobRect* excludeAt(QQmlListProperty<BlobRect>* prop, qsizetype index);
    static void excludeClear(QQmlListProperty<BlobRect>* prop);
};

} // namespace caelestia::shell::blobs
