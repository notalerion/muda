// SPDX-License-Identifier: GPL-3.0-or-later
// New: see virtualkeyboard.hpp
#include "virtualkeyboard.hpp"

#include <qhash.h>
#include <qscopeguard.h>

#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon-keysyms.h>
#include <xkbcommon/xkbcommon.h>

#include <array>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <utility>

#include "connection.hpp"
#include "qwayland-input-method-unstable-v2.h"
#include "qwayland-virtual-keyboard-unstable-v1.h"

namespace caelestia::keyboard {

using namespace Qt::StringLiterals;

namespace {

constexpr int XKB_OFFSET = 8;
constexpr int LAST_CODE = 127;
constexpr xkb_level_index_t LEVELS = 4;

QString written(xkb_keysym_t sym) {
    static const QHash<xkb_keysym_t, QString> s_dead{
        { XKB_KEY_dead_grave, u"`"_s },
        { XKB_KEY_dead_acute, u"´"_s },
        { XKB_KEY_dead_circumflex, u"^"_s },
        { XKB_KEY_dead_tilde, u"~"_s },
        { XKB_KEY_dead_macron, u"¯"_s },
        { XKB_KEY_dead_breve, u"˘"_s },
        { XKB_KEY_dead_abovedot, u"˙"_s },
        { XKB_KEY_dead_diaeresis, u"¨"_s },
        { XKB_KEY_dead_abovering, u"˚"_s },
        { XKB_KEY_dead_doubleacute, u"˝"_s },
        { XKB_KEY_dead_caron, u"ˇ"_s },
        { XKB_KEY_dead_cedilla, u"¸"_s },
        { XKB_KEY_dead_ogonek, u"˛"_s },
    };
    if (const auto dead = s_dead.constFind(sym); dead != s_dead.cend())
        return *dead;
    const auto text = QString::fromUcs4(std::array{ static_cast<char32_t>(xkb_keysym_to_utf32(sym)) }.data(), 1);
    return text.at(0).isPrint() || text.at(0).isSurrogate() ? text : QString();
}

QVariantMap labelsOf(xkb_keymap* keymap) {
    QVariantMap labels;
    for (int code = 1; code <= LAST_CODE; ++code) {
        const auto key = static_cast<xkb_keycode_t>(code + XKB_OFFSET);
        QStringList levels;
        for (xkb_level_index_t level = 0; level < LEVELS; ++level) {
            const xkb_keysym_t* syms = nullptr;
            const bool one = xkb_keymap_key_get_syms_by_level(keymap, key, 0, level, &syms) == 1;
            levels.append(one ? written(syms[0]) : QString());
        }
        if (!levels.first().isEmpty())
            labels.insert(QString::number(code), levels);
    }
    return labels;
}

} // namespace

class KeyboardManager : public Manager<QtWayland::zwp_virtual_keyboard_manager_v1> {};

class KeyboardDevice : public Device<QtWayland::zwp_virtual_keyboard_v1> {
    using Device::Device;
};

class FieldManager : public Manager<QtWayland::zwp_input_method_manager_v2> {};

class FieldWatch : public Device<QtWayland::zwp_input_method_v2> {
public:
    FieldWatch(::zwp_input_method_v2* method, std::function<void(bool)> told)
        : Device(method)
        , m_told(std::move(told)) {}

protected:
    void zwp_input_method_v2_activate() override { m_next = true; }

    void zwp_input_method_v2_deactivate() override { m_next = false; }

    void zwp_input_method_v2_done() override { m_told(m_next); }

    void zwp_input_method_v2_unavailable() override { m_told(false); }

private:
    std::function<void(bool)> m_told;
    bool m_next = false;
};

VirtualKeyboard::VirtualKeyboard(QObject* parent)
    : QObject(parent)
    , m_context(xkb_context_new(XKB_CONTEXT_NO_FLAGS), xkb_context_unref)
    , m_keymap(nullptr, xkb_keymap_unref)
    , m_state(nullptr, xkb_state_unref)
    , m_keyboards(std::make_unique<KeyboardManager>()) {
    connect(m_keyboards.get(), &QWaylandClientExtension::activeChanged, this, &VirtualKeyboard::connectDevice);
    connectDevice();
}

VirtualKeyboard::~VirtualKeyboard() {
    releaseAll();
}

QString VirtualKeyboard::layout() const {
    return m_layout;
}

void VirtualKeyboard::setLayout(const QString& layout) {
    if (m_layout == layout)
        return;
    m_layout = layout;
    emit layoutChanged();
    buildKeymap();
}

QString VirtualKeyboard::variant() const {
    return m_variant;
}

void VirtualKeyboard::setVariant(const QString& variant) {
    if (m_variant == variant)
        return;
    m_variant = variant;
    emit layoutChanged();
    buildKeymap();
}

QVariantMap VirtualKeyboard::labels() const {
    return m_labels;
}

bool VirtualKeyboard::ready() const {
    return m_ready;
}

bool VirtualKeyboard::capsLock() const {
    return m_capsLock;
}

bool VirtualKeyboard::watching() const {
    return m_watching;
}

void VirtualKeyboard::setWatching(bool watching) {
    if (m_watching == watching)
        return;
    m_watching = watching;
    emit watchingChanged();
    if (watching) {
        m_fields = std::make_unique<FieldManager>();
        connect(m_fields.get(), &QWaylandClientExtension::activeChanged, this, &VirtualKeyboard::connectWatch);
        connectWatch();
    } else {
        m_watch.reset();
        m_fields.reset();
        setFieldActive(false);
    }
}

bool VirtualKeyboard::fieldActive() const {
    return m_fieldActive;
}

void VirtualKeyboard::setFieldActive(bool active) {
    if (m_fieldActive == active)
        return;
    m_fieldActive = active;
    emit fieldActiveChanged();
}

void VirtualKeyboard::connectWatch() {
    hold(m_watch, *m_fields, [this](wl_seat* seat) {
        return std::make_unique<FieldWatch>(m_fields->get_input_method(seat), [this](bool active) {
            setFieldActive(active);
        });
    });
    if (!m_watch)
        setFieldActive(false);
}

void VirtualKeyboard::connectDevice() {
    hold(m_device, *m_keyboards, [this](wl_seat* seat) {
        return std::make_unique<KeyboardDevice>(m_keyboards->create_virtual_keyboard(seat));
    });
    sendKeymap();
}

void VirtualKeyboard::buildKeymap() {
    releaseAll();
    const auto layout = m_layout.toUtf8();
    const auto variant = m_variant.toUtf8();
    const xkb_rule_names names{
        .rules = "evdev",
        .model = "pc105",
        .layout = layout.constData(),
        .variant = variant.constData(),
        .options = "",
    };
    m_state.reset();
    m_keymap.reset(
        layout.isEmpty() ? nullptr : xkb_keymap_new_from_names(m_context.get(), &names, XKB_KEYMAP_COMPILE_NO_FLAGS));
    if (m_keymap)
        m_state.reset(xkb_state_new(m_keymap.get()));
    m_labels = m_keymap ? labelsOf(m_keymap.get()) : QVariantMap();
    emit labelsChanged();
    if (std::exchange(m_capsLock, false))
        emit capsLockChanged();
    sendKeymap();
}

void VirtualKeyboard::sendKeymap() {
    const bool sent = [this] {
        if (!m_device || !m_state)
            return false;
        const std::unique_ptr<char, void (*)(void*)> text(
            xkb_keymap_get_as_string(m_keymap.get(), XKB_KEYMAP_FORMAT_TEXT_V1), std::free);
        if (!text)
            return false;
        const QByteArrayView bytes(text.get(), static_cast<qsizetype>(std::strlen(text.get())) + 1);
        const int fd = memfd_create("muda-keymap", MFD_CLOEXEC);
        if (fd < 0)
            return false;
        const auto close = qScopeGuard([fd] {
            ::close(fd);
        });
        if (::write(fd, bytes.data(), static_cast<size_t>(bytes.size())) != bytes.size())
            return false;
        m_device->keymap(WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, static_cast<uint32_t>(bytes.size()));
        return true;
    }();
    if (m_ready == sent)
        return;
    m_ready = sent;
    emit readyChanged();
}

void VirtualKeyboard::press(int code) {
    if (!m_ready || code < 1 || code > LAST_CODE || m_pressed.contains(code))
        return;
    m_pressed.insert(code);
    sendKey(code, true);
}

void VirtualKeyboard::release(int code) {
    if (m_pressed.remove(code))
        sendKey(code, false);
}

void VirtualKeyboard::releaseAll() {
    const auto pressed = m_pressed;
    for (const int code : pressed)
        release(code);
}

void VirtualKeyboard::sendKey(int code, bool pressed) {
    if (!m_device || !m_state)
        return;
    m_device->key(
        now(), static_cast<uint32_t>(code), pressed ? WL_KEYBOARD_KEY_STATE_PRESSED : WL_KEYBOARD_KEY_STATE_RELEASED);
    const auto changed = xkb_state_update_key(
        m_state.get(), static_cast<xkb_keycode_t>(code + XKB_OFFSET), pressed ? XKB_KEY_DOWN : XKB_KEY_UP);
    if (changed == 0)
        return;
    const auto part = [this](xkb_state_component component) {
        return xkb_state_serialize_mods(m_state.get(), component);
    };
    m_device->modifiers(part(XKB_STATE_MODS_DEPRESSED), part(XKB_STATE_MODS_LATCHED), part(XKB_STATE_MODS_LOCKED), 0);
    const bool caps = xkb_state_mod_name_is_active(m_state.get(), XKB_MOD_NAME_CAPS, XKB_STATE_MODS_LOCKED) > 0;
    if (std::exchange(m_capsLock, caps) != caps)
        emit capsLockChanged();
}

} // namespace caelestia::keyboard
