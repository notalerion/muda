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
    const auto avg = block.average();
    int c00 = 0, c01 = 0, c02 = 0, c11 = 0, c12 = 0, c22 = 0;
    for (const auto& pixel : block.pixels) {
        const int d0 = pixel[0] - avg[0];
        const int d1 = pixel[1] - avg[1];
        const int d2 = pixel[2] - avg[2];
        c00 += d0 * d0;
        c01 += d0 * d1;
        c02 += d0 * d2;
        c11 += d1 * d1;
        c12 += d1 * d2;
        c22 += d2 * d2;
    }

    const float r0 = static_cast<float>(block.most[0] - block.least[0]);
    const float r1 = static_cast<float>(block.most[1] - block.least[1]);
    const float r2 = static_cast<float>(block.most[2] - block.least[2]);
    float a0 = c02 < 0 ? -r0 : r0;
    float a1 = c12 < 0 ? -r1 : r1;
    float a2 = r2;

    constexpr float inv255 = 1.0f / 255.0f;
    const float s00 = static_cast<float>(c00) * inv255;
    const float s01 = static_cast<float>(c01) * inv255;
    const float s02 = static_cast<float>(c02) * inv255;
    const float s11 = static_cast<float>(c11) * inv255;
    const float s12 = static_cast<float>(c12) * inv255;
    const float s22 = static_cast<float>(c22) * inv255;

    for (int round = 0; round < 4; ++round) {
        const float n0 = s00 * a0 + s01 * a1 + s02 * a2;
        const float n1 = s01 * a0 + s11 * a1 + s12 * a2;
        const float n2 = s02 * a0 + s12 * a1 + s22 * a2;
        a0 = n0;
        a1 = n1;
        a2 = n2;
    }

    const float longest = std::max({ std::abs(a0), std::abs(a1), std::abs(a2) });
    if (longest < 2.0f)
        return k_brightness;
    const float scale = 2048.0f / longest;
    return { static_cast<int>(a0 * scale), static_cast<int>(a1 * scale), static_cast<int>(a2 * scale) };
}

void sortNetwork16(std::array<int, 16>& k) {
    const auto cmp = [&](size_t i, size_t j) {
        const int a = k[i];
        const int b = k[j];
        k[i] = a < b ? a : b;
        k[j] = a < b ? b : a;
    };
    cmp(0, 1); cmp(2, 3); cmp(4, 5); cmp(6, 7); cmp(8, 9); cmp(10, 11); cmp(12, 13); cmp(14, 15);
    cmp(0, 2); cmp(1, 3); cmp(4, 6); cmp(5, 7); cmp(8, 10); cmp(9, 11); cmp(12, 14); cmp(13, 15);
    cmp(1, 2); cmp(5, 6); cmp(9, 10); cmp(13, 14);
    cmp(0, 4); cmp(1, 5); cmp(2, 6); cmp(3, 7); cmp(8, 12); cmp(9, 13); cmp(10, 14); cmp(11, 15);
    cmp(0, 8); cmp(1, 9); cmp(2, 10); cmp(3, 11); cmp(4, 12); cmp(5, 13); cmp(6, 14); cmp(7, 15);
    cmp(5, 10); cmp(6, 9); cmp(3, 12); cmp(7, 11); cmp(13, 14); cmp(1, 2); cmp(4, 8);
    cmp(1, 4); cmp(7, 13); cmp(2, 8); cmp(11, 14);
    cmp(2, 4); cmp(5, 6); cmp(9, 10); cmp(11, 13); cmp(3, 8); cmp(7, 12);
    cmp(6, 8); cmp(3, 5); cmp(7, 9); cmp(10, 12);
    cmp(3, 4); cmp(5, 6); cmp(7, 8); cmp(9, 10); cmp(11, 12);
    cmp(6, 7); cmp(8, 9);
}

std::array<int, 16> sortedAlong(const Pixels& pixels, const Rgb& axis) {
    std::array<int, 16> keys;
    for (int i = 0; i < 16; ++i)
        keys[i] = dot(pixels[i], axis) * 16 + i;
    sortNetwork16(keys);
    for (auto& key : keys)
        key &= 15;
    return keys;
}

Ends565 firstEnds(const Block& block) {
    if (block.grey())
        return block.most[0] - block.least[0] < 2
                   ? Ends565{ narrowed(block.pixels[0]), narrowed(block.pixels[0]) }
                   : Ends565{ narrowed(block.least), narrowed(block.most) };
    const auto axis = axisOfMostDifference(block);
    size_t minIdx = 0, maxIdx = 0;
    int minProj = dot(block.pixels[0], axis);
    int maxProj = minProj;
    for (size_t i = 1; i < 16; ++i) {
        const int proj = dot(block.pixels[i], axis);
        if (proj < minProj) {
            minProj = proj;
            minIdx = i;
        }
        if (proj > maxProj) {
            maxProj = proj;
            maxIdx = i;
        }
    }
    return { narrowed(block.pixels[minIdx]), narrowed(block.pixels[maxIdx]) };
}

std::array<Rgb, 4> coloursOf(const Ends565& ends) {
    std::array<Rgb, 4> colours;
    for (size_t c = 0; c < 3; ++c) {
        const quint32 low = static_cast<quint32>(widened(ends.low[c], static_cast<int>(c)));
        const quint32 high = static_cast<quint32>(widened(ends.high[c], static_cast<int>(c)));
        colours[0][c] = static_cast<int>(low);
        colours[1][c] = static_cast<int>(((low * 2u + high) * 0xAAABu) >> 17);
        colours[2][c] = static_cast<int>(((high * 2u + low) * 0xAAABu) >> 17);
        colours[3][c] = static_cast<int>(high);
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

consteval std::array<quint32, 256> makeAlphaReciprocals() {
    std::array<quint32, 256> out{};
    for (quint32 d = 1; d < 256; ++d)
        out[d] = ((1u << 20) + d - 1u) / d;
    return out;
}

constexpr auto k_alphaInv = makeAlphaReciprocals();

consteval bool checkAlphaReciprocals() {
    for (quint32 d = 1; d < 256; ++d) {
        for (quint32 delta = 0; delta <= d; ++delta) {
            const quint32 num = delta * 14u + 4u;
            if (((num * k_alphaInv[d]) >> 20) != (num / d))
                return false;
        }
    }
    return true;
}

static_assert(checkAlphaReciprocals());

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
        const quint32 inv = k_alphaInv[static_cast<quint32>(most - least)];
        for (int i = 0; i < 16; ++i) {
            const quint32 num = static_cast<quint32>(rgba[i * 4 + 3] - least) * 14u + 4u;
            const quint32 halves = (num * inv) >> 20;
            steps |= k_codes[std::min((halves + 1u) >> 1, 7u)] << (i * 3);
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
