// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Hyprland's Lua (cursor.move only jumps, send_key_state presses only in windows, not in panels),
// wlrctl (a program for each step) and ydotool (needs a daemon that may write to /dev/uinput)
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qset.h>

#include <memory>

namespace caelestia::keyboard {

class PointerManager;
class PointerDevice;

// A mouse of the compositor that goes and presses as it is told. Hyprland lets its buttons go when it ends
class VirtualPointer : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)

public:
    enum Button {
        Left = 0x110,
        Right = 0x111,
        Middle = 0x112,
    };
    Q_ENUM(Button)

    explicit VirtualPointer(QObject* parent = nullptr);
    ~VirtualPointer() override;

    [[nodiscard]] bool ready() const;

    Q_INVOKABLE void move(qreal dx, qreal dy);
    Q_INVOKABLE void press(int button);
    Q_INVOKABLE void release(int button);
    Q_INVOKABLE void releaseAll();

signals:
    void readyChanged();

private:
    void connectDevice();
    void sendButton(int button, bool pressed);

    QSet<int> m_pressed;
    std::unique_ptr<PointerManager> m_pointers;
    std::unique_ptr<PointerDevice> m_device;
};

} // namespace caelestia::keyboard
