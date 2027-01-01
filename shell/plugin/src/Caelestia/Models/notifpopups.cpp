#include "notifpopups.hpp"

#include <algorithm>

#include "config/rootnodes.hpp"

namespace caelestia::shell::models {

namespace {

constexpr qsizetype k_mostStandingPrograms = 3;

} // namespace

NotifPopups::NotifPopups(QObject* parent)
    : QObject(parent)
    , m_groups(this) {}

NotifPopups::~NotifPopups() {
    if (m_store)
        m_store->m_popups.removeOne(this);
}

NotifStore* NotifPopups::store() const {
    return m_store;
}

void NotifPopups::setStore(NotifStore* store) {
    if (m_store == store)
        return;

    if (m_store) {
        m_store->m_popups.removeOne(this);
        QObject::disconnect(m_store, nullptr, this, nullptr);
        closeAll();
    }

    m_store = store;
    if (m_store) {
        m_store->m_popups.append(this);
        QObject::connect(m_store, &QObject::destroyed, this, [this] {
            m_store = nullptr;
            closeAll();
        });
    }

    emit storeChanged();
}

bool NotifPopups::fullscreen() const {
    return m_fullscreen;
}

void NotifPopups::setFullscreen(bool fullscreen) {
    if (m_fullscreen == fullscreen)
        return;

    m_fullscreen = fullscreen;
    emit fullscreenChanged();

    const auto* const cfg = config::ConfigSingleton::instance()->notifs();
    if (!m_fullscreen || !cfg->expire())
        return;
    for (auto it = m_popups.cbegin(); it != m_popups.cend(); ++it) {
        if (it.key()->stands())
            it->timer->start(cfg->fullscreenExpireTimeout());
    }
}

QQmlListProperty<NotifGroup> NotifPopups::groups() {
    return m_groups.qmlList();
}

void NotifPopups::hold(NotifData* notif) {
    const auto it = m_popups.find(notif);
    if (it == m_popups.end() || !it->timer->isActive())
        return;

    it->remaining = it->timer->remainingTime();
    it->timer->stop();
}

void NotifPopups::release(NotifData* notif) {
    const auto it = m_popups.find(notif);
    if (it == m_popups.end() || it->timer->isActive() || it->remaining < 0)
        return;

    it->timer->start(it->remaining);
}

void NotifPopups::dismiss(NotifData* notif) {
    if (m_store)
        m_store->closePopup(notif);
}

void NotifPopups::offer(NotifData* notif, bool overFullscreen) {
    const auto* const cfg = config::ConfigSingleton::instance()->notifs();
    if (m_fullscreen && !overFullscreen && cfg->fullscreen() == config::NotifsFullscreen::Off)
        return;

    if (notif->stands())
        makeRoomFor(notif);

    auto* const timer = new QTimer(this);
    timer->setSingleShot(true);
    QObject::connect(timer, &QTimer::timeout, this, [this, notif] {
        close(notif);
    });
    m_popups.insert(notif, { .timer = timer });

    if (m_groups.add(notif))
        emit groupsChanged();

    if (!cfg->expire())
        return;

    const auto useFullscreenTimeout = m_fullscreen && (notif->stands() || !notif->hasCustomTimeout());
    if (useFullscreenTimeout)
        timer->start(cfg->fullscreenExpireTimeout());
    else if (!notif->stands())
        timer->start(notif->expireTimeout());
}

void NotifPopups::makeRoomFor(NotifData* notif) {
    QList<NotifData*> standing;
    for (auto it = m_popups.cbegin(); it != m_popups.cend(); ++it) {
        if (it.key()->stands())
            standing << it.key();
    }

    const auto others = std::ranges::partition(standing, [notif](const NotifData* n) {
        return n->appName() == notif->appName();
    });
    const auto excess = std::ranges::ssize(others) - (k_mostStandingPrograms - 1);
    std::ranges::sort(others, {}, &NotifData::createdAt);
    const auto end = others.begin() + std::max<qsizetype>(0, excess);
    const QList<NotifData*> leaving(standing.begin(), end);
    for (auto* const n : leaving)
        close(n);
}

void NotifPopups::close(NotifData* notif) {
    const auto popup = m_popups.take(notif);
    if (!popup.timer)
        return;

    popup.timer->deleteLater();
    if (m_groups.remove(notif))
        emit groupsChanged();
}

void NotifPopups::closeAll() {
    if (m_popups.isEmpty())
        return;

    for (auto it = m_popups.cbegin(); it != m_popups.cend(); ++it) {
        it->timer->deleteLater();
        m_groups.remove(it.key());
    }
    m_popups.clear();
    emit groupsChanged();
}

void NotifPopups::regroup(NotifData* notif) {
    if (!m_groups.contains(notif))
        return;

    const auto removed = m_groups.remove(notif);
    const auto added = m_groups.add(notif);
    if (removed || added)
        emit groupsChanged();
}

} // namespace caelestia::shell::models
