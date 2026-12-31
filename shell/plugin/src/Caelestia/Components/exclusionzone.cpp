// SPDX-License-Identifier: GPL-3.0-or-later
#include "exclusionzone.hpp"

#include <qguiapplication.h>
#include <qhash.h>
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
constexpr quint32 seatVersion = 1;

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
    wl_shm* shm = nullptr;
    wl_seat* seat = nullptr;
    wl_pointer* pointer = nullptr;
    QSet<ExclusionZone*> waiting;
    QHash<wl_surface*, ExclusionZone*> sensitive;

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
            shm = static_cast<wl_shm*>(wl_registry_bind(registry, id, &wl_shm_interface, 1));
        } else if (!seat && qstrcmp(name, wl_seat_interface.name) == 0) {
            seat = static_cast<wl_seat*>(wl_registry_bind(registry, id, &wl_seat_interface, seatVersion));
            static const wl_seat_listener listener = {
                [](void* data, wl_seat*, quint32 able) {
                    static_cast<Globals*>(data)->able(able & WL_SEAT_CAPABILITY_POINTER);
                },
                [](void*, wl_seat*, const char*) {},
            };
            wl_seat_add_listener(seat, &listener, this);
        }
        if (shell && shm) {
            for (auto* zone : std::exchange(waiting, {}))
                zone->show();
        }
    }

    void able(bool points) {
        if (points == (pointer != nullptr))
            return;
        if (!points) {
            wl_pointer_destroy(std::exchange(pointer, nullptr));
            for (auto* zone : std::as_const(sensitive))
                zone->setHovered(false);
            return;
        }
        pointer = wl_seat_get_pointer(seat);
        static wl_pointer_listener listener = {};
        listener.enter = [](void* data, wl_pointer*, quint32, wl_surface* on, wl_fixed_t, wl_fixed_t) {
            static_cast<Globals*>(data)->hover(on, true);
        };
        listener.leave = [](void* data, wl_pointer*, quint32, wl_surface* on) {
            static_cast<Globals*>(data)->hover(on, false);
        };
        listener.motion = [](void*, wl_pointer*, quint32, wl_fixed_t, wl_fixed_t) {};
        listener.button = [](void*, wl_pointer*, quint32, quint32, quint32, quint32) {};
        listener.axis = [](void*, wl_pointer*, quint32, quint32, wl_fixed_t) {};
        wl_pointer_add_listener(pointer, &listener, this);
    }

    void hover(wl_surface* on, bool hovered) {
        if (auto* zone = sensitive.value(on))
            zone->setHovered(hovered);
    }

    [[nodiscard]] wl_buffer* clearPicture(QSize size) const {
        const int bytes = size.width() * size.height() * 4;
        wl_buffer* made = nullptr;
        const int fd = memfd_create("exclusion-zone", MFD_CLOEXEC);
        if (fd >= 0 && ftruncate(fd, bytes) == 0) {
            auto* pool = wl_shm_create_pool(shm, fd, bytes);
            made = wl_shm_pool_create_buffer(pool, 0, size.width(), size.height(), size.width() * 4, WL_SHM_FORMAT_ARGB8888);
            wl_shm_pool_destroy(pool);
        }
        if (fd >= 0)
            close(fd);
        return made;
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
    m_hovered = false;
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

QSize ExclusionZone::size() const {
    return m_size;
}

void ExclusionZone::setSize(QSize size) {
    size = size.expandedTo({ 1, 1 });
    if (m_size == size)
        return;
    m_size = size;
    emit sizeChanged();
    if (m_complete) {
        hide();
        show();
    }
}

bool ExclusionZone::hovered() const {
    return m_hovered;
}

void ExclusionZone::setHovered(bool hovered) {
    if (m_hovered == hovered)
        return;
    m_hovered = hovered;
    emit hoveredChanged();
}

void ExclusionZone::componentComplete() {
    m_complete = true;
    show();
}

void ExclusionZone::show() {
    auto& all = globals();
    if (!all.display || m_layer)
        return;
    if (!all.shell || !all.shm) {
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

    if (m_sensitive) {
        all.sensitive.insert(m_surface, this);
    } else {
        auto* nothing = wl_compositor_create_region(all.compositor);
        wl_surface_set_input_region(m_surface, nothing);
        wl_region_destroy(nothing);
    }

    const quint32 anchor = m_edge == Qt::TopEdge ? 1 : m_edge == Qt::BottomEdge ? 2 : m_edge == Qt::LeftEdge ? 4 : 8;
    request(m_layer, SetSize, quint32(m_size.width()), quint32(m_size.height()));
    request(m_layer, SetAnchor, anchor);
    request(m_layer, SetZone, m_zone);
    wl_surface_commit(m_surface);
}

void ExclusionZone::hide() {
    if (!m_layer)
        return;
    request(std::exchange(m_layer, nullptr), Destroy);
    globals().sensitive.remove(m_surface);
    wl_surface_destroy(std::exchange(m_surface, nullptr));
    if (m_picture)
        wl_buffer_destroy(std::exchange(m_picture, nullptr));
    m_mapped = false;
    setHovered(false);
}

void ExclusionZone::configured(quint32 serial) {
    request(m_layer, Acknowledge, serial);
    if (!m_mapped) {
        m_picture = globals().clearPicture(m_size);
        wl_surface_attach(m_surface, m_picture, 0, 0);
    }
    m_mapped = true;
    wl_surface_commit(m_surface);
}

void ExclusionZone::closed() {
    hide(); // the screen is gone; another one makes a new zone
}

} // namespace caelestia::components
