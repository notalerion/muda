// SPDX-License-Identifier: GPL-3.0-or-later
#include "exclusionzone.hpp"

#include <qguiapplication.h>
#include <qset.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

namespace caelestia::components {

namespace {

// wlr-layer-shell-unstable-v1, version 1: only what is needed here, so that no protocol file has to be translated
extern const wl_interface layerSurfaceInterface;

const wl_interface* noTypes[] = { nullptr, nullptr, nullptr, nullptr };
const wl_interface* surfaceTypes[] = { &layerSurfaceInterface, &wl_surface_interface, &wl_output_interface,
    nullptr, nullptr };

const wl_message shellRequests[] = { { "get_layer_surface", "no?ous", surfaceTypes } };
const wl_interface layerShellInterface = { "zwlr_layer_shell_v1", 1, 1, shellRequests, 0, nullptr };

const wl_message layerRequests[] = {
    { "set_size", "uu", noTypes },
    { "set_anchor", "u", noTypes },
    { "set_exclusive_zone", "i", noTypes },
    { "set_margin", "iiii", noTypes },
    { "set_keyboard_interactivity", "u", noTypes },
    { "get_popup", "o", noTypes },
    { "ack_configure", "u", noTypes },
    { "destroy", "", noTypes },
};
const wl_message layerEvents[] = { { "configure", "uuu", noTypes }, { "closed", "", noTypes } };
const wl_interface layerSurfaceInterface = { "zwlr_layer_surface_v1", 1, 8, layerRequests, 2, layerEvents };

enum LayerRequest { SetSize = 0, SetAnchor = 1, SetZone = 2, Acknowledge = 6, Destroy = 7 };
constexpr quint32 layerTop = 2;

struct LayerEvents {
    void (*configure)(void*, wl_proxy*, quint32, quint32, quint32);
    void (*closed)(void*, wl_proxy*);
};
const LayerEvents layerListener = {
    [](void* zone, wl_proxy*, quint32 serial, quint32, quint32) { static_cast<ExclusionZone*>(zone)->configured(serial); },
    [](void* zone, wl_proxy*) { static_cast<ExclusionZone*>(zone)->closed(); },
};

template <typename... Args> void request(wl_proxy* layer, LayerRequest what, Args... args) {
    wl_proxy_marshal_flags(layer, what, nullptr, 1, what == Destroy ? WL_MARSHAL_FLAG_DESTROY : 0, args...);
}

// What the compositor offers, asked for once
struct Globals {
    wl_display* display = nullptr;
    wl_compositor* compositor = nullptr;
    wl_proxy* shell = nullptr;
    wl_buffer* pixel = nullptr;
    QSet<ExclusionZone*> waiting;

    Globals() {
        auto* wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
        if (!wayland)
            return;
        display = wayland->display();
        compositor = wayland->compositor();
        static const wl_registry_listener listener = {
            [](void* data, wl_registry* registry, quint32 id, const char* name, quint32) {
                static_cast<Globals*>(data)->offered(registry, id, name);
            },
            [](void*, wl_registry*, quint32) {},
        };
        wl_registry_add_listener(wl_display_get_registry(display), &listener, this);
    }

    void offered(wl_registry* registry, quint32 id, const char* name) {
        if (qstrcmp(name, layerShellInterface.name) == 0) {
            shell = static_cast<wl_proxy*>(wl_registry_bind(registry, id, &layerShellInterface, 1));
        } else if (qstrcmp(name, wl_shm_interface.name) == 0) {
            auto* shm = static_cast<wl_shm*>(wl_registry_bind(registry, id, &wl_shm_interface, 1));
            const int fd = memfd_create("exclusion-zone", MFD_CLOEXEC);
            if (fd >= 0 && ftruncate(fd, 4) == 0) {
                auto* pool = wl_shm_create_pool(shm, fd, 4);
                pixel = wl_shm_pool_create_buffer(pool, 0, 1, 1, 4, WL_SHM_FORMAT_ARGB8888);
                wl_shm_pool_destroy(pool);
            }
            if (fd >= 0)
                close(fd);
            wl_shm_destroy(shm);
        }
        if (shell && pixel) {
            for (auto* zone : std::exchange(waiting, {}))
                zone->show();
        }
    }
};

Globals& globals() {
    static Globals instance;
    return instance;
}

} // namespace

ExclusionZone::ExclusionZone(QObject* parent)
    : QObject(parent) {}

ExclusionZone::~ExclusionZone() {
    if (!qGuiApp)
        return; // the connection is gone, and all surfaces with it
    globals().waiting.remove(this);
    hide();
}

QString ExclusionZone::screen() const {
    return m_screen;
}

void ExclusionZone::setScreen(const QString& screen) {
    if (m_screen == screen)
        return;
    m_screen = screen;
    emit screenChanged();
    if (m_complete) {
        hide();
        show();
    }
}

int ExclusionZone::zone() const {
    return m_zone;
}

void ExclusionZone::setZone(int zone) {
    if (m_zone == zone)
        return;
    m_zone = zone;
    emit zoneChanged();
    if (m_layer) {
        request(m_layer, SetZone, m_zone);
        if (m_mapped)
            wl_surface_commit(m_surface);
    }
}

void ExclusionZone::componentComplete() {
    m_complete = true;
    show();
}

void ExclusionZone::show() {
    auto& all = globals();
    if (!all.display || m_layer)
        return;
    if (!all.shell || !all.pixel) {
        all.waiting.insert(this);
        return;
    }

    wl_output* output = nullptr;
    for (auto* screen : QGuiApplication::screens()) {
        auto* wayland = screen->name() == m_screen ? screen->nativeInterface<QNativeInterface::QWaylandScreen>() : nullptr;
        if (wayland)
            output = wayland->output();
    }
    if (!output)
        return;

    m_surface = wl_compositor_create_surface(all.compositor);
    m_layer = wl_proxy_marshal_flags(all.shell, 0, &layerSurfaceInterface, 1, 0, nullptr, m_surface, output, layerTop,
        m_name.toUtf8().constData());
    wl_proxy_add_listener(m_layer, reinterpret_cast<void (**)()>(const_cast<LayerEvents*>(&layerListener)), this);

    // Clicks go through
    auto* nothing = wl_compositor_create_region(all.compositor);
    wl_surface_set_input_region(m_surface, nothing);
    wl_region_destroy(nothing);

    const quint32 anchor = m_edge == Qt::TopEdge ? 1 : m_edge == Qt::BottomEdge ? 2 : m_edge == Qt::LeftEdge ? 4 : 8;
    request(m_layer, SetSize, 1U, 1U);
    request(m_layer, SetAnchor, anchor);
    request(m_layer, SetZone, m_zone);
    wl_surface_commit(m_surface);
}

void ExclusionZone::hide() {
    if (!m_layer)
        return;
    request(std::exchange(m_layer, nullptr), Destroy);
    wl_surface_destroy(std::exchange(m_surface, nullptr));
    m_mapped = false;
}

void ExclusionZone::configured(quint32 serial) {
    request(m_layer, Acknowledge, serial);
    if (!m_mapped)
        wl_surface_attach(m_surface, globals().pixel, 0, 0);
    m_mapped = true;
    wl_surface_commit(m_surface);
}

void ExclusionZone::closed() {
    hide(); // the screen is gone; another one makes a new zone
}

} // namespace caelestia::components
