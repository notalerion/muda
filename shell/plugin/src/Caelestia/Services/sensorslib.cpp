#include "sensorslib.hpp"

#include <qelapsedtimer.h>
#include <qloggingcategory.h>

#include <sensors/sensors.h>

#include <cstdint>
#include <cstdlib>
#include <numeric>
#include <vector>

namespace caelestia::shell::services::sensorslib {

namespace {

Q_LOGGING_CATEGORY(lcSensorsLib, "caelestia.services.sensorslib", QtInfoMsg)

constexpr int k_retryMs = 15000;

struct Sensor {
    const sensors_chip_name* chip;
    int subfeature;
};

enum class Rank : std::uint8_t {
    None,
    Primary,
    Fallback,
};

struct Part {
    short bus;
    Rank (*rank)(const QByteArray& label);
    std::vector<Sensor> primary;
    std::vector<Sensor> fallback;
    bool scanned = false;

    [[nodiscard]] bool isEmpty() const { return primary.empty() && fallback.empty(); }
};

Rank cpuRank(const QByteArray& label) {
    if (label.startsWith("Package id ") || label == "Tdie")
        return Rank::Primary;
    return label == "Tctl" ? Rank::Fallback : Rank::None;
}

Rank gpuRank(const QByteArray& label) {
    const bool numbered = label.startsWith("temp") && label.size() > 4 && label[4] >= '0' && label[4] <= '9';
    if (numbered || label == "GPU core" || label == "edge")
        return Rank::Primary;
    return label == "junction" || label == "mem" ? Rank::Fallback : Rank::None;
}

Part g_cpu{ SENSORS_BUS_TYPE_ANY, &cpuRank, {}, {}, false };
Part g_gpu{ SENSORS_BUS_TYPE_PCI, &gpuRank, {}, {}, false };
bool g_ready = false;
QElapsedTimer g_sinceInit;

void init() {
    g_sinceInit.start();
    g_ready = sensors_init(nullptr) == 0;
}

void firstInit() {
    init();
    if (!g_ready)
        qCWarning(lcSensorsLib, "sensors_init failed");
    std::atexit([] {
        if (g_ready)
            sensors_cleanup();
    });
}

void retryInit() {
    if (g_sinceInit.elapsed() < k_retryMs)
        return;
    for (Part* part : { &g_cpu, &g_gpu }) {
        part->primary.clear();
        part->fallback.clear();
        part->scanned = false;
    }
    if (g_ready)
        sensors_cleanup();
    init();
}

QByteArray labelOf(const sensors_chip_name* chip, const sensors_feature* feature) {
    char* const raw = sensors_get_label(chip, feature);
    const QByteArray label(raw);
    std::free(raw);
    return label;
}

void scan(Part& part) {
    int chipNr = 0;
    while (const auto* chip = sensors_get_detected_chips(nullptr, &chipNr)) {
        if (part.bus != SENSORS_BUS_TYPE_ANY && chip->bus.type != part.bus)
            continue;

        int featureNr = 0;
        while (const auto* feature = sensors_get_features(chip, &featureNr)) {
            if (feature->type != SENSORS_FEATURE_TEMP)
                continue;
            const auto* input = sensors_get_subfeature(chip, feature, SENSORS_SUBFEATURE_TEMP_INPUT);
            if (!input)
                continue;

            const auto rank = part.rank(labelOf(chip, feature));
            if (rank == Rank::Primary)
                part.primary.push_back({ chip, input->number });
            else if (rank == Rank::Fallback)
                part.fallback.push_back({ chip, input->number });
        }
    }
}

std::vector<double> read(const std::vector<Sensor>& sensors) {
    std::vector<double> values;
    for (const auto& [chip, subfeature] : sensors) {
        double value = 0.0;
        if (sensors_get_value(chip, subfeature, &value) == 0)
            values.push_back(value);
    }
    return values;
}

std::vector<double> temperatures(Part& part) {
    if (!g_sinceInit.isValid())
        firstInit();
    if (!g_ready || (part.scanned && part.isEmpty()))
        retryInit();
    if (g_ready && !part.scanned) {
        scan(part);
        part.scanned = true;
    }

    const auto primary = read(part.primary);
    return primary.empty() ? read(part.fallback) : primary;
}

} // namespace

std::optional<double> cpuPackageTemp() {
    const auto values = temperatures(g_cpu);
    return values.empty() ? std::nullopt : std::optional(values.back());
}

std::optional<double> gpuPciAverageTemp() {
    const auto values = temperatures(g_gpu);
    if (values.empty())
        return std::nullopt;
    return std::accumulate(values.begin(), values.end(), 0.0) / static_cast<double>(values.size());
}

} // namespace caelestia::shell::services::sensorslib
