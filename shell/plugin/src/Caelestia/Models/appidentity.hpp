#pragma once

#include <qhash.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qset.h>
#include <qstring.h>
#include <qstringlist.h>
#include <qvariant.h>

namespace caelestia::shell::models {

class AppIdentity : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QObjectList desktopEntries READ desktopEntries WRITE setDesktopEntries NOTIFY desktopEntriesChanged)
    Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)

public:
    explicit AppIdentity(QObject* parent = nullptr);

    [[nodiscard]] QObjectList desktopEntries() const;
    void setDesktopEntries(const QObjectList& entries);

    [[nodiscard]] int revision() const;

    Q_INVOKABLE void setRoles(const QVariantMap& roles);
    Q_INVOKABLE void setIconIndex(const QString& style, const QVariantMap& index, bool ready);
    Q_INVOKABLE void setOwnSettings(const QVariantMap& ownSettings);

    Q_INVOKABLE [[nodiscard]] QVariantMap identity(const QString& appId) const;
    Q_INVOKABLE [[nodiscard]] QString formatTitle(const QString& appId, const QString& rawTitle) const;
    Q_INVOKABLE [[nodiscard]] QVariantMap formatEntry(QObject* entry) const;
    Q_INVOKABLE [[nodiscard]] QVariantList formatEntries(const QObjectList& appEntries) const;
    Q_INVOKABLE [[nodiscard]] QStringList searchIds(
        const QString& query, const QObjectList& appEntries, const QString& specialPrefix = QString()) const;
    Q_INVOKABLE [[nodiscard]] QVariantList search(
        const QString& query, const QObjectList& appEntries, const QString& specialPrefix = QString()) const;
    Q_INVOKABLE [[nodiscard]] QString desktopId(const QString& windowClass) const;
    Q_INVOKABLE [[nodiscard]] QString iconFor(const QString& appId) const;

signals:
    void desktopEntriesChanged();
    void revisionChanged();

private:
    struct RoleSpec {
        QString name;
        QString icon;
        QStringList desktopIds;
        QStringList wmClasses;
        bool preserveOriginal = false;
    };

    struct DesktopMeta {
        QObject* object = nullptr;
        QString id;
        QString normId;
        QString stem;
        QString name;
        QString icon;
        QString comment;
        QString genericName;
        QString execString;
        QString startupClass;
        QString keywords;
        QStringList categories;
        bool runInTerminal = false;
    };

    static QString normalizeKey(const QString& id);
    static QString shortStem(const QString& id);
    static QStringList spellings(const QString& name);

    QString encodeFileUrl(const QString& path) const;
    const DesktopMeta* lookupDesktopEntry(const QString& raw) const;
    QString idOf(const QString& windowClass) const;
    QString classIcon(const QString& name) const;
    QString resolveIcon(const QString& name) const;
    QString resolveAppIcon(const QString& name) const;
    QString primaryDesktopId(const QString& roleKey, const RoleSpec& spec) const;
    bool isPrimaryMatch(
        const QString& roleKey, const RoleSpec& spec, const QString& norm, const QString& entryNorm) const;
    QVariantMap formatOwnSettings() const;
    void bumpRevision();

    QObjectList m_desktopEntries;
    QList<DesktopMeta> m_desktopMetas;
    QHash<QString, qsizetype> m_metaByExactId;
    QHash<QString, qsizetype> m_metaByNormId;
    QHash<QString, qsizetype> m_metaByStem;
    QHash<QString, qsizetype> m_metaByWmClass;

    QHash<QString, RoleSpec> m_roles;
    QHash<QString, QString> m_byDesktopId;
    QHash<QString, QString> m_byWmClass;
    QHash<QString, QString> m_byRole;

    QString m_style;
    QString m_indexStyle;
    bool m_iconReady = false;
    QHash<QString, QString> m_iconClasses;
    QHash<QString, QString> m_icons;
    QHash<QString, QString> m_iconApps;
    QHash<QString, QString> m_iconIds;
    QString m_genericIcon;

    QVariantMap m_ownSettings;
    int m_revision = 0;

    mutable QHash<QString, QString> m_encodedUrlCache;
    mutable QHash<QString, QVariantMap> m_identityCache;
    mutable QObjectList m_cachedAppList;
    mutable int m_cachedEntriesRev = -1;
    mutable QVariantList m_cachedEntries;
    mutable QHash<QString, int> m_cachedEntryIndexById;
};

} // namespace caelestia::shell::models
