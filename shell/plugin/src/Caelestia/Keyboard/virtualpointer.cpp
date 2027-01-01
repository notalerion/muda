// SPDX-License-Identifier: GPL-3.0-or-later
// From: virtualkeyboard.cpp
#include "virtualpointer.hpp"

#include "connection.hpp"
#include "qwayland-wlr-virtual-pointer-unstable-v1.h"

namespace caelestia::keyboard {

class PointerManager : public Manager<QtWayland::zwlr_virtual_pointer_manager_v1> {};

class PointerDevice : public Device<QtWayland::zwlr_virtual_pointer_v1> {
    using Device::Device;
};

VirtualPointer::VirtualPointer(QObject* parent)
    : QObject(parent)
    , m_pointers(std::make_unique<PointerManager>()) {
    connect(m_pointers.get(), &QWaylandClientExtension::activeChanged, this, &VirtualPointer::connectDevice);
    connectDevice();
}

VirtualPointer::~VirtualPointer() {
    releaseAll();
}

bool VirtualPointer::ready() const {
    return m_device != nullptr;
}

void VirtualPointer::connectDevice() {
    const bool before = ready();
    hold(m_device, *m_pointers, [this](wl_seat* seat) {
        return std::make_unique<PointerDevice>(m_pointers->create_virtual_pointer(seat));
    });
    if (!m_device)
        m_pressed.clear();
    if (before != ready())
        emit readyChanged();
}

void VirtualPointer::move(qreal dx, qreal dy) {
    if (!m_device)
        return;
    m_device->motion(now(), wl_fixed_from_double(dx), wl_fixed_from_double(dy));
    m_device->frame();
}

void VirtualPointer::press(int button) {
    if (!m_device || m_pressed.contains(button))
        return;
    m_pressed.insert(button);
    sendButton(button, true);
}

void VirtualPointer::release(int button) {
    if (m_pressed.remove(button))
        sendButton(button, false);
}

void VirtualPointer::releaseAll() {
    const auto pressed = m_pressed;
    for (const int button : pressed)
        release(button);
}

void VirtualPointer::sendButton(int button, bool pressed) {
    if (!m_device)
        return;
    m_device->button(now(), static_cast<uint32_t>(button),
        pressed ? WL_POINTER_BUTTON_STATE_PRESSED : WL_POINTER_BUTTON_STATE_RELEASED);
    m_device->frame();
}

} // namespace caelestia::keyboard
