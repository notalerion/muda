#include "tickingservice.hpp"

#include <qhash.h>
#include <qlist.h>
#include <qloggingcategory.h>
#include <qpointer.h>
#include <qtimer.h>

#include "config/rootnodes.hpp"

namespace caelestia::shell::services {

namespace {

Q_LOGGING_CATEGORY(lcTickingService, "caelestia.services.tickingservice", QtInfoMsg)

QBindable<int> defaultBindableInterval() {
    return QBindable<int>(config::ConfigSingleton::instance()->dashboard(), "resourceUpdateInterval");
}

} // namespace

// One shared QTimer per interval so all services ticking at the same rate wake the main thread together.
class SharedTickHub {
public:
    static SharedTickHub& instance() {
        static SharedTickHub s_hub;
        return s_hub;
    }

    void subscribe(int interval, TickingService* svc) {
        if (interval <= 0 || !svc)
            return;

        auto& bucket = m_buckets[interval];
        if (!bucket.subscribers.contains(svc))
            bucket.subscribers.append(svc);

        if (!bucket.timer) {
            bucket.timer = new QTimer();
            bucket.timer->setSingleShot(false);
            bucket.timer->setInterval(interval);
            QObject::connect(bucket.timer, &QTimer::timeout, bucket.timer, [this, interval] {
                fire(interval);
            });
        }
        if (!bucket.timer->isActive())
            bucket.timer->start(interval);
    }

    void unsubscribe(int interval, TickingService* svc) {
        const auto it = m_buckets.find(interval);
        if (it == m_buckets.end())
            return;

        it->subscribers.removeAll(svc);
        it->subscribers.removeAll(nullptr);
        if (it->subscribers.isEmpty()) {
            if (it->timer) {
                it->timer->stop();
                it->timer->deleteLater();
            }
            m_buckets.erase(it);
        }
    }

private:
    struct Bucket {
        QTimer* timer = nullptr;
        QList<QPointer<TickingService>> subscribers;
    };

    void fire(int interval) {
        const auto it = m_buckets.find(interval);
        if (it == m_buckets.end())
            return;

        // Snapshot in case a tick() calls applyInterval() or unsubscribes.
        const auto snapshot = it->subscribers;
        for (const auto& ptr : snapshot) {
            if (auto* svc = ptr.data(); svc && svc->m_running && svc->m_interval == interval)
                svc->tick();
        }
    }

    QHash<int, Bucket> m_buckets;
};

TickingService::TickingService(QObject* parent)
    : TickingService(defaultBindableInterval(), parent) {}

TickingService::TickingService(int interval, QObject* parent)
    : Service(parent)
    , m_interval(interval) {}

TickingService::TickingService(QBindable<int> interval, QObject* parent)
    : TickingService(interval.value(), parent) {
    if (!interval.isValid())
        qCFatal(lcTickingService) << "Invalid interval bindable";

    m_intervalNotifier = interval.addNotifier([this, interval] {
        applyInterval(interval.value());
    });
}

TickingService::~TickingService() {
    if (m_running)
        SharedTickHub::instance().unsubscribe(m_interval, this);
}

int TickingService::updateInterval() const {
    return m_interval;
}

void TickingService::start() {
    m_running = true;
    onStarted();
    if (m_interval > 0)
        SharedTickHub::instance().subscribe(m_interval, this);

    tick();
}

void TickingService::stop() {
    m_running = false;
    SharedTickHub::instance().unsubscribe(m_interval, this);
    onStopped();
}

void TickingService::applyInterval(int ms) {
    if (ms <= 0 || ms == m_interval)
        return;

    const int prev = m_interval;
    m_interval = ms;
    if (m_running) {
        SharedTickHub::instance().unsubscribe(prev, this);
        SharedTickHub::instance().subscribe(m_interval, this);
    }

    emit updateIntervalChanged();
}

} // namespace caelestia::shell::services
