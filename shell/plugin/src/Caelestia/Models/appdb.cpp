#include "appdb.hpp"

#include <qdir.h>
#include <qfileinfo.h>
#include <qloggingcategory.h>
#include <qsqldatabase.h>
#include <qsqlquery.h>
#include <quuid.h>

#include <algorithm>

namespace {

Q_LOGGING_CATEGORY(lcAppDb, "caelestia.appdb", QtInfoMsg)

} // namespace

namespace caelestia::shell::models {

using Qt::StringLiterals::operator""_s;

AppEntry::AppEntry(QObject* entry, unsigned int frequency, QObject* parent)
    : QObject(parent)
    , m_entry(entry)
    , m_frequency(frequency) {
    watch();
}

void AppEntry::watch() {
    const auto* mo = m_entry->metaObject();
    const auto* tmo = &AppEntry::staticMetaObject;

    for (const auto& prop :
        { "name", "comment", "execString", "startupClass", "genericName", "categories", "keywords" }) {
        const auto metaProp = mo->property(mo->indexOfProperty(prop));
        const auto thisMetaProp = tmo->property(tmo->indexOfProperty(prop));
        QObject::connect(m_entry, metaProp.notifySignal(), this, thisMetaProp.notifySignal());
    }

    QObject::connect(m_entry, &QObject::destroyed, this, [this] {
        m_entry = nullptr;
        deleteLater();
    });
}

QObject* AppEntry::entry() const {
    return m_entry;
}

void AppEntry::setEntry(QObject* entry) {
    if (m_entry == entry)
        return;

    const auto* mo = &AppEntry::staticMetaObject;
    const auto read = [this, mo] {
        QVariantList out;
        for (int i = mo->propertyOffset(); i < mo->propertyCount(); ++i)
            out << (qstrcmp(mo->property(i).name(), "entry") == 0 ? QVariant() : mo->property(i).read(this));
        return out;
    };

    const auto before = read();
    if (m_entry)
        QObject::disconnect(m_entry, nullptr, this, nullptr);
    m_entry = entry;
    watch();
    const auto after = read();

    emit entryChanged();
    for (qsizetype i = 0; i < before.size(); ++i) {
        const auto prop = mo->property(mo->propertyOffset() + static_cast<int>(i));
        if (before[i] != after[i] && prop.hasNotifySignal())
            prop.notifySignal().invoke(this);
    }
}

quint32 AppEntry::frequency() const {
    return m_frequency;
}

void AppEntry::setFrequency(unsigned int frequency) {
    if (m_frequency != frequency) {
        m_frequency = frequency;
        emit frequencyChanged();
    }
}

void AppEntry::incrementFrequency() {
    m_frequency++;
    emit frequencyChanged();
}

QString AppEntry::id() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("id").toString();
}

QString AppEntry::name() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("name").toString();
}

QString AppEntry::comment() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("comment").toString();
}

QString AppEntry::execString() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("execString").toString();
}

QString AppEntry::startupClass() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("startupClass").toString();
}

QString AppEntry::genericName() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("genericName").toString();
}

QString AppEntry::categories() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("categories").toStringList().join(u" "_s);
}

QString AppEntry::keywords() const {
    if (!m_entry) {
        return {};
    }
    return m_entry->property("keywords").toStringList().join(u" "_s);
}

AppDb::AppDb(QObject* parent)
    : QObject(parent)
    , m_timer(new QTimer(this))
    , m_uuid(QUuid::createUuid().toString()) {
    m_timer->setSingleShot(true);
    m_timer->setInterval(300);
    QObject::connect(m_timer, &QTimer::timeout, this, &AppDb::updateApps);

    auto db = QSqlDatabase::addDatabase(u"QSQLITE"_s, m_uuid);
    db.setDatabaseName(u":memory:"_s);
    db.open();

    QSqlQuery query(db);
    query.exec(u"CREATE TABLE IF NOT EXISTS frequencies (id TEXT PRIMARY KEY, frequency INTEGER)"_s);
}

QString AppDb::uuid() const {
    return m_uuid;
}

QString AppDb::path() const {
    return m_path;
}

void AppDb::setPath(const QString& path) {
    const auto newPath = path.isEmpty() ? u":memory:"_s : path;

    if (m_path == newPath) {
        return;
    }

    m_path = newPath;
    emit pathChanged();

    if (newPath != u":memory:"_s) {
        QFileInfo(newPath).dir().mkpath(u"."_s);
    }

    auto db = QSqlDatabase::database(m_uuid, false);
    db.close();
    db.setDatabaseName(newPath);
    db.open();

    QSqlQuery query(db);
    query.exec(u"CREATE TABLE IF NOT EXISTS frequencies (id TEXT PRIMARY KEY, frequency INTEGER)"_s);

    updateAppFrequencies();
}

QObjectList AppDb::entries() const {
    return m_entries;
}

void AppDb::setEntries(const QObjectList& entries) {
    if (m_entries == entries) {
        return;
    }

    m_entries = entries;
    // Quickshell makes a program anew at each look when it lies in two folders: the same one for us
    for (auto* entry : entries) {
        if (auto* app = entry ? m_apps.value(entry->property("id").toString()) : nullptr)
            app->setEntry(entry);
    }
    emit entriesChanged();

    m_timer->start();
}

QStringList AppDb::favouriteApps() const {
    return m_favouriteApps;
}

void AppDb::setFavouriteApps(const QStringList& favApps) {
    if (m_favouriteApps == favApps) {
        return;
    }

    m_favouriteApps = favApps;
    emit favouriteAppsChanged();
    m_favouriteAppsRegex.clear();
    m_favouriteAppsRegex.reserve(m_favouriteApps.size());
    for (const QString& item : std::as_const(m_favouriteApps)) {
        const QRegularExpression re(regexifyString(item));
        if (re.isValid()) {
            m_favouriteAppsRegex << re;
        } else {
            qCWarning(lcAppDb) << "setFavouriteApps: regular expression is not valid:" << re.pattern();
        }
    }

    emit appsChanged();
}

QString AppDb::regexifyString(const QString& original) {
    if (original.startsWith(u'^') && original.endsWith(u'$'))
        return original;

    const QString escaped = QRegularExpression::escape(original);
    return u"^%1$"_s.arg(escaped);
}

QQmlListProperty<AppEntry> AppDb::apps() {
    return { this, &getSortedApps() };
}

void AppDb::incrementFrequency(const QString& id) {
    const auto db = QSqlDatabase::database(m_uuid);
    QSqlQuery query(db);

    query.prepare(u"INSERT INTO frequencies (id, frequency) "
                  "VALUES (:id, 1) "
                  "ON CONFLICT (id) DO UPDATE SET frequency = frequency + 1"_s);
    query.bindValue(u":id"_s, id);
    query.exec();

    auto* app = m_apps.value(id);
    if (app) {
        const auto before = getSortedApps();
        app->incrementFrequency();
        getSortedApps();
        if (before != m_sortedApps) {
            emit appsChanged();
        }
    } else {
        qCWarning(lcAppDb) << "incrementFrequency: could not find app with id" << id;
    }
}

QList<AppEntry*>& AppDb::getSortedApps() const {
    m_sortedApps = m_apps.values();

    // Pre-compute favourite status to avoid repeated regex matching during sort
    QSet<QString> favSet;
    favSet.reserve(m_sortedApps.size());
    for (const auto* app : std::as_const(m_sortedApps)) {
        if (isFavourite(app))
            favSet.insert(app->id());
    }

    std::ranges::sort(m_sortedApps, [&favSet](AppEntry* a, AppEntry* b) {
        const bool aIsFav = favSet.contains(a->id());
        const bool bIsFav = favSet.contains(b->id());
        if (aIsFav != bIsFav)
            return aIsFav;
        if (a->frequency() != b->frequency())
            return a->frequency() > b->frequency();
        return a->name().localeAwareCompare(b->name()) < 0;
    });
    return m_sortedApps;
}

bool AppDb::isFavourite(const AppEntry* app) const {
    const QString id = app->id();
    return std::ranges::any_of(m_favouriteAppsRegex, [&id](const QRegularExpression& re) {
        return re.match(id).hasMatch();
    });
}

QHash<QString, quint32> AppDb::getAllFrequencies() const {
    QHash<QString, quint32> out;
    const auto db = QSqlDatabase::database(m_uuid, false);
    if (!db.isOpen()) {
        return out;
    }
    QSqlQuery query(db);
    if (query.exec(u"SELECT id, frequency FROM frequencies"_s)) {
        while (query.next()) {
            out.insert(query.value(0).toString(), query.value(1).toUInt());
        }
    }
    return out;
}

void AppDb::updateAppFrequencies() {
    const auto before = getSortedApps();
    const auto freqs = getAllFrequencies();

    for (auto* app : std::as_const(m_apps)) {
        app->setFrequency(freqs.value(app->id(), 0U));
    }

    getSortedApps();
    if (before != m_sortedApps) {
        emit appsChanged();
    }
}

void AppDb::updateApps() {
    bool dirty = false;
    QHash<QString, quint32> freqs;
    bool freqsLoaded = false;

    for (const auto& entry : std::as_const(m_entries)) {
        const auto id = entry->property("id").toString();
        if (!m_apps.contains(id)) {
            if (!freqsLoaded) {
                freqs = getAllFrequencies();
                freqsLoaded = true;
            }
            dirty = true;
            auto* const newEntry = new AppEntry(entry, freqs.value(id, 0U), this);
            QObject::connect(newEntry, &QObject::destroyed, this, [id, this] {
                if (m_apps.remove(id)) {
                    emit appsChanged();
                }
            });
            m_apps.insert(id, newEntry);
        }
    }

    QSet<QString> newIds;
    for (const auto& entry : std::as_const(m_entries)) {
        newIds.insert(entry->property("id").toString());
    }

    for (auto it = m_apps.begin(); it != m_apps.end();) {
        if (!newIds.contains(it.key())) {
            dirty = true;
            it.value()->deleteLater();
            it = m_apps.erase(it);
        } else {
            ++it;
        }
    }

    if (dirty) {
        emit appsChanged();
    }
}

} // namespace caelestia::shell::models
