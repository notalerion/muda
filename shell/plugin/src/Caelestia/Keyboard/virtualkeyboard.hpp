// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at ydotool (end4: needs a daemon that may write to /dev/uinput), wtype (a program for each key, its own
// keymap), wvkbd (keymaps of its own)
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qset.h>
#include <qvariant.h>

#include <memory>

struct xkb_context;
struct xkb_keymap;
struct xkb_state;

namespace caelestia::keyboard {

class KeyboardManager;
class KeyboardDevice;
class FieldManager;
class FieldWatch;

// A keyboard of the compositor that types what it is told, in the layout it is given
class VirtualKeyboard : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString layout READ layout WRITE setLayout NOTIFY layoutChanged)
    Q_PROPERTY(QString variant READ variant WRITE setVariant NOTIFY layoutChanged)
    // Code of the key (linux/input-event-codes.h) to what it writes: [plain, Shift, AltGr, Shift + AltGr]
    Q_PROPERTY(QVariantMap labels READ labels NOTIFY labelsChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(bool capsLock READ capsLock NOTIFY capsLockChanged)
    // Hears when a field for text is entered; no other input method can run meanwhile
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)
    Q_PROPERTY(bool fieldActive READ fieldActive NOTIFY fieldActiveChanged)

public:
    explicit VirtualKeyboard(QObject* parent = nullptr);
    ~VirtualKeyboard() override;

    [[nodiscard]] QString layout() const { return m_layout; }
    void setLayout(const QString& layout);
    [[nodiscard]] QString variant() const { return m_variant; }
    void setVariant(const QString& variant);
    [[nodiscard]] QVariantMap labels() const { return m_labels; }
    [[nodiscard]] bool ready() const { return m_ready; }
    [[nodiscard]] bool capsLock() const { return m_capsLock; }
    [[nodiscard]] bool watching() const { return m_watching; }
    void setWatching(bool watching);
    [[nodiscard]] bool fieldActive() const { return m_fieldActive; }

    Q_INVOKABLE void press(int code);
    Q_INVOKABLE void release(int code);
    Q_INVOKABLE void releaseAll();

signals:
    void layoutChanged();
    void labelsChanged();
    void readyChanged();
    void capsLockChanged();
    void watchingChanged();
    void fieldActiveChanged();

private:
    void buildKeymap();
    void connectDevice();
    void sendKeymap();
    void sendKey(int code, bool pressed);
    void connectWatch();
    void setFieldActive(bool active);

    QString m_layout;
    QString m_variant;
    QVariantMap m_labels;
    QSet<int> m_pressed;
    bool m_ready = false;
    bool m_capsLock = false;
    bool m_watching = false;
    bool m_fieldActive = false;

    std::unique_ptr<xkb_context, void (*)(xkb_context*)> m_context;
    std::unique_ptr<xkb_keymap, void (*)(xkb_keymap*)> m_keymap;
    std::unique_ptr<xkb_state, void (*)(xkb_state*)> m_state;
    std::unique_ptr<KeyboardManager> m_keyboards;
    std::unique_ptr<KeyboardDevice> m_device;
    std::unique_ptr<FieldManager> m_fields;
    std::unique_ptr<FieldWatch> m_watch;
};

} // namespace caelestia::keyboard
