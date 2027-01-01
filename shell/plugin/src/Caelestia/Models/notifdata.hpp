#pragma once

#include <qfuture.h>
#include <qimage.h>
#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>

#include <caelestia/utils/cache.hpp>

#include "util/refgated.hpp"

namespace caelestia::shell::models {

class NotifData;
class NotifGroup;

struct NotifAction {
    Q_GADGET
    QML_VALUE_TYPE(notifAction)

    Q_PROPERTY(QString identifier READ identifier CONSTANT)
    Q_PROPERTY(QString text READ text CONSTANT)

public:
    NotifAction() = default;
    NotifAction(NotifData* parent, QString identifier, QString text, QObject* backer = nullptr);

    [[nodiscard]] QString identifier() const;
    [[nodiscard]] QString text() const;

    Q_INVOKABLE void invoke();

    bool operator==(const NotifAction& other) const = default;

private:
    QPointer<QObject> m_parent;
    QPointer<QObject> m_backer; // A NotificationAction from Quickshell
    QString m_identifier;
    QString m_text;
};

class NotifData : public util::RefGated {
    Q_OBJECT
    QML_NAMED_ELEMENT(NotifData)
    QML_UNCREATABLE("NotifData instances can only be retrieved from a NotifStore")

    Q_PROPERTY(QString id READ id NOTIFY idChanged)
    Q_PROPERTY(QString summary READ summary NOTIFY summaryChanged)
    Q_PROPERTY(QString body READ body NOTIFY bodyChanged)
    Q_PROPERTY(QString appIcon READ appIcon NOTIFY appIconChanged)
    Q_PROPERTY(QString appName READ appName NOTIFY appNameChanged)
    Q_PROPERTY(QString image READ image NOTIFY imageChanged)
    Q_PROPERTY(QVariantMap hints READ hints NOTIFY hintsChanged)
    Q_PROPERTY(int progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(int expireTimeout READ expireTimeout NOTIFY expireTimeoutChanged)
    Q_PROPERTY(bool stands READ stands NOTIFY changed)
    Q_PROPERTY(caelestia::shell::models::NotifData::Urgency urgency READ urgency NOTIFY urgencyChanged)
    Q_PROPERTY(bool resident READ resident NOTIFY residentChanged)
    Q_PROPERTY(bool hasActionIcons READ hasActionIcons NOTIFY hasActionIconsChanged)
    Q_PROPERTY(QList<caelestia::shell::models::NotifAction> actions READ actions NOTIFY actionsChanged)
    Q_PROPERTY(QString timeStr READ timeStr NOTIFY timeStrChanged)

public:
    enum class Urgency : quint8 {
        Low = 0,
        Normal = 1,
        Critical = 2,
    };
    Q_ENUM(Urgency)

    explicit NotifData(QObject* parent = nullptr);
    NotifData(QObject* backer, QObject* parent);

    [[nodiscard]] QString id() const { return m_id; }
    [[nodiscard]] QString summary() const { return m_summary; }
    [[nodiscard]] QString body() const { return m_body; }
    [[nodiscard]] QString appIcon() const { return m_appIcon; }
    [[nodiscard]] QString appName() const { return m_appName; }
    [[nodiscard]] QString image() const { return m_image; }
    [[nodiscard]] QVariantMap hints() const { return m_hints; }
    [[nodiscard]] int progress() const { return m_progress; }
    [[nodiscard]] int expireTimeout() const { return m_expireTimeout; }
    [[nodiscard]] bool hasCustomTimeout() const { return m_hasCustomTimeout; }
    [[nodiscard]] bool stands() const;
    [[nodiscard]] Urgency urgency() const { return m_urgency; }
    [[nodiscard]] bool resident() const { return m_resident; }
    [[nodiscard]] bool hasActionIcons() const { return m_hasActionIcons; }
    [[nodiscard]] QList<NotifAction> actions() const { return m_actions; }
    [[nodiscard]] QString timeStr() const { return m_timeStr; }
    [[nodiscard]] qint64 createdAt() const { return m_createdAt; }

    [[nodiscard]] Q_INVOKABLE bool isSameImage(const QString& path) const;
    [[nodiscard]] Q_INVOKABLE bool isSameAppIcon(const QString& path) const;

    Q_INVOKABLE void dismiss();
    Q_INVOKABLE bool invokeDefaultAction();

signals:
    void idChanged();
    void summaryChanged();
    void bodyChanged();
    void appIconChanged();
    void appNameChanged();
    void imageChanged();
    void hintsChanged();
    void progressChanged();
    void expireTimeoutChanged();
    void urgencyChanged();
    void residentChanged();
    void hasActionIconsChanged();
    void actionsChanged();
    void timeStrChanged();

    void changed();
    void closed();

private slots:
    void syncFromBacker();
    void onBackerClosed();

private:
    qint64 m_createdAt;
    QObject* m_backer = nullptr; // A Notification from Quickshell

    QString m_id;
    QString m_summary;
    QString m_body;
    QString m_appIcon;
    QString m_originalAppIcon;
    QString m_appName;
    QString m_image;
    QString m_originalImage;
    QVariantMap m_hints;
    int m_progress = -1;
    int m_expireTimeout;
    bool m_hasCustomTimeout = false;
    Urgency m_urgency = Urgency::Normal;
    bool m_resident = false;
    bool m_hasActionIcons = false;
    QList<NotifAction> m_actions;
    QString m_timeStr;

    void refreshTimeStr();
    [[nodiscard]] int timeStrInterval() const;

    void connectBacker();
    [[nodiscard]] QList<NotifAction> readBackerActions();

    void cacheIcon();
    void cacheImage();
    void storeSmall(QFuture<QImage> image);
    void storeImage(QString& target, const QString& key, utils::Cache::Producer producer);

    friend class NotifStore;
};

} // namespace caelestia::shell::models
