// SPDX-License-Identifier: GPL-3.0-or-later
// New: see colourmatrix.hpp
#include "colourmatrix.hpp"

#include <QtWaylandClient/qwaylandclientextension.h>
#include <qguiapplication.h>
#include <qscreen.h>
#include <qscreen_platform.h>
#include <qtimer.h>

#include <wayland-client.h>

#include <algorithm>
#include <chrono>
#include <cmath>

#include "qwayland-hyprland-ctm-control-v1.h"

namespace caelestia::display {

namespace {

constexpr int COLDEST = 6600;
constexpr int WARMEST = 1000;
constexpr int TRIES = 3;
constexpr std::chrono::seconds UNTIL_NEXT_TRY{ 5 };
constexpr std::chrono::seconds UNTIL_ANSWERED{ 1 };

struct Light {
    double red = 1;
    double green = 1;
    double blue = 1;
};

// From: https://github.com/hyprwm/hyprsunset/blob/v0.4.0/src/Hyprsunset.cpp (BSD-3-Clause), matrixForKelvin
Light lightOf(int kelvin) {
    if (kelvin <= 0 || kelvin >= COLDEST)
        return {};
    const double t = std::max(kelvin, WARMEST) / 100.0;
    const auto part = [](double value) {
        return std::clamp(value, 0.0, 255.0) / 255.0;
    };
    return {
        .red = 1,
        .green = part(99.4708025861 * std::log(t) - 161.1195681661),
        .blue = t <= 19 ? 0 : part(138.5177312231 * std::log(t - 10) - 305.0447927307),
    };
}

wl_output* outputOf(const QScreen* screen) {
    const auto* wayland = screen->nativeInterface<QNativeInterface::QWaylandScreen>();
    return wayland ? wayland->output() : nullptr;
}

} // namespace

class MatrixManager : public QWaylandClientExtensionTemplate<MatrixManager>,
                      public QtWayland::hyprland_ctm_control_manager_v1 {
public:
    MatrixManager()
        : QWaylandClientExtensionTemplate(2) {
        initialize();
    }

    ~MatrixManager() override {
        if (isActive())
            destroy();
    }
    Q_DISABLE_COPY_MOVE(MatrixManager)

    [[nodiscard]] bool usable() const { return isActive() && !m_blocked; }

protected:
    void hyprland_ctm_control_manager_v1_blocked() override {
        m_blocked = true;
        emit activeChanged();
    }

private:
    bool m_blocked = false;
};

namespace {

// Hyprland takes only the first of a session: https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/protocols/CTMControl.cpp#L103
std::shared_ptr<MatrixManager> sharedManager() {
    static std::weak_ptr<MatrixManager> s_manager;
    auto manager = s_manager.lock();
    if (!manager) {
        manager = std::make_shared<MatrixManager>();
        s_manager = manager;
    }
    return manager;
}

} // namespace

ColourMatrix::ColourMatrix(QObject* parent)
    : QObject(parent)
    , m_triesLeft(TRIES) {
    connect(qGuiApp, &QGuiApplication::screenAdded, this, &ColourMatrix::send, Qt::QueuedConnection);
}

ColourMatrix::~ColourMatrix() = default;

QVariantMap ColourMatrix::levels() const {
    return m_levels;
}

void ColourMatrix::setLevels(const QVariantMap& levels) {
    if (m_levels == levels)
        return;
    m_levels = levels;
    emit levelsChanged();
    send();
}

int ColourMatrix::warmth() const {
    return m_warmth;
}

void ColourMatrix::setWarmth(int warmth) {
    if (m_warmth == warmth)
        return;
    m_warmth = warmth;
    emit warmthChanged();
    send();
}

bool ColourMatrix::refused() const {
    return m_refused;
}

qreal ColourMatrix::levelOf(const QString& screen) const {
    const qreal level = m_levels.value(screen, 1.0).toReal();
    return std::isfinite(level) ? std::clamp(level, 0.0, 1.0) : 1.0;
}

bool ColourMatrix::changesNothing() const {
    return (m_warmth <= 0 || m_warmth >= COLDEST) && std::ranges::all_of(m_levels.keys(), [this](const QString& screen) {
        return levelOf(screen) >= 1.0;
    });
}

void ColourMatrix::take() {
    if (m_manager)
        return;
    m_manager = sharedManager();
    connect(
        m_manager.get(), &QWaylandClientExtension::activeChanged, this, &ColourMatrix::send, Qt::QueuedConnection);
}

void ColourMatrix::refuse() {
    m_manager.reset();
    if (!m_refused) {
        m_refused = true;
        emit refusedChanged();
    }
    if (m_triesLeft == 0)
        return;
    --m_triesLeft;
    QTimer::singleShot(UNTIL_NEXT_TRY, this, &ColourMatrix::tryAgain);
}

void ColourMatrix::tryAgain() {
    take();
    QTimer::singleShot(UNTIL_ANSWERED, this, &ColourMatrix::look);
}

void ColourMatrix::look() {
    if (!m_manager->usable()) {
        refuse();
        return;
    }
    m_refused = false;
    m_triesLeft = TRIES;
    emit refusedChanged();
    send();
}

void ColourMatrix::send() {
    if (m_refused)
        return;
    if (changesNothing()) {
        m_manager.reset();
        return;
    }
    take();
    if (!m_manager->usable()) {
        refuse();
        return;
    }
    const auto light = lightOf(m_warmth);
    for (const auto* screen : QGuiApplication::screens()) {
        auto* output = outputOf(screen);
        if (!output)
            continue;
        const qreal level = levelOf(screen->name());
        const auto none = wl_fixed_from_int(0);
        m_manager->set_ctm_for_output(output, wl_fixed_from_double(light.red * level), none, none, none,
            wl_fixed_from_double(light.green * level), none, none, none, wl_fixed_from_double(light.blue * level));
    }
    m_manager->commit();
}

} // namespace caelestia::display
