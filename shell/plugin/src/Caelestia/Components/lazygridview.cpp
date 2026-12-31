#include "lazygridview.hpp"

#include <algorithm>
#include <cmath>
#include <ranges>

namespace {

// Width is quantized so implicitHeight bound to width does not chase the spring and jitter
constexpr qreal k_widthStep = 0.2;

qreal quantizeWidth(qreal w) {
    return std::round(w / k_widthStep) * k_widthStep;
}

bool sameGeometry(const std::array<qreal, 4>& a, const std::array<qreal, 4>& b) {
    return std::ranges::equal(a, b, [](qreal x, qreal y) {
        return qFuzzyCompare(x + 1.0, y + 1.0);
    });
}

} // namespace

namespace caelestia::shell::components {

// --- LazyGridView ---

LazyGridView::LazyGridView(QQuickItem* parent)
    : LazyViewBase(parent) {}

LazyViewAttached* LazyGridView::qmlAttachedProperties(QObject* object) {
    return new LazyViewAttached(object);
}

LazyViewAttached* LazyGridView::attachedFor(QQuickItem* item) const {
    return qobject_cast<LazyViewAttached*>(qmlAttachedPropertiesObject<LazyGridView>(item, false));
}

LazyViewAttached* LazyGridView::attachedForCreate(QQuickItem* item) const {
    return qobject_cast<LazyViewAttached*>(qmlAttachedPropertiesObject<LazyGridView>(item, true));
}

// --- Layout properties ---

int LazyGridView::columns() const {
    return m_columns;
}

void LazyGridView::setColumns(int columns) {
    if (m_columns == columns)
        return;
    m_columns = columns;
    emit columnsChanged();
    updateResolvedColumns();
    requestLayout();
}

qreal LazyGridView::cellWidth() const {
    return m_cellWidth;
}

void LazyGridView::setCellWidth(qreal width) {
    if (qFuzzyCompare(m_cellWidth, width))
        return;
    m_cellWidth = width;
    emit cellWidthChanged();
    updateResolvedColumns();
    requestLayout();
}

qreal LazyGridView::rowSpacing() const {
    return m_rowSpacing;
}

void LazyGridView::setRowSpacing(qreal spacing) {
    if (qFuzzyCompare(m_rowSpacing, spacing))
        return;
    m_rowSpacing = spacing;
    emit rowSpacingChanged();
    requestLayout();
}

qreal LazyGridView::columnSpacing() const {
    return m_columnSpacing;
}

void LazyGridView::setColumnSpacing(qreal spacing) {
    if (qFuzzyCompare(m_columnSpacing, spacing))
        return;
    m_columnSpacing = spacing;
    emit columnSpacingChanged();
    updateResolvedColumns();
    requestLayout();
}

int LazyGridView::resolvedColumns() const {
    return m_resolvedColumns;
}

qreal LazyGridView::resolvedCellWidth() const {
    return m_resolvedCellWidth;
}

bool LazyGridView::animating() const {
    return m_animating;
}

void LazyGridView::setAnimating(bool animating) {
    if (m_animating == animating)
        return;
    m_animating = animating;
    emit animatingChanged();
}

// --- QQuickItem overrides ---

void LazyGridView::componentComplete() {
    updateResolvedColumns();
    LazyViewBase::componentComplete();
}

void LazyGridView::viewWidthChanged(qreal newWidth, qreal oldWidth) {
    Q_UNUSED(newWidth)

    // Held until the reflow's creates finish; skipped on the initial layout
    if (oldWidth > 0 && !m_resizeAnim) {
        m_prevColumns = m_resolvedColumns;
        m_prevCellWidth = m_resolvedCellWidth;
        m_prevRowTops = m_spans.tops;
        m_prevRowHeights = m_spanHeights;
        m_resizeAnim = true;
    }
    updateResolvedColumns();
}

void LazyGridView::updatePolish() {
    m_createdThisPolish = 0;
    LazyViewBase::updatePolish();

    // Reflow done once nothing more is created
    if (m_resizeAnim && m_createdThisPolish == 0) {
        m_resizeAnim = false;
        m_prevRowTops.clear();
        m_prevRowHeights.clear();
    }
}

// --- Geometry ---

void LazyGridView::updateResolvedColumns() {
    int cols;
    qreal cw;

    if (m_columns > 0) {
        // Fixed column count; cells stretch to fill the available width.
        cols = m_columns;
        const qreal avail = width() - m_columnSpacing * (cols - 1);
        cw = std::max(0.0, avail / cols);
    } else if (m_cellWidth > 0) {
        // Derived here, not bound externally, so columns and cell width change in one pass
        cols = std::max(1, static_cast<int>(std::floor((width() + m_columnSpacing) / (m_cellWidth + m_columnSpacing))));
        cw = m_cellWidth;
    } else {
        cols = 1;
        cw = width();
    }

    if (cols != m_resolvedColumns) {
        m_resolvedColumns = cols;
        emit resolvedColumnsChanged();
    }
    if (!qFuzzyCompare(m_resolvedCellWidth + 1.0, cw + 1.0)) {
        m_resolvedCellWidth = cw;
        emit resolvedCellWidthChanged();
    }
}

void LazyGridView::relayout() {
    const int count = static_cast<int>(m_layout.size());

    QVector<qreal> heights(count == 0 ? 0 : rowOf(count - 1) + 1, 0);
    for (int i = 0; i < count; ++i)
        heights[rowOf(i)] = std::max(heights[rowOf(i)], layoutHeightAt(i));
    setSpans(std::move(heights), m_rowSpacing);

    for (int i = 0; i < count; ++i)
        m_layout[i].top = m_spans.tops[rowOf(i)];

    updateContentHeightSpring();
}

qreal LazyGridView::contentHeightTarget() const {
    return std::max(layoutHeight(), dyingExtent());
}

void LazyGridView::updateContentHeightSpring() {
    const qreal target = contentHeightTarget();

    if (!m_contentHeightPlaced) {
        m_contentHeightPlaced = true;
        m_contentHeightVel = 0;
        setContentHeight(target);
        return;
    }

    if (!qFuzzyCompare(contentHeight() + 1.0, target + 1.0))
        setAnimating(true);
}

std::pair<int, int> LazyGridView::itemsForSpans(int first, int last) const {
    const int cols = std::max(1, m_resolvedColumns);
    return { first * cols, std::min(static_cast<int>(m_layout.size()) - 1, (last + 1) * cols - 1) };
}

int LazyGridView::rowOf(int index) const {
    return index / std::max(1, m_resolvedColumns);
}

qreal LazyGridView::rowHeightOf(int index) const {
    return std::max(0.0, m_spanHeights.value(rowOf(index)));
}

qreal LazyGridView::delegateWidth() const {
    return m_resolvedCellWidth;
}

qreal LazyGridView::visibleHeightOf(QQuickItem* item) const {
    return item ? item->height() : 0;
}

// Height target is the row height; rows derive from implicit height so setHeight cannot feed back
LazyGridView::Geometry LazyGridView::targetGeometry(int index, QQuickItem* item) const {
    const qreal rowH = rowHeightOf(index);
    return {
        (index % std::max(1, m_resolvedColumns)) * (m_resolvedCellWidth + m_columnSpacing),
        m_layout[index].top,
        m_resolvedCellWidth,
        rowH > 0 ? rowH : delegateHeight(item),
    };
}

LazyGridView::Geometry LazyGridView::oldSlot(int index, const Geometry& target) const {
    const int row = index / m_prevColumns;
    const int column = index % m_prevColumns;
    const qreal height = m_prevRowHeights.value(row);
    return {
        column * (m_prevCellWidth + m_columnSpacing),
        m_prevRowTops.value(row, row * (effectiveEstimatedHeight() + m_rowSpacing)),
        m_prevCellWidth > 0 ? m_prevCellWidth : target[GeomW],
        height > 0 ? height : target[GeomH],
    };
}

LazyGridView::Geometry LazyGridView::geometryOf(const SpringState& spring) {
    Geometry geom;
    std::ranges::transform(spring.now, geom.begin(), &sums::Motion::value);
    return geom;
}

void LazyGridView::setStill(SpringState& spring, const Geometry& geom) {
    std::ranges::transform(geom, spring.now.begin(), [](qreal value) {
        return sums::Motion{ .value = value };
    });
}

void LazyGridView::applyGeometry(QQuickItem* item, const Geometry& geom) {
    item->setX(geom[GeomX]);
    item->setY(geom[GeomY]);
    item->setWidth(quantizeWidth(geom[GeomW]));
    item->setHeight(geom[GeomH]);
}

// --- Transitions ---

void LazyGridView::step(qreal dt) {
    if (dt <= 0)
        return;
    // Clamp to avoid instability after a stall (e.g. a dropped frame).
    dt = std::min(dt, 1.0 / 30.0);

    bool anyActive = false;
    for (auto it = m_springs.begin(); it != m_springs.end(); ++it) {
        auto& spring = it.value();
        if (spring.phase != Phase::Moving)
            continue;

        bool allSettled = true;
        for (int i = 0; i < GeomCount; ++i) {
            spring.now[i] = sums::sprung(spring.now[i], spring.target[i], dt);
            allSettled = allSettled && sums::settled(spring.now[i], spring.target[i]);
        }

        if (allSettled) {
            setStill(spring, spring.target);
            spring.phase = Phase::Rest;
        } else {
            anyActive = true;
        }

        applyGeometry(it.key(), geometryOf(spring));
    }

    // Content height springs too so a bound implicitHeight animates
    if (m_contentHeightPlaced) {
        const qreal target = contentHeightTarget();
        sums::Motion height{ .value = contentHeight(), .velocity = m_contentHeightVel };
        if (!sums::settled(height, target))
            height = sums::sprung(height, target, dt);
        if (sums::settled(height, target))
            height = { .value = target };
        else
            anyActive = true;
        m_contentHeightVel = height.velocity;
        setContentHeight(height.value);
    }

    if (!anyActive)
        setAnimating(false);
}

// --- Delegates ---

void LazyGridView::placeCreatedDelegate(DelegateEntry& entry) {
    const auto target = targetGeometry(entry.modelIndex, entry.item);
    const auto start = m_resizeAnim && m_prevColumns > 0 ? oldSlot(entry.modelIndex, target) : target;

    SpringState spring;
    spring.phase = sameGeometry(start, target) ? Phase::New : Phase::FromOldSlot;
    setStill(spring, start);

    applyGeometry(entry.item, start);
    m_springs.insert(entry.item, spring);
    ++m_createdThisPolish;
}

void LazyGridView::positionDelegate(DelegateEntry& entry) {
    auto* item = entry.item;
    const int index = entry.modelIndex;
    if (!item || index < 0 || index >= static_cast<int>(m_layout.size()))
        return;

    const auto springIt = m_springs.find(item);
    if (springIt == m_springs.end())
        return;
    auto& spring = springIt.value();
    const auto target = targetGeometry(index, item);

    if (spring.phase == Phase::New) {
        spring.target = target;
        setStill(spring, target);
        spring.phase = Phase::Rest;
        applyGeometry(item, target);
        return;
    }

    if (spring.phase == Phase::Rest) {
        if (sameGeometry(spring.target, target))
            return;
        setStill(spring, { item->x(), item->y(), item->width(), item->height() });
    }

    spring.target = target;
    spring.phase = Phase::Moving;
    setAnimating(true);
}

// Stop the move spring so the item holds position while animating out
void LazyGridView::delegateRemoving(DelegateEntry& entry) {
    m_springs.remove(entry.item);
}

void LazyGridView::destroyDelegate(DelegateEntry& entry) {
    m_springs.remove(entry.item);
    LazyViewBase::destroyDelegate(entry);
}

void LazyGridView::resetContent() {
    LazyViewBase::resetContent();

    m_springs.clear();
    m_resizeAnim = false;
    m_prevRowTops.clear();
    m_prevRowHeights.clear();

    // Snap rather than animate from torn-down content
    m_contentHeightPlaced = false;
    m_contentHeightVel = 0;

    relayout();
}

} // namespace caelestia::shell::components
