#include "lazylistview.hpp"

#include <algorithm>

namespace caelestia::shell::components {

// --- LazyListViewAttached ---

LazyListViewAttached::LazyListViewAttached(QObject* parent)
    : LazyViewAttached(parent) {}

qreal LazyListViewAttached::visibleHeight() const {
    return m_visibleHeight;
}

void LazyListViewAttached::setVisibleHeight(qreal height) {
    if (qFuzzyCompare(m_visibleHeight + 1.0, height + 1.0))
        return;
    m_visibleHeight = height;
    emit visibleHeightChanged();
}

qreal LazyListViewAttached::layoutY() const {
    return m_layoutY;
}

void LazyListViewAttached::setLayoutY(qreal y) {
    if (qFuzzyCompare(m_layoutY + 1.0, y + 1.0))
        return;
    m_layoutY = y;
    emit layoutYChanged();
}

// --- LazyListView ---

LazyListView::LazyListView(QQuickItem* parent)
    : LazyViewBase(parent) {}

LazyListViewAttached* LazyListView::qmlAttachedProperties(QObject* object) {
    return new LazyListViewAttached(object);
}

LazyListViewAttached* LazyListView::listAttachedFor(QQuickItem* item) {
    return qobject_cast<LazyListViewAttached*>(qmlAttachedPropertiesObject<LazyListView>(item, false));
}

LazyViewAttached* LazyListView::attachedFor(QQuickItem* item) const {
    return listAttachedFor(item);
}

LazyViewAttached* LazyListView::attachedForCreate(QQuickItem* item) const {
    return qobject_cast<LazyListViewAttached*>(qmlAttachedPropertiesObject<LazyListView>(item, true));
}

qreal LazyListView::spacing() const {
    return m_spacing;
}

void LazyListView::setSpacing(qreal spacing) {
    if (qFuzzyCompare(m_spacing, spacing))
        return;
    m_spacing = spacing;
    emit spacingChanged();
    requestLayout();
}

// --- Sizing ---

qreal LazyListView::delegateWidth() const {
    return width();
}

qreal LazyListView::visibleHeightOf(QQuickItem* item) const {
    if (!item)
        return 0;

    const auto* attached = listAttachedFor(item);
    if (attached && attached->visibleHeight() >= 0)
        return attached->visibleHeight();

    return delegateHeight(item);
}

sums::Stack LazyListView::visibleStack() const {
    QVector<qreal> heights;
    heights.reserve(m_layout.size());
    for (int i = 0; i < static_cast<int>(m_layout.size()); ++i) {
        auto* const item = itemAtIndex(i);
        heights.append(item ? visibleHeightOf(item) : layoutHeightAt(i));
    }
    return sums::stacked(heights, m_spacing);
}

bool LazyListView::isDelegateReady(QQuickItem* item) {
    if (!item)
        return false;
    const auto* attached = listAttachedFor(item);
    return !attached || attached->ready();
}

// --- Layout ---

void LazyListView::relayout() {
    QVector<qreal> heights;
    heights.reserve(m_layout.size());
    for (int i = 0; i < static_cast<int>(m_layout.size()); ++i)
        heights.append(layoutHeightAt(i));
    setSpans(std::move(heights), m_spacing);

    for (int i = 0; i < static_cast<int>(m_layout.size()); ++i)
        m_layout[i].top = m_spans.tops[i];

    setContentHeight(std::max(visibleStack().extent, dyingExtent()));
}

std::pair<int, int> LazyListView::itemsForSpans(int first, int last) const {
    return { first, last };
}

void LazyListView::viewWidthChanged(qreal newWidth, qreal oldWidth) {
    Q_UNUSED(oldWidth)

    for (const auto& entry : std::as_const(m_delegates)) {
        if (entry.item)
            entry.item->setWidth(newWidth);
    }
}

// --- Delegates ---

void LazyListView::placeCreatedDelegate(DelegateEntry& entry) {
    entry.item->setY(m_layout[entry.modelIndex].top);
    updateLayoutY(entry.item, entry.modelIndex);
}

void LazyListView::positionDelegate(DelegateEntry& entry) {
    const int idx = entry.modelIndex;
    if (idx < 0 || idx >= static_cast<int>(m_layout.size()))
        return;

    if (m_layout[idx].heightKnown && qFuzzyIsNull(m_layout[idx].height))
        return;

    // setProperty so Behaviors fire; setY bypasses them
    entry.item->setProperty("y", m_layout[idx].top);
    updateLayoutY(entry.item, idx);
}

// Publishes the non-animated position so delegates can read it while y animates
void LazyListView::updateLayoutY(QQuickItem* item, int index) {
    auto* attached = listAttachedFor(item);
    if (attached)
        attached->setLayoutY(m_layout[index].top);
}

// Height tracking is deferred until the delegate signals ready
void LazyListView::delegateCreated(DelegateEntry& entry) {
    const auto* attached = listAttachedFor(entry.item);
    if (!attached) {
        LazyViewBase::delegateCreated(entry);
        return;
    }

    auto* item = entry.item;
    connect(attached, &LazyListViewAttached::visibleHeightChanged, this, [this] {
        requestLayout();
    });
    connect(attached, &LazyViewAttached::readyChanged, this, [this, item] {
        onDelegateHeightChanged(item);
    });
}

// Measurements are ignored until the delegate reports itself ready
void LazyListView::onDelegateHeightChanged(QQuickItem* item) {
    if (!isDelegateReady(item))
        return;
    LazyViewBase::onDelegateHeightChanged(item);
}

// Delayed reveals seed y from the visual position so the move animates
void LazyListView::revealDelegate(DelegateEntry& entry, bool delayed) {
    const int idx = entry.modelIndex;
    if (delayed && idx >= 0 && idx < static_cast<int>(m_layout.size()))
        entry.item->setY(visibleStack().tops[idx]);

    LazyViewBase::revealDelegate(entry, delayed);
}

} // namespace caelestia::shell::components
