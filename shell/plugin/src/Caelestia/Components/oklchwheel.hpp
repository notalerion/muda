#pragma once

#include <qqmlintegration.h>
#include <qquickitem.h>
#include <qsgmaterial.h>
#include <qsgmaterialshader.h>
#include <qsgnode.h>

namespace caelestia::shell::components {

class OklchWheel : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(qreal ringWidth MEMBER m_ringWidth NOTIFY ringWidthChanged)
    Q_PROPERTY(qreal gap MEMBER m_gap NOTIFY gapChanged)
    Q_PROPERTY(qreal hue MEMBER m_hue NOTIFY hueChanged)
    Q_PROPERTY(qreal cornerRadius MEMBER m_cornerRadius NOTIFY cornerRadiusChanged)
    Q_PROPERTY(qreal outerRadius READ outerRadius NOTIFY outerRadiusChanged)
    Q_PROPERTY(qreal ringLightness READ ringLightness CONSTANT)
    Q_PROPERTY(qreal ringChroma READ ringChroma CONSTANT)

public:
    explicit OklchWheel(QQuickItem* parent = nullptr);

    [[nodiscard]] qreal outerRadius() const { return m_outerRadius; }
    [[nodiscard]] static qreal ringLightness();
    [[nodiscard]] static qreal ringChroma();

signals:
    void ringWidthChanged();
    void gapChanged();
    void hueChanged();
    void cornerRadiusChanged();
    void outerRadiusChanged();

protected:
    QSGNode* updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data) override;
    void geometryChange(const QRectF& newGeometry, const QRectF& oldGeometry) override;

private:
    static constexpr qreal k_ringLightness = 0.72;
    static constexpr qreal k_ringChroma = 0.11;


    qreal m_ringWidth = 16;
    qreal m_gap = 8;
    qreal m_hue = 0;
    qreal m_cornerRadius = 8;
    qreal m_outerRadius = 0;
};

class OklchWheelMaterial : public QSGMaterial {
public:
    [[nodiscard]] QSGMaterialType* type() const override;
    [[nodiscard]] QSGMaterialShader* createShader(QSGRendererInterface::RenderMode mode) const override;
    int compare(const QSGMaterial* other) const override;

    // Laid out as in the shader's uniform block, after the matrix and opacity
    float m_size[2] = {};
    float m_ringWidth = 0;
    float m_gap = 0;
    float m_hue = 0;
    float m_cornerRadius = 0;
    float m_outerRadius = 0;
    float m_ringLightness = 0;
    float m_ringChroma = 0;
};

class OklchWheelMaterialShader : public QSGMaterialShader {
public:
    OklchWheelMaterialShader();

    bool updateUniformData(RenderState& state, QSGMaterial* newMaterial, QSGMaterial* oldMaterial) override;
};

} // namespace caelestia::shell::components
