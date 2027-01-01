// SPDX-License-Identifier: GPL-3.0-or-later
// From: updateApplicationPercentage in https://github.com/KDE/plasma-workspace/blob/Plasma/6.0/libnotificationmanager/jobsmodel_p.cpp
#pragma once
#include <KInhibitionJobTracker>
#include <KJob>
#include <KJobTrackerInterface>
#include <kio/jobtracker.h>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QGuiApplication>
#include <QHash>
#include <QPointer>
#include <QTimer>

namespace muda {

class Progress : public KJobTrackerInterface
{
    Q_OBJECT
public:
    static void begin()
    {
        static bool begun = false;
        if (begun) return;
        begun = true;
        KIO::setJobTracker(new Progress(KIO::getJobTracker(), qApp));
    }

    void registerJob(KJob *job) override
    {
        if (m_theirs) m_theirs->registerJob(job);
        if (m_isTold.contains(job)) return;
        m_isTold.insert(job, false);
        connect(job, &KJob::finished, this, &Progress::end);
        connect(job, &KJob::percentChanged, this, &Progress::tell);
        QTimer::singleShot(millisecondsUntilTold, job, [this, job] {
            if (!m_isTold.contains(job)) return;
            m_isTold[job] = true;
            m_failedUnseen = false;
            tell();
        });
        tell();
    }

    void unregisterJob(KJob *job) override
    {
        if (m_theirs) m_theirs->unregisterJob(job);
        if (m_awake && m_isTold.contains(job)) m_awake->unregisterJob(job);
        drop(job);
    }

private:
    static constexpr int millisecondsUntilTold = 500;

    Progress(KJobTrackerInterface *theirs, QObject *parent) : KJobTrackerInterface(parent), m_theirs(theirs)
    {
        connect(qApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
            if (state != Qt::ApplicationActive || !m_failedUnseen) return;
            m_failedUnseen = false;
            tell();
        });
        auto *keepers = new QDBusServiceWatcher(QStringLiteral("org.freedesktop.PowerManagement.Inhibit"), QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForRegistration, this);
        connect(keepers, &QDBusServiceWatcher::serviceRegistered, this, &Progress::askToStayAwakeAgain);
        auto *listeners = new QDBusServiceWatcher(QStringLiteral("com.canonical.Unity"), QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForRegistration, this);
        connect(listeners, &QDBusServiceWatcher::serviceRegistered, this, [this] {
            if (!m_isTold.isEmpty()) say();
        });
    }

    // KDE asks once for each job: https://invent.kde.org/frameworks/kjobwidgets/-/blob/v6.33.0/src/kinhibitionjobtracker.cpp
    void askToStayAwakeAgain()
    {
        const QList<KJob *> running = m_isTold.keys();
        if (m_awake)
            for (KJob *job : running) m_awake->unregisterJob(job);
        delete m_awake;
        m_awake = new KInhibitionJobTracker(this);
        for (KJob *job : running) m_awake->registerJob(job);
    }

    void end(KJob *job)
    {
        if (m_isTold.value(job) && job->error()) {
            ++m_unfinished;
            if (job->error() != KJob::KilledJobError && qApp->applicationState() != Qt::ApplicationActive) m_failedUnseen = true;
        }
        drop(job);
    }

    void drop(KJob *job)
    {
        disconnect(job, nullptr, this, nullptr);
        if (m_isTold.remove(job)) tell();
    }

    void tell()
    {
        int sum = 0, shown = 0;
        for (auto it = m_isTold.cbegin(); it != m_isTold.cend(); ++it)
            if (it.value()) {
                sum += int(it.key()->percent());
                ++shown;
            }
        const int running = m_isTold.size();
        const int percent = shown ? qBound(0, sum / shown, 99) : m_failedUnseen ? m_told : -1;
        if (percent == m_told && m_failedUnseen == m_toldFailed && running == m_toldRunning && m_unfinished == m_toldUnfinished) return;
        m_told = percent;
        m_toldFailed = m_failedUnseen;
        m_toldRunning = running;
        m_toldUnfinished = m_unfinished;
        say();
    }

    void say()
    {
        QDBusMessage update = QDBusMessage::createSignal(QStringLiteral("/org/muda/files"), QStringLiteral("com.canonical.Unity.LauncherEntry"), QStringLiteral("Update"));
        update.setArguments({QStringLiteral("application://%1.desktop").arg(QGuiApplication::desktopFileName()),
                             QVariantMap{{QStringLiteral("progress"), qMax(0, m_told) / 100.0}, {QStringLiteral("progress-visible"), m_told >= 0}, {QStringLiteral("urgent"), m_toldFailed},
                                         {QStringLiteral("muda-running"), m_toldRunning}, {QStringLiteral("muda-unfinished"), m_toldUnfinished}}});
        QDBusConnection::sessionBus().send(update);
    }

    QPointer<KJobTrackerInterface> m_theirs;
    KInhibitionJobTracker *m_awake = nullptr;
    QHash<KJob *, bool> m_isTold;
    bool m_failedUnseen = false, m_toldFailed = false;
    int m_told = -1, m_toldRunning = 0, m_unfinished = 0, m_toldUnfinished = 0;
};

} // namespace muda
