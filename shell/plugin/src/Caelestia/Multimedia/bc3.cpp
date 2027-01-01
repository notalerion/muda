// From: https://github.com/richgel999/bc7enc, rgbcx 1.13 of Richard Geldreich (public domain): its BC3 at level 10
#include "bc3.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <tuple>
#include <utility>

namespace caelestia::shell::multimedia {

namespace {

using Rgb = std::array<int, 3>;
using Real = std::array<float, 3>;
using Pixels = std::array<Rgb, 16>;
using Counts = std::array<quint8, 4>;

struct Ends565 {
    Rgb low;
    Rgb high;

    bool operator==(const Ends565&) const = default;
};

struct Fit {
    Ends565 ends;
    quint32 error = std::numeric_limits<quint32>::max();
    std::array<quint8, 16> steps{};
};

constexpr Rgb k_most = { 31, 63, 31 };
constexpr Rgb k_brightness = { 306, 601, 117 };
constexpr int k_tries = 20;
constexpr int k_waysToShare16Pixels = 969;

constexpr std::array<std::array<quint16, k_tries>, k_waysToShare16Pixels> k_likelyBetter = { {
#include "bc3orders.inc"
} };

constexpr int widened(int value, int channel) {
    return channel == 1 ? (value << 2) | (value >> 4) : (value << 3) | (value >> 2);
}

constexpr int narrowed(int value, int channel) {
    const int scaled = value * k_most[channel] + 128;
    return (scaled + (scaled >> 8)) >> 8;
}

Rgb narrowed(const Rgb& colour) {
    return { narrowed(colour[0], 0), narrowed(colour[1], 1), narrowed(colour[2], 2) };
}

int squared(int value) {
    return value * value;
}

int dot(const Rgb& a, const Rgb& b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

int distance(const Rgb& a, const Rgb& b) {
    return squared(a[0] - b[0]) + squared(a[1] - b[1]) + squared(a[2] - b[2]);
}

struct Order {
    Counts counts;
    float lowLow = 0;
    float lowHigh = 0;
    float highHigh = 0;
    bool allInOneStep = false;
};

Order orderOf(const Counts& counts) {
    const auto [a, b, c, d] = counts;
    const auto z00 = static_cast<float>(b + 4 * c + 9 * d);
    const auto z10 = static_cast<float>(2 * b + 2 * c);
    const auto z11 = static_cast<float>(9 * a + 4 * b + c);
    const float determinant = z00 * z11 - z10 * z10;
    if (determinant == 0.0f)
        return { .counts = counts, .allInOneStep = true };
    const float scale = (3.0f / 255.0f) / determinant;
    return { .counts = counts, .lowLow = z11 * scale, .lowHigh = -z10 * scale, .highHigh = z00 * scale };
}

std::pair<int, int> pairWithNearestThird(int value, int channel) {
    std::pair<int, int> best;
    int least = std::numeric_limits<int>::max();
    for (int high = 0; high <= k_most[channel]; ++high) {
        for (int low = 0; low <= k_most[channel]; ++low) {
            const int lowWide = widened(low, channel);
            const int highWide = widened(high, channel);
            const int error =
                std::abs((lowWide * 2 + highWide) / 3 - value) + std::abs(lowWide - highWide) * 3 / 100;
            if (error < least || (error == least && low == high)) {
                least = error;
                best = { low, high };
            }
        }
    }
    return best;
}

struct Tables {
    std::array<Order, k_waysToShare16Pixels> orders;
    std::array<std::array<std::array<quint16, 17>, 17>, 17> orderAt{};
    std::array<std::array<std::pair<int, int>, 256>, 3> pairs;
    std::array<std::array<float, 64>, 3> middles{};

    Tables() {
        quint16 at = 0;
        for (int a = 0; a <= 16; ++a) {
            for (int b = 0; a + b <= 16; ++b) {
                for (int c = 0; a + b + c <= 16; ++c) {
                    orders[at] = orderOf({ static_cast<quint8>(a), static_cast<quint8>(b), static_cast<quint8>(c),
                        static_cast<quint8>(16 - a - b - c) });
                    orderAt[a][b][c] = at++;
                }
            }
        }
        for (int value = 0; value < 256; ++value) {
            pairs[0][value] = pairs[2][value] = pairWithNearestThird(value, 0);
            pairs[1][value] = pairWithNearestThird(value, 1);
        }
        for (int c = 0; c < 3; ++c) {
            for (int step = 0; step < k_most[c]; ++step)
                middles[c][step] =
                    static_cast<float>(std::round((widened(step, c) + widened(step + 1, c)) / 510.0 * 1e6) / 1e6);
            middles[c][k_most[c]] = std::numeric_limits<float>::max();
        }
    }

    [[nodiscard]] int orderIndex(const Fit& fit) const {
        Counts counts{};
        for (const auto step : fit.steps)
            ++counts[step];
        return orderAt[counts[0]][counts[1]][counts[2]];
    }

    [[nodiscard]] int nearest(float value, int channel) const {
        const int most = k_most[channel];
        const int below = std::clamp(static_cast<int>(value * static_cast<float>(most)), 0, most);
        return below + (value > middles[channel][below] ? 1 : 0);
    }

    [[nodiscard]] Ends565 endsFor(const Rgb& colour) const {
        Ends565 ends;
        for (int c = 0; c < 3; ++c)
            std::tie(ends.low[c], ends.high[c]) = pairs[c][colour[c]];
        return ends;
    }
};

struct Block {
    Pixels pixels;
    Rgb total{};
    Rgb least;
    Rgb most;

    explicit Block(const quint8* rgba)
        : least({ 255, 255, 255 })
        , most({ 0, 0, 0 }) {
        for (int i = 0; i < 16; ++i) {
            for (int c = 0; c < 3; ++c) {
                const int value = rgba[i * 4 + c];
                pixels[i][c] = value;
                total[c] += value;
                least[c] = std::min(least[c], value);
                most[c] = std::max(most[c], value);
            }
        }
    }

    [[nodiscard]] Rgb average() const { return { (total[0] + 8) >> 4, (total[1] + 8) >> 4, (total[2] + 8) >> 4 }; }

    [[nodiscard]] bool grey() const {
        return std::ranges::all_of(pixels, [](const Rgb& p) {
            return p[0] == p[1] && p[0] == p[2];
        });
    }
};

Rgb axisOfMostDifference(const Block& block) {
    const auto average = block.average();
    std::array<Rgb, 3> sums{};
    for (const auto& pixel : block.pixels) {
        for (int i = 0; i < 3; ++i) {
            for (int j = 0; j < 3; ++j)
                sums[i][j] += (pixel[i] - average[i]) * (pixel[j] - average[j]);
        }
    }

    Real axis;
    for (int c = 0; c < 3; ++c) {
        const auto range = static_cast<float>(block.most[c] - block.least[c]);
        axis[c] = c < 2 && sums[c][2] < 0 ? -range : range;
    }

    for (int round = 0; round < 4; ++round) {
        Real next{};
        for (int i = 0; i < 3; ++i) {
            for (int j = 0; j < 3; ++j)
                next[i] += axis[j] * (static_cast<float>(sums[i][j]) * (1.0f / 255.0f));
        }
        axis = next;
    }

    const float longest = std::max({ std::abs(axis[0]), std::abs(axis[1]), std::abs(axis[2]) });
    if (longest < 2)
        return k_brightness;
    const float scale = 2048.0f / longest;
    return { static_cast<int>(axis[0] * scale), static_cast<int>(axis[1] * scale), static_cast<int>(axis[2] * scale) };
}

std::array<int, 16> sortedAlong(const Pixels& pixels, const Rgb& axis) {
    std::array<int, 16> keys;
    for (int i = 0; i < 16; ++i)
        keys[i] = dot(pixels[i], axis) * 16 + i;
    std::ranges::sort(keys);
    for (auto& key : keys)
        key &= 15;
    return keys;
}

Ends565 firstEnds(const Block& block) {
    if (block.grey())
        return block.most[0] - block.least[0] < 2
                   ? Ends565{ narrowed(block.pixels[0]), narrowed(block.pixels[0]) }
                   : Ends565{ narrowed(block.least), narrowed(block.most) };
    const auto sorted = sortedAlong(block.pixels, axisOfMostDifference(block));
    return { narrowed(block.pixels[sorted.front()]), narrowed(block.pixels[sorted.back()]) };
}

std::array<Rgb, 4> coloursOf(const Ends565& ends) {
    std::array<Rgb, 4> colours;
    for (int c = 0; c < 3; ++c) {
        const int low = widened(ends.low[c], c);
        const int high = widened(ends.high[c], c);
        colours[0][c] = low;
        colours[1][c] = (low * 2 + high) / 3;
        colours[2][c] = (high * 2 + low) / 3;
        colours[3][c] = high;
    }
    return colours;
}

Fit fitted(const Pixels& pixels, const Ends565& ends, quint32 limit) {
    const auto colours = coloursOf(ends);
    const Rgb way = { colours[3][0] - colours[0][0], colours[3][1] - colours[0][1], colours[3][2] - colours[0][2] };
    const float scale = 4.0f / (static_cast<float>(dot(way, way)) + .00000125f);
    const int start = dot(colours[0], way);

    Fit fit{ .ends = ends, .error = 0 };
    for (int i = 0; i < 16 && fit.error < limit; ++i) {
        const auto& pixel = pixels[i];
        const int upper = std::clamp(static_cast<int>(static_cast<float>(dot(pixel, way) - start) * scale + .5f), 1, 3);
        const int lowerError = distance(colours[upper - 1], pixel);
        const int upperError = distance(colours[upper], pixel);
        const bool lower = lowerError < upperError || (lowerError == upperError && upper == 1);
        fit.steps[i] = static_cast<quint8>(lower ? upper - 1 : upper);
        fit.error += static_cast<quint32>(std::min(lowerError, upperError));
    }
    return fit;
}

Ends565 solved(const Tables& tables, const Order& order, const Rgb& weighted, const Block& block) {
    if (order.allInOneStep)
        return tables.endsFor(block.average());
    Ends565 ends;
    for (int c = 0; c < 3; ++c) {
        const auto high = static_cast<float>(weighted[c]);
        const auto low = static_cast<float>(block.total[c] * 3 - weighted[c]);
        ends.high[c] = tables.nearest(order.lowLow * high + order.lowHigh * low, c);
        ends.low[c] = tables.nearest(order.lowHigh * high + order.highHigh * low, c);
    }
    return ends;
}

Fit refined(const Tables& tables, const Block& block, Fit best) {
    for (int pass = 0; pass < 2; ++pass) {
        Rgb weighted{};
        for (int i = 0; i < 16; ++i) {
            for (int c = 0; c < 3; ++c)
                weighted[c] += best.steps[i] * block.pixels[i][c];
        }
        const auto ends = solved(tables, tables.orders[tables.orderIndex(best)], weighted, block);
        if (ends == best.ends)
            break;
        const auto fit = fitted(block.pixels, ends, best.error);
        if (fit.error >= best.error)
            break;
        best = fit;
    }
    return best;
}

Fit bestOrder(const Tables& tables, const Block& block, Fit best) {
    const auto colours = coloursOf(best.ends);
    const Rgb way = { colours[3][0] - colours[0][0], colours[3][1] - colours[0][1], colours[3][2] - colours[0][2] };
    const auto sorted = sortedAlong(block.pixels, way);
    std::array<Rgb, 17> sums{};
    for (int i = 0; i < 16; ++i) {
        for (int c = 0; c < 3; ++c)
            sums[i + 1][c] = sums[i][c] + block.pixels[sorted[i]][c];
    }

    for (const auto index : k_likelyBetter[tables.orderIndex(best)]) {
        const auto& order = tables.orders[index];
        const int first = order.counts[0];
        const int second = first + order.counts[1];
        const int third = second + order.counts[2];
        Rgb weighted;
        for (int c = 0; c < 3; ++c)
            weighted[c] = 3 * sums[16][c] - sums[first][c] - sums[second][c] - sums[third][c];
        const auto fit = fitted(block.pixels, solved(tables, order, weighted, block), best.error);
        if (fit.error < best.error)
            best = fit;
    }
    return best;
}

Fit bestFit(const Tables& tables, const Block& block) {
    if (block.least == block.most) {
        Fit fit{ .ends = tables.endsFor(block.pixels[0]), .error = 0 };
        fit.steps.fill(1);
        return fit;
    }
    const auto fit =
        refined(tables, block, fitted(block.pixels, firstEnds(block), std::numeric_limits<quint32>::max()));
    return fit.error == 0 ? fit : bestOrder(tables, block, fit);
}

void writeColours(quint8* out, const Fit& fit) {
    const auto packed = [](const Rgb& colour) {
        return static_cast<quint16>((colour[0] << 11) | (colour[1] << 5) | colour[2]);
    };
    auto first = packed(fit.ends.low);
    auto second = packed(fit.ends.high);
    quint32 steps = 0;

    if (first == second) {
        if (second > 0) {
            --second;
        } else {
            first = 1;
            steps = 0x55555555;
        }
    } else {
        constexpr std::array<quint32, 4> k_codes = { 0, 2, 3, 1 };
        for (int i = 0; i < 16; ++i)
            steps |= k_codes[fit.steps[i]] << (i * 2);
        if (first < second) {
            std::swap(first, second);
            steps ^= 0x55555555;
        }
    }

    std::memcpy(out, &first, 2);
    std::memcpy(out + 2, &second, 2);
    std::memcpy(out + 4, &steps, 4);
}

void writeAlpha(quint8* out, const quint8* rgba) {
    int least = 255;
    int most = 0;
    for (int i = 0; i < 16; ++i) {
        least = std::min<int>(least, rgba[i * 4 + 3]);
        most = std::max<int>(most, rgba[i * 4 + 3]);
    }

    quint64 steps = 0;
    if (most > least) {
        constexpr std::array<quint64, 8> k_codes = { 1, 7, 6, 5, 4, 3, 2, 0 };
        for (int i = 0; i < 16; ++i) {
            const int halves = ((rgba[i * 4 + 3] - least) * 14 + 4) / (most - least);
            steps |= k_codes[std::min((halves + 1) / 2, 7)] << (i * 3);
        }
    }

    out[0] = static_cast<quint8>(most);
    out[1] = static_cast<quint8>(least);
    std::memcpy(out + 2, &steps, 6);
}

}

void encodeBc3Block(quint8* block, const quint8* pixels) {
    static const Tables s_tables;
    writeAlpha(block, pixels);
    writeColours(block + 8, bestFit(s_tables, Block(pixels)));
}

}
