#pragma once

#include <qhash.h>
#include <qqmlintegration.h>
#include <qquickitem.h>
#include <qvector.h>

#include <array>
#include <cstdint>

#include "lazyviewbase.hpp"

namespace caelestia::shell::components {

// Grid that springs delegate geometry itself; drive step() from a FrameAnimation gated on animating
class LazyGridView : public LazyViewBase {
    Q_OBJECT
    QML_ELEMENT
    QML_ATTACHED(LazyViewAttached)

    // Layout
    Q_PROPERTY(int columns READ columns WRITE setColumns NOTIFY columnsChanged)
    Q_PROPERTY(qreal cellWidth READ cellWidth WRITE setCellWidth NOTIFY cellWidthChanged)
    Q_PROPERTY(qreal rowSpacing MEMBER m_rowSpacing NOTIFY rowSpacingChanged)
    Q_PROPERTY(qreal columnSpacing READ columnSpacing WRITE setColumnSpacing NOTIFY columnSpacingChanged)

    // Resolved layout (read-only)
    Q_PROPERTY(int resolvedColumns READ resolvedColumns NOTIFY resolvedColumnsChanged)
    Q_PROPERTY(qreal resolvedCellWidth READ resolvedCellWidth NOTIFY resolvedCellWidthChanged)

    // Move transition
    Q_PROPERTY(bool animating READ animating NOTIFY animatingChanged)

public:
    explicit LazyGridView(QQuickItem* parent = nullptr);

    static LazyViewAttached* qmlAttachedProperties(QObject* object);

    [[nodiscard]] int columns() const { return m_columns; }
    void setColumns(int columns);

    [[nodiscard]] qreal cellWidth() const { return m_cellWidth; }
    void setCellWidth(qreal width);

    [[nodiscard]] qreal columnSpacing() const { return m_columnSpacing; }
    void setColumnSpacing(qreal spacing);

    [[nodiscard]] int resolvedColumns() const { return m_resolvedColumns; }
    [[nodiscard]] qreal resolvedCellWidth() const { return m_resolvedCellWidth; }

    [[nodiscard]] bool animating() const { return m_animating; }

    // Advances all active springs by dt seconds
    Q_INVOKABLE void step(qreal dt);

signals:
    void columnsChanged();
    void cellWidthChanged();
    void rowSpacingChanged();
    void columnSpacingChanged();
    void resolvedColumnsChanged();
    void resolvedCellWidthChanged();
    void animatingChanged();

protected:
    void relayout() override;
    [[nodiscard]] std::pair<int, int> itemsForSpans(int first, int last) const override;
    [[nodiscard]] qreal delegateWidth() const override { return m_resolvedCellWidth; }
    [[nodiscard]] qreal visibleHeightOf(QQuickItem* item) const override;
    void placeCreatedDelegate(DelegateEntry& entry) override;
    void positionDelegate(DelegateEntry& entry) override;
    void delegateRemoving(DelegateEntry& entry) override;
    void destroyDelegate(DelegateEntry& entry) override;
    void viewWidthChanged(qreal newWidth, qreal oldWidth) override;
    void resetContent() override;
    [[nodiscard]] LazyViewAttached* attachedFor(QQuickItem* item) const override;
    [[nodiscard]] LazyViewAttached* attachedForCreate(QQuickItem* item) const override;

    void componentComplete() override;
    void updatePolish() override;

private:
    // Spring-animated geometry channels
    enum GeomChannel : std::uint8_t {
        GeomX = 0,
        GeomY,
        GeomW,
        GeomH,
        GeomCount,
    };

    using Geometry = std::array<qreal, GeomCount>;

    enum class Phase : std::uint8_t {
        New,
        FromOldSlot,
        Rest,
        Moving,
    };

    struct SpringState {
        std::array<sums::Motion, GeomCount> now;
        Geometry target{};
        Phase phase = Phase::New;
    };

    [[nodiscard]] static Geometry geometryOf(const SpringState& spring);
    static void setStill(SpringState& spring, const Geometry& geom);
    static void applyGeometry(QQuickItem* item, const Geometry& geom);

    // Geometry
    [[nodiscard]] int rowOf(int index) const;
    [[nodiscard]] qreal rowHeightOf(int index) const;
    void updateResolvedColumns();
    [[nodiscard]] Geometry targetGeometry(int index, QQuickItem* item) const;
    [[nodiscard]] Geometry oldSlot(int index, const Geometry& target) const;

    // Transitions
    void setAnimating(bool animating);
    [[nodiscard]] qreal contentHeightTarget() const;
    void updateContentHeightSpring();

    int m_columns = 0;
    qreal m_cellWidth = 0;
    qreal m_rowSpacing = 0;
    qreal m_columnSpacing = 0;

    int m_resolvedColumns = 1;
    qreal m_resolvedCellWidth = 0;

    bool m_animating = false;

    qreal m_contentHeightVel = 0;
    bool m_contentHeightPlaced = false;

    // Pre-resize layout, so reflow-created items spring in from their old slot
    bool m_resizeAnim = false;
    int m_prevColumns = 0;
    qreal m_prevCellWidth = 0;
    QVector<qreal> m_prevRowTops;
    QVector<qreal> m_prevRowHeights;
    int m_createdThisPolish = 0;

    QHash<QQuickItem*, SpringState> m_springs;
};

} // namespace caelestia::shell::components
