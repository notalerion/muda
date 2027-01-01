// SPDX-License-Identifier: GPL-3.0-or-later
// From: virtualkeyboard.cpp
#pragma once

#include <QtWaylandClient/qwaylandclientextension.h>
#include <qelapsedtimer.h>
#include <qguiapplication.h>

#include <wayland-client.h>

#include <memory>

namespace caelestia::keyboard {

inline wl_seat* seat() {
    auto* wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
    return wayland ? wayland->seat() : nullptr;
}

inline quint32 now() {
    static const QElapsedTimer s_clock = [] {
        QElapsedTimer t;
        t.start();
        return t;
    }();
    return static_cast<quint32>(s_clock.elapsed());
}

// What the compositor offers; activeChanged tells when it comes and goes
template <typename Protocol>
class Manager : public QWaylandClientExtensionTemplate<Manager<Protocol>>, public Protocol {
public:
    Manager()
        : QWaylandClientExtensionTemplate<Manager<Protocol>>(1) {
        this->initialize();
    }

    ~Manager() override {
        if constexpr (requires { this->Protocol::destroy(); }) {
            if (this->isActive())
                this->Protocol::destroy();
        }
    }
    Q_DISABLE_COPY_MOVE(Manager)
};

// What a manager made for the seat
template <typename Protocol> class Device : public Protocol {
public:
    using Protocol::Protocol;

    ~Device() override { this->destroy(); }
    Q_DISABLE_COPY_MOVE(Device)
};

// There while the compositor offers its manager
template <typename Held, typename Make>
void hold(std::unique_ptr<Held>& held, const QWaylandClientExtension& manager, Make make) {
    if (!manager.isActive())
        held.reset();
    else if (!held && seat())
        held = make(seat());
}

} // namespace caelestia::keyboard
