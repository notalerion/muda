#include "lazysums.hpp"

#include <algorithm>
#include <cmath>
#include <ranges>

namespace {

constexpr qreal k_settlePos = 0.5;
constexpr qreal k_settleVel = 0.5;

constexpr double k_stiffness = 380;
constexpr double k_dampingRatio = 0.8;

} // namespace

namespace caelestia::shell::components::sums {

Stack stacked(const QVector<qreal>& heights, qreal spacing) {
    Stack out;
    out.tops.reserve(heights.size());

    bool hasSpan = false;
    for (const qreal height : heights) {
        if (height <= 0) {
            out.tops.append(out.extent);
            continue;
        }
        if (hasSpan)
            out.extent += spacing;
        hasSpan = true;
        out.tops.append(out.extent);
        out.extent += height;
    }

    return out;
}

std::pair<int, int> touching(const QVector<qreal>& tops, const QVector<qreal>& heights, qreal top, qreal bottom) {
    const auto indices = std::views::iota(0, static_cast<int>(tops.size()));

    const auto first = std::ranges::partition_point(indices, [&](int i) {
        return tops[i] + heights[i] < top;
    });
    if (first == indices.end())
        return { -1, -1 };

    const auto end = std::ranges::partition_point(indices, [&](int i) {
        return tops[i] <= bottom;
    });
    return { *first, std::max(*first, static_cast<int>(end - indices.begin()) - 1) };
}

bool settled(const Motion& motion, qreal target) {
    return std::abs(motion.value - target) < k_settlePos && std::abs(motion.velocity) < k_settleVel;
}

// From: SpringSimulation of androidx Compose, closed form, underdamped
Motion sprung(const Motion& motion, qreal target, qreal seconds) {
    static const double naturalFreq = std::sqrt(k_stiffness);
    static const double dampedFreq = naturalFreq * std::sqrt(1.0 - k_dampingRatio * k_dampingRatio);
    static const double decay = -k_dampingRatio * naturalFreq;

    const double cosCoeff = motion.value - target;
    const double sinCoeff = (motion.velocity - decay * cosCoeff) / dampedFreq;
    const double envelope = std::exp(decay * seconds);
    const double cosine = std::cos(dampedFreq * seconds);
    const double sine = std::sin(dampedFreq * seconds);

    const double displacement = envelope * (cosCoeff * cosine + sinCoeff * sine);
    return {
        .value = displacement + target,
        .velocity = displacement * decay + envelope * dampedFreq * (sinCoeff * cosine - cosCoeff * sine),
    };
}

} // namespace caelestia::shell::components::sums
