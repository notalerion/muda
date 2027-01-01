#include "blobinvertedrect.hpp"

#include <qsggeometry.h>

#include <algorithm>
#include <array>

#include "blobgroup.hpp"
#include "blobmaterial.hpp"

namespace caelestia::shell::blobs {

BlobInvertedRect::BlobInvertedRect(QQuickItem* parent)
    : BlobShape(parent) {
    for (const auto signal : { &BlobInvertedRect::borderLeftChanged, &BlobInvertedRect::borderRightChanged,
             &BlobInvertedRect::borderTopChanged, &BlobInvertedRect::borderBottomChanged })
        connect(this, signal, this, [this] {
            if (m_group)
                m_group->markDirty();
        });
}

namespace {

constexpr std::array<quint16, 24> k_frameIndices = {
    0, 1, 4, 1, 5, 4, // top
    1, 2, 5, 2, 6, 5, // right
    2, 3, 6, 3, 7, 6, // bottom
    3, 0, 7, 0, 4, 7, // left
};

} // namespace

QSGNode* BlobInvertedRect::updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data) {
    Q_UNUSED(data);

    if (!m_group) {
        delete oldNode;
        return nullptr;
    }

    const auto pad = static_cast<float>(m_group->smoothing());

    // Compute inner hole boundary in local coords
    // Inset past the inner border edge by 2x smoothing to cover the blend zone
    const float inset = pad * 2.0f;
    const float holeLeft = static_cast<float>(m_borderLeft) + inset;
    const float holeTop = static_cast<float>(m_borderTop) + inset;
    const float holeRight = static_cast<float>(width() - m_borderRight) - inset;
    const float holeBot = static_cast<float>(height() - m_borderBottom) - inset;

    // If the hole is too small or invalid, fall back to full quad
    if (holeLeft >= holeRight || holeTop >= holeBot)
        return BlobShape::updatePaintNode(oldNode, nullptr);

    auto* node = static_cast<QSGGeometryNode*>(oldNode);

    const bool needsRebuild = !node || node->geometry()->vertexCount() != 8;

    if (needsRebuild) {
        delete oldNode;
        node = new QSGGeometryNode;

        auto* geometry =
            new QSGGeometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), 8, 24, QSGGeometry::UnsignedShortType);
        geometry->setDrawingMode(QSGGeometry::DrawTriangles);
        node->setGeometry(geometry);
        node->setFlag(QSGNode::OwnsGeometry);

        std::ranges::copy(k_frameIndices, geometry->indexDataAsUShort());

        auto* material = new BlobMaterial;
        material->setFlag(QSGMaterial::Blending);
        node->setMaterial(material);
        node->setFlag(QSGNode::OwnsMaterial);
    }

    // Outer bounds (local coords)
    const auto x0 = static_cast<float>(m_localPaddedRect.x());
    const auto y0 = static_cast<float>(m_localPaddedRect.y());
    const float x1 = x0 + static_cast<float>(m_localPaddedRect.width());
    const float y1 = y0 + static_cast<float>(m_localPaddedRect.height());
    const float w = x1 - x0;
    const float h = y1 - y0;

    // Update vertex positions and texture coordinates
    auto* v = node->geometry()->vertexDataAsTexturedPoint2D();

    // Outer corners
    v[0].set(x0, y0, 0.0f, 0.0f);
    v[1].set(x1, y0, 1.0f, 0.0f);
    v[2].set(x1, y1, 1.0f, 1.0f);
    v[3].set(x0, y1, 0.0f, 1.0f);
    // Inner corners (hole)
    v[4].set(holeLeft, holeTop, (holeLeft - x0) / w, (holeTop - y0) / h);
    v[5].set(holeRight, holeTop, (holeRight - x0) / w, (holeTop - y0) / h);
    v[6].set(holeRight, holeBot, (holeRight - x0) / w, (holeBot - y0) / h);
    v[7].set(holeLeft, holeBot, (holeLeft - x0) / w, (holeBot - y0) / h);

    node->markDirty(QSGNode::DirtyGeometry);

    updateMaterial(node);

    return node;
}

BlobInvertedRect::~BlobInvertedRect() {
    if (m_group)
        m_group->clearInvertedRect(this);
}

bool BlobInvertedRect::isInvertedRect() const {
    return true;
}

void BlobInvertedRect::registerWithGroup() {
    if (m_group)
        m_group->setInvertedRect(this);
}

void BlobInvertedRect::unregisterFromGroup() {
    if (m_group)
        m_group->clearInvertedRect(this);
}

} // namespace caelestia::shell::blobs
