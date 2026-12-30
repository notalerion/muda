#include "sensorslib.hpp"

#include <qelapsedtimer.h>
#include <qloggingcategory.h>

#include <sensors/sensors.h>

#include <atomic>
#include <cctype>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <utility>
#include <vector>

namespace {

Q_LOGGING_CATEGORY(lcSensorsLib, "caelestia.services.sensorslib", QtInfoMsg)

} // namespace

namespace caelestia::shell::services::sensorslib {

namespace {

struct SubfeatureHandle {
    const sensors_chip_name* chip = nullptr;
    int subfeatureNr = -1;
};

std::atomic<bool> g_initOk{ false };
std::once_flag g_initFlag;
std::mutex g_cacheLock;
QElapsedTimer g_lastInitTimer;
std::vector<SubfeatureHandle> g_cpuPrimary;
std::vector<SubfeatureHandle> g_cpuFallback;
std::vector<SubfeatureHandle> g_gpuPrimary;
std::vector<SubfeatureHandle> g_gpuFallback;

void doInit() {
    g_lastInitTimer.start();
    if (sensors_init(nullptr) != 0) {
        qCWarning(lcSensorsLib, "sensors_init failed");
        g_initOk.store(false, std::memory_order_release);
        return;
    }
    g_initOk.store(true, std::memory_order_release);
    std::atexit([] {
        if (g_initOk.load(std::memory_order_acquire)) {
            sensors_cleanup();
        }
    });
}

void maybeReinitLocked() {
    if (!g_lastInitTimer.isValid() || g_lastInitTimer.elapsed() < 15000)
        return;
    g_lastInitTimer.restart();
    g_cpuPrimary.clear();
    g_cpuFallback.clear();
    g_gpuPrimary.clear();
    g_gpuFallback.clear();
    if (g_initOk.load(std::memory_order_acquire))
        sensors_cleanup();
    g_initOk.store(sensors_init(nullptr) == 0, std::memory_order_release);
}

[[nodiscard]] std::optional<double> readHandle(const SubfeatureHandle& h) {
    if (!h.chip || h.subfeatureNr < 0)
        return std::nullopt;
    double value = 0.0;
    if (sensors_get_value(h.chip, h.subfeatureNr, &value) != 0)
        return std::nullopt;
    return value;
}

[[nodiscard]] QByteArray featureLabel(const sensors_chip_name* chip, const sensors_feature* feat) {
    char* raw = sensors_get_label(chip, feat);
    if (!raw)
        return {};
    QByteArray out(raw);
    std::free(raw);
    return out;
}

bool labelEquals(const QByteArray& label, const char* literal) {
    return label == QByteArrayView(literal);
}

bool labelStartsWith(const QByteArray& label, const char* prefix) {
    const auto n = std::strlen(prefix);
    return std::cmp_greater_equal(label.size(), n) && std::memcmp(label.constData(), prefix, n) == 0;
}

// Walks every labelled temperature feature, optionally restricted to one bus type
template <typename F> void forEachTempFeature(short busType, F&& fn) {
    int chipNr = 0;
    while (const auto* chip = sensors_get_detected_chips(nullptr, &chipNr)) {
        if (busType != SENSORS_BUS_TYPE_ANY && chip->bus.type != busType)
            continue;

        int featNr = 0;
        while (const auto* feat = sensors_get_features(chip, &featNr)) {
            if (feat->type != SENSORS_FEATURE_TEMP)
                continue;

            const auto* sf = sensors_get_subfeature(chip, feat, SENSORS_SUBFEATURE_TEMP_INPUT);
            if (!sf)
                continue;

            const auto label = featureLabel(chip, feat);
            if (label.isEmpty())
                continue;

            fn(chip, sf->number, label);
        }
    }
}

enum class GpuTempKind : std::uint8_t {
    None,
    Primary,
    Fallback,
};

// Indexed tempN labels and the vendor die labels are the reading we want,
// junction/mem only stand in when no primary sensor exists
GpuTempKind classifyGpuTempLabel(const QByteArray& label) {
    if (label.isEmpty())
        return GpuTempKind::None;

    const auto tempIndexed =
        labelStartsWith(label, "temp") && label.size() > 4 && std::isdigit(static_cast<unsigned char>(label[4]));
    if (tempIndexed || labelEquals(label, "GPU core") || labelEquals(label, "edge"))
        return GpuTempKind::Primary;
    if (labelEquals(label, "junction") || labelEquals(label, "mem"))
        return GpuTempKind::Fallback;

    return GpuTempKind::None;
}

} // namespace

void ensureInit() {
    std::call_once(g_initFlag, doInit);
}

std::optional<double> cpuPackageTemp() {
    ensureInit();
    const std::scoped_lock lock(g_cacheLock);
    if (!g_initOk.load(std::memory_order_acquire)) {
        maybeReinitLocked();
        if (!g_initOk.load(std::memory_order_acquire))
            return std::nullopt;
    }

    if (g_cpuPrimary.empty() && g_cpuFallback.empty()) {
        auto scan = [] {
            forEachTempFeature(
                SENSORS_BUS_TYPE_ANY, [](const sensors_chip_name* chip, int sfNr, const QByteArray& label) {
                    if (labelStartsWith(label, "Package id ") || labelEquals(label, "Tdie")) {
                        g_cpuPrimary.push_back({ chip, sfNr });
                    } else if (labelEquals(label, "Tctl")) {
                        g_cpuFallback.push_back({ chip, sfNr });
                    }
                });
        };
        scan();
        if (g_cpuPrimary.empty() && g_cpuFallback.empty()) {
            maybeReinitLocked();
            if (g_initOk.load(std::memory_order_acquire))
                scan();
        }
    }

    std::optional<double> result;
    for (const auto& h : g_cpuPrimary) {
        if (const auto v = readHandle(h))
            result = v;
    }
    if (result.has_value())
        return result;

    for (const auto& h : g_cpuFallback) {
        if (const auto v = readHandle(h))
            result = v;
    }
    return result;
}

std::optional<double> gpuPciAverageTemp() {
    ensureInit();
    const std::scoped_lock lock(g_cacheLock);
    if (!g_initOk.load(std::memory_order_acquire)) {
        maybeReinitLocked();
        if (!g_initOk.load(std::memory_order_acquire))
            return std::nullopt;
    }

    if (g_gpuPrimary.empty() && g_gpuFallback.empty()) {
        auto scan = [] {
            forEachTempFeature(
                SENSORS_BUS_TYPE_PCI, [](const sensors_chip_name* chip, int sfNr, const QByteArray& label) {
                    const auto kind = classifyGpuTempLabel(label);
                    if (kind == GpuTempKind::Primary)
                        g_gpuPrimary.push_back({ chip, sfNr });
                    else if (kind == GpuTempKind::Fallback)
                        g_gpuFallback.push_back({ chip, sfNr });
                });
        };
        scan();
        if (g_gpuPrimary.empty() && g_gpuFallback.empty()) {
            maybeReinitLocked();
            if (g_initOk.load(std::memory_order_acquire))
                scan();
        }
    }

    const auto averageOf = [](const std::vector<SubfeatureHandle>& list) -> std::optional<double> {
        double sum = 0.0;
        int count = 0;
        for (const auto& h : list) {
            if (const auto v = readHandle(h)) {
                sum += *v;
                ++count;
            }
        }
        return count > 0 ? std::optional<double>(sum / count) : std::nullopt;
    };

    if (const auto avg = averageOf(g_gpuPrimary))
        return avg;
    return averageOf(g_gpuFallback);
}

} // namespace caelestia::shell::services::sensorslib
