#pragma once

#include <qtypes.h>
#include <qvector.h>

#include <utility>

namespace caelestia::shell::components::sums {

struct Stack {
    QVector<qreal> tops;
    qreal extent = 0;
};

[[nodiscard]] Stack stacked(const QVector<qreal>& heights, qreal spacing);

[[nodiscard]] std::pair<int, int> touching(
    const QVector<qreal>& tops, const QVector<qreal>& heights, qreal top, qreal bottom);

struct Motion {
    qreal value = 0;
    qreal velocity = 0;
};

[[nodiscard]] bool settled(const Motion& motion, qreal target);
[[nodiscard]] Motion sprung(const Motion& motion, qreal target, qreal seconds);

} // namespace caelestia::shell::components::sums
