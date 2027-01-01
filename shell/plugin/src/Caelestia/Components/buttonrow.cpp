#include "buttonrow.hpp"

#include <algorithm>
#include <numeric>

namespace caelestia::shell::components {

namespace {
// Even parts while each holds its words. Else who needs more gets it from those who have room to spare, and when there is not
// enough for all, the short ones stay whole
QList<qreal> shared(const QList<qreal>& needs, qreal room) {
    QList<qsizetype> order(needs.size());
    std::iota(order.begin(), order.end(), 0);
    const bool enough = std::accumulate(needs.begin(), needs.end(), 0.0) <= room;
    std::ranges::stable_sort(order, [&](qsizetype a, qsizetype b) { return enough ? needs[a] > needs[b] : needs[a] < needs[b]; });

    QList<qreal> widths(needs.size());
    auto left = needs.size();
    for (const auto i : order) {
        const auto even = room / static_cast<qreal>(left--);
        widths[i] = enough ? qMax(needs[i], even) : qMin(needs[i], even);
        room -= widths[i];
    }
    return widths;
}
} // namespace

ButtonRow::ButtonRow(QQuickItem* parent)
    : QQuickItem(parent)
    , m_dirty(false)
    , m_spacing(0.0) {
    setFlag(QQuickItem::ItemHasContents, true);
    QObject::connect(this, &ButtonRow::widthChanged, this, &ButtonRow::invalidate);
}

void ButtonRow::setSpacing(qreal spacing) {
    if (qFuzzyCompare(m_spacing + 1.0, spacing + 1.0))
        return;

    m_spacing = spacing;
    emit spacingChanged();

    invalidate();
}

void ButtonRow::itemChange(QQuickItem::ItemChange change, const QQuickItem::ItemChangeData& data) {
    if (change == QQuickItem::ItemChildAddedChange) {
        const auto* child = data.item;
        QObject::connect(child, &QQuickItem::implicitWidthChanged, this, &ButtonRow::invalidate);
        QObject::connect(child, &QQuickItem::implicitHeightChanged, this, &ButtonRow::invalidate);
        QObject::connect(child, &QQuickItem::visibleChanged, this, &ButtonRow::invalidate);

        connectOptionalSignal(child, "shapeMorphExpansionChanged()");
        connectOptionalSignal(child, "ignoreLayoutChanged()");

        invalidate();
    } else if (change == QQuickItem::ItemChildRemovedChange) {
        QObject::disconnect(data.item, nullptr, this, nullptr);
        invalidate();
    }

    QQuickItem::itemChange(change, data);
}

void ButtonRow::updatePolish() {
    if (m_dirty) {
        relayout();
        m_dirty = false;
    }
}

void ButtonRow::invalidate() {
    m_dirty = true;
    polish();
}

void ButtonRow::relayout() {
    const auto allChildren = childItems();

    QList<QQuickItem*> validChildren;
    for (auto* const child : allChildren) {
        if (child->isVisible() && !child->inherits("QQuickRepeater") && !child->property("ignoreLayout").toBool())
            validChildren.append(child);
    }
    const auto nChildren = validChildren.size();
    const auto totalSpacing = static_cast<qreal>(nChildren - 1) * m_spacing;

    qreal reservedWidth = 0;
    QList<qreal> needs;
    qreal maxHeight = 0;
    for (const auto* child : validChildren) {
        maxHeight = qMax(maxHeight, child->implicitHeight());

        const auto prop = child->property("fillWidth");
        if (!prop.isValid())
            continue;

        if (prop.toBool()) {
            needs.append(child->implicitWidth());
        } else {
            reservedWidth += child->implicitWidth();
        }
    }

    const auto widths = shared(needs, width() - totalSpacing - reservedWidth);
    auto nextWidth = widths.begin();

    QList<qreal> baseWidths;
    baseWidths.reserve(nChildren);
    for (const auto* child : validChildren)
        baseWidths.append(child->property("fillWidth").toBool() ? *nextWidth++ : child->implicitWidth());

    qreal accX = 0;
    for (int i = 0; i < nChildren; ++i) {
        auto* const child = validChildren[i];

        // clang-format off
        auto prevExtraWidth = i > 0             ? getMorphExpansion(validChildren[i - 1]) : 0.0;
        auto nextExtraWidth = i < nChildren - 1 ? getMorphExpansion(validChildren[i + 1]) : 0.0;
        // clang-format on

        // Items at edges push by full amount, items in middle push by half
        if (i > 1)
            prevExtraWidth /= 2;
        if (i < nChildren - 2)
            nextExtraWidth /= 2;

        child->setWidth(baseWidths[i] + getMorphExpansion(child) - prevExtraWidth - nextExtraWidth);
        child->setHeight(maxHeight);

        child->setX(accX);
        child->setY(0);
        accX += child->width() + m_spacing;
    }

    setImplicitWidth(reservedWidth + std::accumulate(needs.begin(), needs.end(), 0.0) + totalSpacing);
    setImplicitHeight(maxHeight);
}

void ButtonRow::connectOptionalSignal(const QQuickItem* child, const char* signature) {
    const auto* childMeta = child->metaObject();
    const auto signalIdx = childMeta->indexOfSignal(signature);
    if (signalIdx != -1)
        QObject::connect(
            child, childMeta->method(signalIdx), this, metaObject()->method(metaObject()->indexOfSlot("invalidate()")));
}

qreal ButtonRow::getMorphExpansion(const QQuickItem* item) {
    return item->property("shapeMorphExpansion").toReal();
}

} // namespace caelestia::shell::components
