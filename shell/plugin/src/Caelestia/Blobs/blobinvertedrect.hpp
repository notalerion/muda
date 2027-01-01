#pragma once

#include <qqmlengine.h>

#include "blobshape.hpp"

namespace caelestia::shell::blobs {

class BlobInvertedRect : public BlobShape {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal borderLeft MEMBER m_borderLeft NOTIFY borderLeftChanged)
    Q_PROPERTY(qreal borderRight MEMBER m_borderRight NOTIFY borderRightChanged)
    Q_PROPERTY(qreal borderTop MEMBER m_borderTop NOTIFY borderTopChanged)
    Q_PROPERTY(qreal borderBottom MEMBER m_borderBottom NOTIFY borderBottomChanged)

public:
    explicit BlobInvertedRect(QQuickItem* parent = nullptr);
    ~BlobInvertedRect() override;

    [[nodiscard]] qreal borderLeft() const { return m_borderLeft; }

    [[nodiscard]] qreal borderRight() const { return m_borderRight; }

    [[nodiscard]] qreal borderTop() const { return m_borderTop; }

    [[nodiscard]] qreal borderBottom() const { return m_borderBottom; }

signals:
    void borderLeftChanged();
    void borderRightChanged();
    void borderTopChanged();
    void borderBottomChanged();

protected:
    [[nodiscard]] bool isInvertedRect() const override;

    QSGNode* updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData* data) override;

    void registerWithGroup() override;
    void unregisterFromGroup() override;

private:

    qreal m_borderLeft = 0;
    qreal m_borderRight = 0;
    qreal m_borderTop = 0;
    qreal m_borderBottom = 0;
};

} // namespace caelestia::shell::blobs
