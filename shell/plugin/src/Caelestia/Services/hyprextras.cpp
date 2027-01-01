#include "hyprextras.hpp"

#include <qdir.h>
#include <qjsonarray.h>
#include <qlocalsocket.h>
#include <qloggingcategory.h>
#include <qqmlengine.h>
#include <qsharedpointer.h>
#include <qvariant.h>

#include <algorithm>
#include <utility>

#include "config/rootnodes.hpp"
#include "core/toaster.hpp"
#include "util/i18n.hpp"

namespace caelestia::shell::services::hypr {

namespace {

Q_LOGGING_CATEGORY(lcHypr, "caelestia.services.hypr", QtInfoMsg)

using Qt::StringLiterals::operator""_s;

QString toLua(const QVariant& value) {
    switch (value.typeId()) {
    case QMetaType::Bool:
        return value.toBool() ? u"true"_s : u"false"_s;
    case QMetaType::Int:
    case QMetaType::LongLong:
    case QMetaType::Double:
        return value.toString();
    case QMetaType::QVariantMap: {
        QStringList fields;
        const auto map = value.toMap();
        for (auto it = map.constBegin(); it != map.constEnd(); ++it)
            fields << it.key() + u" = "_s + toLua(it.value());
        return u"{ "_s + fields.join(u", "_s) + u" }"_s;
    }
    default: {
        auto str = value.toString();
        str.replace(u'\\', u"\\\\"_s).replace(u'"', u"\\\""_s);
        return u'"' + str + u'"';
    }
    }
}

using util::i18n::mark;

const config::UtilitiesToasts* toastConfig() {
    return config::ConfigSingleton::instance()->utilities()->toasts();
}

void toastCapsLock(bool enabled) {
    if (!toastConfig()->capsLockChanged())
        return;

    const auto title = enabled ? mark(u"Caps lock enabled"_s) : mark(u"Caps lock disabled"_s);
    const auto message =
        enabled ? mark(u"Caps lock is currently enabled"_s) : mark(u"Caps lock is currently disabled"_s);
    const auto icon = enabled ? u"keyboard_capslock_badge"_s : u"keyboard_capslock"_s;
    Toaster::instance()->toast(title, message, icon);
}

void toastNumLock(bool enabled) {
    if (!toastConfig()->numLockChanged())
        return;

    const auto title = enabled ? mark(u"Num lock enabled"_s) : mark(u"Num lock disabled"_s);
    const auto message = enabled ? mark(u"Num lock is currently enabled"_s) : mark(u"Num lock is currently disabled"_s);
    const auto icon = enabled ? u"looks_one"_s : u"timer_1"_s;
    Toaster::instance()->toast(title, message, icon);
}

void toastKbLayout(const QString& layout) {
    if (!toastConfig()->kbLayoutChanged())
        return;

    Toaster::instance()->toast(
        // TRANSLATORS: %1 = an XKB keyboard layout name, e.g. English (US)
        mark(u"Keyboard layout changed"_s), mark(u"Layout changed to: %1"_s, { layout }), u"keyboard"_s);
}

bool isLayout(const QString& keymap) {
    return !keymap.isEmpty() && keymap != u"error"_s;
}

bool isVirtual(const QString& name) {
    return name.startsWith(u"hl-virtual-keyboard"_s);
}

QJsonObject mainKeyboard(const QJsonArray& keyboards) {
    const auto it = std::ranges::find_if(keyboards, [](const QJsonValue& keyboard) {
        return keyboard[u"main"].toBool();
    });
    return it == keyboards.end() ? QJsonObject() : it->toObject();
}

} // namespace

HyprExtras::HyprExtras(QObject* parent)
    : QObject(parent) {
    const auto his = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    if (his.isEmpty()) {
        qCWarning(lcHypr) << "$HYPRLAND_INSTANCE_SIGNATURE is unset. Unable to connect to Hyprland socket.";
        return;
    }

    auto hyprDir = u"%1/hypr/%2"_s.arg(qEnvironmentVariable("XDG_RUNTIME_DIR"), his);
    if (!QDir(hyprDir).exists()) {
        hyprDir = u"/tmp/hypr/"_s + his;

        if (!QDir(hyprDir).exists()) {
            qCWarning(lcHypr) << "Hyprland socket directory does not exist. Unable to connect to Hyprland socket.";
            return;
        }
    }

    m_requestSocket = hyprDir + u"/.socket.sock"_s;

    refreshOptions();
    refreshDevices();
}

void HyprExtras::message(const QString& message) {
    if (message.isEmpty())
        return;

    makeRequest(message, [](bool success, const QByteArray& res) {
        if (!success)
            qCWarning(lcHypr) << "message: request error:" << QString::fromUtf8(res);
    });
}

void HyprExtras::batchMessage(const QStringList& messages) {
    if (messages.isEmpty())
        return;

    makeRequest(u"[[BATCH]]"_s + messages.join(u";"_s), [](bool success, const QByteArray& res) {
        if (!success)
            qCWarning(lcHypr) << "batchMessage: request error:" << QString::fromUtf8(res);
    });
}

void HyprExtras::batchRequest(const QStringList& requests, const QJSValue& callback) {
    if (requests.isEmpty())
        return;

    makeRequest(u"[[BATCH]]"_s + requests.join(u';'), [callback, this](bool success, const QByteArray& res) {
        if (!success) {
            qCWarning(lcHypr) << "batchRequest: request error:" << QString::fromUtf8(res);
            return;
        }

        auto* const engine = qmlEngine(this);
        if (!engine)
            return;

        QJSValueList args;
        const auto replies = QString::fromUtf8(res.trimmed()).split(u"\n\n\n"_s);
        for (const auto& reply : replies) {
            QJsonParseError err{};
            const auto doc = QJsonDocument::fromJson(reply.toUtf8(), &err);
            args << (err.error == QJsonParseError::NoError ? engine->toScriptValue(doc.toVariant())
                                                           : engine->toScriptValue(reply));
        }

        callback.call(args);
    });
}

void HyprExtras::applyOptions(const QVariantMap& options) {
    if (options.isEmpty())
        return;

    QString request;
    request.reserve(12 + options.size() * 40);
    request += u"[[BATCH]]"_s;
    for (auto it = options.constBegin(); it != options.constEnd(); ++it) {
        const auto parts = it.key().split(u':');
        request += u"eval hl.config({ "_s + parts.join(u" = { "_s) + u" = "_s + toLua(it.value()) +
                   u" }"_s.repeated(parts.size() - 1) + u" });"_s;
    }

    makeRequest(request, [this](bool success, const QByteArray& res) {
        if (success)
            refreshOptions();
        else
            qCWarning(lcHypr) << "applyOptions: request error" << QString::fromUtf8(res);
    });
}

void HyprExtras::registerLayerRule(const QVariantMap& rule) {
    if (rule.isEmpty())
        return;

    const auto lua = u"hl.layer_rule("_s + toLua(rule) + u')';
    if (m_layerRules.contains(lua))
        return;

    m_layerRules << lua;
    message(u"eval "_s + lua);
}

void HyprExtras::configReloaded() {
    if (!m_layerRules.isEmpty())
        message(u"eval "_s + m_layerRules.join(u'\n'));
    refreshOptions();
}

void HyprExtras::refreshOptions() {
    makeSingleRequestJson(m_optionsRefresh, u"descriptions"_s, [this](bool success, const QJsonDocument& response) {
        if (!success)
            return;

        const auto options = response.array();
        bool dirty = false;

        for (const auto& o : std::as_const(options)) {
            const auto obj = o.toObject();
            const auto key = obj.value(u"value").toString();
            const auto value = obj.value(u"data").toObject().value(u"current").toVariant();
            if (m_options.value(key) != value) {
                dirty = true;
                m_options.insert(key, value);
            }
        }

        if (dirty)
            emit optionsChanged();
    });
}

void HyprExtras::refreshDevices() {
    makeSingleRequestJson(m_devicesRefresh, u"devices"_s, [this](bool success, const QJsonDocument& response) {
        if (success)
            updateKeyboards(response.object().value(u"keyboards").toArray());
    });
}

void HyprExtras::updateKeyboards(const QJsonArray& keyboards) {
    if (keyboards == m_keyboards)
        return;

    const auto before = std::exchange(m_keyboards, keyboards);
    emit keyboardsChanged();

    const auto now = mainKeyboard(keyboards);
    const auto old = std::ranges::find_if(before, [&now](const QJsonValue& keyboard) {
        return keyboard[u"address"] == now[u"address"];
    });
    if (now.isEmpty() || old == before.end())
        return;

    const auto keymap = now[u"active_keymap"].toString();
    const auto oldKeymap = (*old)[u"active_keymap"].toString();
    if (keymap != oldKeymap && !isVirtual(now[u"name"].toString()) && isLayout(keymap) && isLayout(oldKeymap))
        toastKbLayout(keymap);
    if (const bool on = now[u"capsLock"].toBool(); on != (*old)[u"capsLock"].toBool()) {
        toastCapsLock(on);
        emit lockKeyChanged(u"caps"_s, on);
    }
    if (const bool on = now[u"numLock"].toBool(); on != (*old)[u"numLock"].toBool()) {
        toastNumLock(on);
        emit lockKeyChanged(u"num"_s, on);
    }
}

void HyprExtras::makeSingleRequestJson(
    SocketState& state, const QString& request, const std::function<void(bool, QJsonDocument)>& callback) {
    if (state.socket)
        state.socket->deleteLater();

    ++state.generation;
    const auto generation = state.generation;

    state.socket = makeRequestJson(request, [&state, generation, callback](bool success, const QJsonDocument& res) {
        if (generation == state.generation)
            callback(success, res);
    });
}

HyprExtras::SocketPtr HyprExtras::makeRequestJson(
    const QString& request, const std::function<void(bool, QJsonDocument)>& callback) {
    return makeRequest(u"j/"_s + request, [callback](bool success, const QByteArray& response) {
        QJsonParseError err{};
        const auto doc = QJsonDocument::fromJson(response, &err);
        callback(success && err.error == QJsonParseError::NoError, doc);
    });
}

HyprExtras::SocketPtr HyprExtras::makeRequest(
    const QString& request, const std::function<void(bool, QByteArray)>& callback) {
    if (m_requestSocket.isEmpty())
        return {};

    auto* const socket = new QLocalSocket(this);
    const auto buffer = QSharedPointer<QByteArray>::create();

    QObject::connect(socket, &QLocalSocket::connected, this, [socket, request] {
        socket->write(request.toUtf8());
        socket->flush();
    });

    QObject::connect(socket, &QLocalSocket::readyRead, this, [socket, buffer] {
        buffer->append(socket->readAll());
    });

    // Hyprland closes the socket once the full response is written
    QObject::connect(socket, &QLocalSocket::errorOccurred, this, [=](QLocalSocket::LocalSocketError err) {
        if (err == QLocalSocket::PeerClosedError) {
            buffer->append(socket->readAll());
            callback(true, std::move(*buffer));
        } else {
            qCWarning(lcHypr) << "makeRequest: error making request:" << err << "| request:" << request;
            callback(false, {});
        }
        socket->deleteLater();
    });

    socket->connectToServer(m_requestSocket);

    return socket;
}

} // namespace caelestia::shell::services::hypr
