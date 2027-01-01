#pragma once

#include <qhash.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qqmllist.h>
#include <qregularexpression.h>
#include <qtimer.h>

namespace caelestia::shell::models {

class AppEntry : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("AppEntry instances can only be retrieved from an AppDb")

    Q_PROPERTY(QObject* entry READ entry NOTIFY entryChanged)

    Q_PROPERTY(quint32 frequency READ frequency NOTIFY frequencyChanged)
    Q_PROPERTY(QString id READ id CONSTANT)
    Q_PROPERTY(QString name READ name NOTIFY nameChanged)
    Q_PROPERTY(QString comment READ comment NOTIFY commentChanged)
    Q_PROPERTY(QString execString READ execString NOTIFY execStringChanged)
    Q_PROPERTY(QString startupClass READ startupClass NOTIFY startupClassChanged)
    Q_PROPERTY(QString genericName READ genericName NOTIFY genericNameChanged)
    Q_PROPERTY(QString categories READ categories NOTIFY categoriesChanged)
    Q_PROPERTY(QString keywords READ keywords NOTIFY keywordsChanged)

public:
    explicit AppEntry(QObject* entry, quint32 frequency, QObject* parent = nullptr);

    [[nodiscard]] QObject* entry() const { return m_entry; }
    // The same program, read anew by Quickshell
    void setEntry(QObject* entry);

    [[nodiscard]] quint32 frequency() const { return m_frequency; }
    void setFrequency(quint32 frequency);
    void incrementFrequency();

    [[nodiscard]] QString id() const { return read("id").toString(); }
    [[nodiscard]] QString name() const { return read("name").toString(); }
    [[nodiscard]] QString comment() const { return read("comment").toString(); }
    [[nodiscard]] QString execString() const { return read("execString").toString(); }
    [[nodiscard]] QString startupClass() const { return read("startupClass").toString(); }
    [[nodiscard]] QString genericName() const { return read("genericName").toString(); }
    [[nodiscard]] QString categories() const { return read("categories").toStringList().join(u' '); }
    [[nodiscard]] QString keywords() const { return read("keywords").toStringList().join(u' '); }

signals:
    void entryChanged();
    void frequencyChanged();
    void nameChanged();
    void commentChanged();
    void execStringChanged();
    void startupClassChanged();
    void genericNameChanged();
    void categoriesChanged();
    void keywordsChanged();

private:
    [[nodiscard]] QVariant read(const char* name) const { return m_entry ? m_entry->property(name) : QVariant(); }
    void watch();

    QObject* m_entry;
    quint32 m_frequency;
};

class AppDb : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString uuid READ uuid CONSTANT)
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged REQUIRED)
    Q_PROPERTY(QObjectList entries READ entries WRITE setEntries NOTIFY entriesChanged REQUIRED)
    Q_PROPERTY(QStringList favouriteApps READ favouriteApps WRITE setFavouriteApps NOTIFY favouriteAppsChanged REQUIRED)
    Q_PROPERTY(QQmlListProperty<caelestia::shell::models::AppEntry> apps READ apps NOTIFY appsChanged)

public:
    explicit AppDb(QObject* parent = nullptr);

    [[nodiscard]] QString uuid() const { return m_uuid; }

    [[nodiscard]] QString path() const { return m_path; }
    void setPath(const QString& path);

    [[nodiscard]] QObjectList entries() const { return m_entries; }
    void setEntries(const QObjectList& entries);

    [[nodiscard]] QStringList favouriteApps() const { return m_favouriteApps; }
    void setFavouriteApps(const QStringList& favApps);

    [[nodiscard]] QQmlListProperty<AppEntry> apps();

    Q_INVOKABLE void incrementFrequency(const QString& id);

signals:
    void pathChanged();
    void entriesChanged();
    void favouriteAppsChanged();
    void appsChanged();

private:
    QTimer* m_timer;

    const QString m_uuid;
    QString m_path;
    QObjectList m_entries;
    QStringList m_favouriteApps;                    // unedited string list from qml
    QList<QRegularExpression> m_favouriteAppsRegex; // pre-regexified m_favouriteApps list
    QHash<QString, AppEntry*> m_apps;
    mutable QList<AppEntry*> m_sortedApps;

    static QString regexifyString(const QString& original);
    QList<AppEntry*>& getSortedApps() const;
    bool isFavourite(const AppEntry* app) const;
    QHash<QString, quint32> getAllFrequencies() const;
    void updateAppFrequencies();
    void updateApps();
};

} // namespace caelestia::shell::models
