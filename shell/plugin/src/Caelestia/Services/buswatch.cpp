#include "buswatch.hpp"

#include <qdbusargument.h>
#include <qdbusconnection.h>
#include <qdbuspendingcall.h>
#include <qdbuspendingreply.h>

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

const auto k_bus = u"org.freedesktop.DBus"_s;
const auto k_owner = u"NameOwnerChanged"_s;

} // namespace

BusWatch::BusWatch(QObject* parent)
    : QObject(parent) {
    connect(this, &BusWatch::enabledChanged, this, &BusWatch::apply);
}

bool BusWatch::running() const {
    return m_running;
}

void BusWatch::classBegin() {}

void BusWatch::componentComplete() {
    m_complete = true;
    apply();
}

void BusWatch::apply() {
    if (!m_complete || m_enabled == m_connected)
        return;
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) {
        setRunning(false);
        return;
    }
    const auto change = [&](const QString& service, const QString& iface, const QString& member, const QStringList& first) {
        if (m_enabled)
            bus.connect(service, {}, iface, member, first, {}, this, SLOT(handle(QDBusMessage)));
        else
            bus.disconnect(service, {}, iface, member, first, {}, this, SLOT(handle(QDBusMessage)));
    };
    if (!m_service.isEmpty())
        change(k_bus, k_bus, k_owner, { m_service });
    for (const auto& match : std::as_const(m_matches)) {
        const auto parts = match.split(u' ', Qt::SkipEmptyParts);
        if (parts.size() >= 2)
            change(m_service, parts[0], parts[1], parts.mid(2));
    }
    m_connected = m_enabled;
    if (!m_enabled || m_service.isEmpty())
        return;

    auto ask = QDBusMessage::createMethodCall(k_bus, u"/org/freedesktop/DBus"_s, k_bus, u"NameHasOwner"_s);
    ask.setArguments({ m_service });
    auto* const call = new QDBusPendingCallWatcher(bus.asyncCall(ask), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call] {
        const QDBusPendingReply<bool> reply = *call;
        call->deleteLater();
        if (!reply.isError())
            setRunning(reply.value());
    });
}

void BusWatch::setRunning(bool running) {
    if (m_running == running)
        return;
    m_running = running;
    emit runningChanged();
}

void BusWatch::handle(const QDBusMessage& message) {
    const auto args = message.arguments();
    if (message.member() == k_owner && message.interface() == k_bus) {
        setRunning(!args.value(2).toString().isEmpty());
        emit received(k_owner, {});
        return;
    }
    QStringList names;
    if (message.member() == u"PropertiesChanged"_s)
        names = qdbus_cast<QVariantMap>(args.value(1)).keys() + args.value(2).toStringList();
    if (message.member() == u"StateChanged"_s) {
        names << message.path();
        for (const auto& arg : args)
            names << arg.toString();
    }
    emit received(message.member(), names);
}

} // namespace caelestia::shell::services
