#include "wallpapers.hpp"

#include <qdir.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qguiapplication.h>
#include <qimagereader.h>
#include <qjsondocument.h>
#include <qjsonobject.h>
#include <qrandom.h>
#include <qsavefile.h>
#include <qscreen.h>
#include <qstandardpaths.h>

#include <algorithm>

#include <caelestia/config/config.hpp>
#include <caelestia/wallpaper/wallpaper.hpp>

#include "config/libconfig.hpp"

namespace caelestia::shell::scheme {

using Qt::StringLiterals::operator""_s;

namespace {

QString wallpaperDir() {
    return config::LibConfig::instance()->wallpapersDir();
}

QHash<QString, QString> filterExistingPaths(const QHash<QString, QString>& raw) {
    QHash<QString, QString> clean;
    for (auto it = raw.cbegin(); it != raw.cend(); ++it) {
        if (!it.key().isEmpty() && !it.value().isEmpty() && QFileInfo::exists(it.value()))
            clean.insert(it.key(), it.value());
    }
    return clean;
}

// wallpaper::set answers a picture it finds no colours in (one half downloaded, say) by saving the fixed default
// scheme, and no later wallpaper changes the colours again
QFuture<void> persist(const QString& path) {
    return media::analyseForPath(path)
        .then([path](const media::Analysis& analysis) {
            if (analysis.colours.isEmpty())
                return QtFuture::makeReadyVoidFuture();
            return wallpaper::set(path, ::caelestia::config::Config::instance().scheme().smart());
        })
        .unwrap();
}

} // namespace

Wallpapers::Wallpapers(QObject* parent)
    : QObject(parent)
    , m_watcher(wallpaper::statePath())
    , m_model(new models::FileSystemModel(this)) {
    m_model->setRecursive(true);
    m_model->setFilter(models::FileSystemModel::Filter::Images | models::FileSystemModel::Filter::Videos);
    m_model->setPath(wallpaperDir());
    connect(config::LibConfig::instance(), &config::LibConfig::wallpapersDirChanged, this, [this] {
        m_model->setPath(wallpaperDir());
    });

    connect(&m_watcher, &utils::FileWatcher::changed, this, &Wallpapers::loadState);

    m_newcomer = nothingYet();
    if (m_newcomer)
        saveMudaState();
    else
        loadMudaState();
    loadState();

    const auto key = profileKey(m_activeProfile);
    if (const auto it = m_profilesState.constFind(key); it != m_profilesState.cend()) {
        m_screenWallpapersCommitted = filterExistingPaths(it->screens);
        m_screenWallpapers = m_screenWallpapersCommitted;
    }
}

Wallpapers* Wallpapers::instance() {
    static Wallpapers s_instance;
    return &s_instance;
}

Wallpapers* Wallpapers::create(QQmlEngine* engine, QJSEngine* jsEngine) {
    Q_UNUSED(engine);
    Q_UNUSED(jsEngine);

    QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
    return instance();
}

QString Wallpapers::profileKey(const QString& profile) {
    const auto trimmed = profile.trimmed();
    if (trimmed.isEmpty() || trimmed == u"none"_s)
        return u"default"_s;
    return trimmed;
}

QString Wallpapers::mudaWallpapersStatePath() {
    auto stateBase = qEnvironmentVariable("XDG_STATE_HOME").trimmed();
    if (stateBase.isEmpty())
        stateBase = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation);
    if (stateBase.isEmpty())
        stateBase = QDir::homePath() + u"/.local/state"_s;
    return stateBase + u"/muda/wallpapers.json"_s;
}

bool Wallpapers::nothingYet() {
    auto user = qEnvironmentVariable("MUDA_USER_DIR").trimmed();
    if (user.isEmpty())
        user = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/muda"_s;
    const auto state = QFileInfo(mudaWallpapersStatePath()).absolutePath();
    const QStringList kept{ mudaWallpapersStatePath(), wallpaper::statePath(), state + u"/widgets.json"_s,
        user + u"/setups.json"_s };
    return std::ranges::none_of(kept, [](const QString& path) {
        return QFileInfo::exists(path);
    });
}

void Wallpapers::loadMudaState() {
    QFile file(mudaWallpapersStatePath());
    if (!file.exists() || !file.open(QIODevice::ReadOnly))
        return;

    QJsonParseError parseError{};
    const auto doc = QJsonDocument::fromJson(file.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject())
        return;

    const auto rootObj = doc.object();
    m_newcomer = rootObj.value(u"newcomer"_s).toBool();
    const auto profilesObj = rootObj.value(u"profiles"_s).toObject();
    m_profilesState.clear();

    for (auto it = profilesObj.begin(); it != profilesObj.end(); ++it) {
        if (!it.value().isObject())
            continue;
        const auto entryObj = it.value().toObject();
        ProfileWallpaperState state;
        state.global = entryObj.value(u"global"_s).toString().trimmed();
        const auto screensObj = entryObj.value(u"screens"_s).toObject();
        for (auto sit = screensObj.begin(); sit != screensObj.end(); ++sit) {
            const auto spath = sit.value().toString().trimmed();
            if (!sit.key().trimmed().isEmpty() && !spath.isEmpty())
                state.screens.insert(sit.key().trimmed(), spath);
        }
        m_profilesState.insert(profileKey(it.key()), std::move(state));
    }

    // Version 1 stored the picture of the style before as a choice for the next one: a picture
    // that a style shares with another is no choice. The old file stays as wallpapers.json.v1.
    if (rootObj.value(u"version"_s).toInt() < 2) {
        QFile::copy(file.fileName(), file.fileName() + u".v1"_s);
        const auto old = m_profilesState;
        for (auto it = m_profilesState.begin(); it != m_profilesState.end(); ++it) {
            if (it.key() == u"default"_s)
                continue;
            for (auto other = old.cbegin(); other != old.cend(); ++other) {
                if (other.key() != it.key() && other->global == it->global) {
                    it->global.clear();
                    break;
                }
            }
        }
    }
}

void Wallpapers::saveMudaState() const {
    const auto path = mudaWallpapersStatePath();
    const QFileInfo info(path);
    if (!QDir().mkpath(info.absolutePath()))
        return;

    QJsonObject profilesObj;
    for (auto it = m_profilesState.cbegin(); it != m_profilesState.cend(); ++it) {
        QJsonObject screensObj;
        for (auto sit = it->screens.cbegin(); sit != it->screens.cend(); ++sit) {
            if (!sit.key().isEmpty() && !sit.value().isEmpty())
                screensObj.insert(sit.key(), sit.value());
        }
        QJsonObject entryObj;
        if (!it->global.isEmpty())
            entryObj.insert(u"global"_s, it->global);
        entryObj.insert(u"screens"_s, screensObj);
        profilesObj.insert(it.key(), entryObj);
    }

    QJsonObject rootObj;
    rootObj.insert(u"version"_s, 2);
    if (m_newcomer)
        rootObj.insert(u"newcomer"_s, true);
    rootObj.insert(u"profiles"_s, profilesObj);

    QSaveFile saveFile(path);
    if (!saveFile.open(QIODevice::WriteOnly))
        return;
    saveFile.write(QJsonDocument(rootObj).toJson(QJsonDocument::Indented));
    saveFile.commit();
}

void Wallpapers::recordCurrentProfileCommitted() {
    const auto key = profileKey(m_activeProfile);
    auto& slot = m_profilesState[key];
    const bool cameAlong = isShippedPicture(m_currentCommitted) && m_currentCommitted != ownPicture(key);
    if (!m_currentCommitted.isEmpty() && !cameAlong)
        slot.global = m_currentCommitted;
    slot.screens = m_screenWallpapersCommitted;
}

QString Wallpapers::styleDefault(const QString& key) const {
    if (m_styleDir.isEmpty())
        return {};
    const QString path = m_styleDir + u'/' + key + u'-' + m_styleMode + u"-landscape.webp"_s;
    return QFileInfo::exists(path) ? path : QString();
}

QString Wallpapers::ownPicture(const QString& key) const {
    const auto styled = styleDefault(key);
    if (!styled.isEmpty())
        return styled;
    const QString landscape = m_styleDir + u"/field-landscape.webp"_s;
    return m_newcomer && !m_styleDir.isEmpty() && QFileInfo::exists(landscape) ? landscape
                                                                               : wallpaper::defaultWallpaper();
}

QString Wallpapers::stylePicture() const {
    return ownPicture(profileKey(m_activeProfile));
}

bool Wallpapers::isStyleDefault(const QString& path) const {
    return path.section(u'/', -3, -2) == u"assets/wallpapers"_s;
}

bool Wallpapers::isShippedPicture(const QString& path) const {
    return isStyleDefault(path) || path == wallpaper::defaultWallpaper();
}

void Wallpapers::setStyleDefaults(const QString& dir, const QString& mode) {
    const auto cleanMode = mode == u"light"_s ? u"light"_s : u"dark"_s;
    if (m_styleDir == dir && m_styleMode == cleanMode)
        return;
    m_styleDir = dir;
    m_styleMode = cleanMode;

    // The picture of a style follows light and dark, one the user picked does not
    const auto next = stylePicture();
    const auto chosen = m_profilesState.value(profileKey(m_activeProfile)).global;
    const bool picked = !chosen.isEmpty() && !isShippedPicture(chosen) && QFileInfo::exists(chosen);
    if (!picked && isShippedPicture(m_currentCommitted) && next != m_currentCommitted)
        showCommitted(next);
}

void Wallpapers::showCommitted(const QString& path) {
    const bool changed = path != m_currentCommitted;
    applyState(path, true);

    // Record what the profile shows and persist it to Caelestia state.
    recordCurrentProfileCommitted();
    saveMudaState();

    if (changed)
        storeInOrder();
}

void Wallpapers::storeInOrder() {
    const auto path = m_currentCommitted;
    if (m_storing || path.isEmpty())
        return;
    m_storing = true;
    persist(path).onCanceled([] {}).onFailed([] {}).then(this, [this, path] {
        m_storing = false;
        if (m_currentCommitted != path)
            storeInOrder();
        else if (m_current == path)
            applyState(path, true);
    });
}

void Wallpapers::syncCommittedFlag() {
    const bool nowCommitted =
        (m_current == m_currentCommitted) && (m_screenWallpapers == m_screenWallpapersCommitted);
    if (nowCommitted != m_committed) {
        m_committed = nowCommitted;
        emit committedChanged();
    }
}

bool Wallpapers::committed() const {
    return m_committed;
}

QString Wallpapers::current() const {
    return m_current;
}

QString Wallpapers::currentCommitted() const {
    return m_currentCommitted;
}

QString Wallpapers::activeProfile() const {
    return m_activeProfile;
}

void Wallpapers::setActiveProfile(const QString& profile) {
    const auto oldKey = profileKey(m_activeProfile);
    const auto newKey = profileKey(profile);

    // Discard any uncommitted preview from the outgoing profile and save its committed map,
    // while m_activeProfile still names it.
    if (oldKey != newKey) {
        m_screenWallpapers = m_screenWallpapersCommitted;
        if (m_profilesState.isEmpty()) {
            recordCurrentProfileCommitted();
            saveMudaState();
        }
    }

    if (m_activeProfile != profile) {
        m_activeProfile = profile;
        emit activeProfileChanged();
    }

    if (oldKey == newKey)
        return;

    const auto own = ownPicture(newKey);
    QString nextGlobal = own;
    QHash<QString, QString> nextScreens;

    const auto it = m_profilesState.constFind(newKey);
    const auto chosen = it == m_profilesState.cend() ? QString() : it->global;
    if (!chosen.isEmpty()) {
        if (!isShippedPicture(chosen) && QFileInfo::exists(chosen))
            nextGlobal = chosen;
    } else if (styleDefault(newKey).isEmpty() && !isShippedPicture(m_currentCommitted)
        && QFileInfo::exists(m_currentCommitted)) {
        nextGlobal = m_currentCommitted;
    }
    if (it != m_profilesState.cend())
        nextScreens = filterExistingPaths(it->screens);

    const bool screensDiffer = (m_screenWallpapers != nextScreens);
    m_screenWallpapersCommitted = nextScreens;
    m_screenWallpapers = nextScreens;
    if (screensDiffer)
        emit screenWallpapersChanged();

    showCommitted(nextGlobal);
}

QVariantMap Wallpapers::screenWallpapers() const {
    QVariantMap out;
    for (auto it = m_screenWallpapers.cbegin(); it != m_screenWallpapers.cend(); ++it)
        out.insert(it.key(), it.value());
    return out;
}

bool Wallpapers::newcomer() const {
    return m_newcomer;
}

QList<QColor> Wallpapers::colours() const {
    return m_analysis.colours;
}

const media::Analysis& Wallpapers::analysis() const {
    return m_analysis;
}

models::FileSystemModel* Wallpapers::model() const {
    return m_model;
}

void Wallpapers::commit() {
    if (m_committed)
        return;

    m_screenWallpapersCommitted = m_screenWallpapers;
    const bool globalChanged = (m_current != m_currentCommitted);

    if (!globalChanged) {
        recordCurrentProfileCommitted();
        saveMudaState();
        syncCommittedFlag();
        return;
    }

    m_currentCommitted = m_current;
    emit currentCommittedChanged();
    recordCurrentProfileCommitted();
    saveMudaState();
    syncCommittedFlag();

    storeInOrder();
}

void Wallpapers::reset() {
    if (m_committed)
        return;

    if (m_screenWallpapers != m_screenWallpapersCommitted) {
        m_screenWallpapers = m_screenWallpapersCommitted;
        emit screenWallpapersChanged();
    }

    if (!m_currentCommitted.isEmpty())
        applyState(m_currentCommitted, true);
    else
        loadState();
}

void Wallpapers::setRandom(bool commit) {
    if (m_model->rowCount() == 0)
        return;

    const auto index = m_model->index(QRandomGenerator::global()->bounded(m_model->rowCount()), 0);
    applyState(m_model->data(index, Qt::UserRole).value<models::FileSystemEntry*>()->path(), false);

    if (commit)
        this->commit();
}

void Wallpapers::setWallpaper(const QString& path, bool commit) {
    applyState(path, false);

    if (commit)
        this->commit();
}

QString Wallpapers::wallpaperForScreen(const QString& screenName) const {
    const auto key = screenName.trimmed();
    if (!key.isEmpty()) {
        if (const auto it = m_screenWallpapers.constFind(key); it != m_screenWallpapers.cend()) {
            if (!it.value().isEmpty() && QFileInfo::exists(it.value()))
                return it.value();
        }
    }
    if (isStyleDefault(m_current)) {
        const auto screens = QGuiApplication::screens();
        for (const auto* screen : screens) {
            if (screen->name() != key || screen->size().height() <= screen->size().width())
                continue;
            auto portrait = m_current;
            portrait.replace(u"-landscape."_s, u"-portrait."_s);
            if (QFileInfo::exists(portrait))
                return portrait;
        }
    }
    if (!m_current.isEmpty())
        return m_current;
    return wallpaper::defaultWallpaper();
}

bool Wallpapers::hasScreenWallpaper(const QString& screenName) const {
    const auto key = screenName.trimmed();
    if (key.isEmpty())
        return false;
    const auto it = m_screenWallpapers.constFind(key);
    return it != m_screenWallpapers.cend() && !it.value().isEmpty() && QFileInfo::exists(it.value());
}

void Wallpapers::setWallpaperForScreen(const QString& screenName, const QString& path, bool commit) {
    const auto key = screenName.trimmed();
    const auto cleanPath = path.trimmed();
    if (key.isEmpty()) {
        setWallpaper(cleanPath, commit);
        return;
    }
    if (cleanPath.isEmpty()) {
        clearScreenWallpaper(key, commit);
        return;
    }

    const auto prev = m_screenWallpapers.value(key);
    if (prev != cleanPath) {
        m_screenWallpapers.insert(key, cleanPath);
        emit screenWallpapersChanged();
    }
    syncCommittedFlag();

    if (commit)
        this->commit();
}

void Wallpapers::clearScreenWallpaper(const QString& screenName, bool commit) {
    const auto key = screenName.trimmed();
    if (key.isEmpty())
        return;

    if (m_screenWallpapers.remove(key) > 0)
        emit screenWallpapersChanged();
    syncCommittedFlag();

    if (commit)
        this->commit();
}

void Wallpapers::setRandomForScreen(const QString& screenName, bool preferPortrait, bool commit) {
    const int total = m_model->rowCount();
    if (total == 0)
        return;

    QStringList matching;
    QStringList all;
    all.reserve(total);

    for (int i = 0; i < total; ++i) {
        const auto idx = m_model->index(i, 0);
        const auto* entry = m_model->data(idx, Qt::UserRole).value<models::FileSystemEntry*>();
        if (!entry || entry->path().isEmpty())
            continue;
        all.append(entry->path());
        if (preferPortrait && mediaOrientation(entry->path()) == u"portrait"_s)
            matching.append(entry->path());
    }

    const auto& pool = !matching.isEmpty() ? matching : all;
    if (pool.isEmpty())
        return;

    const auto chosen = pool.at(QRandomGenerator::global()->bounded(pool.size()));
    if (screenName.trimmed().isEmpty())
        setWallpaper(chosen, commit);
    else
        setWallpaperForScreen(screenName, chosen, commit);
}

QString Wallpapers::mediaOrientation(const QString& path) const {
    const auto cleanPath = path.trimmed();
    if (cleanPath.isEmpty())
        return u"landscape"_s;

    if (const auto it = m_orientationCache.constFind(cleanPath); it != m_orientationCache.cend())
        return it.value();

    QImageReader reader(cleanPath);
    reader.setAutoTransform(true);
    const QSize sz = reader.size();
    if (!sz.isValid() || sz.width() <= 0 || sz.height() <= 0)
        return u"landscape"_s;

    QString orient = u"square"_s;
    if (sz.height() > sz.width())
        orient = u"portrait"_s;
    else if (sz.width() > sz.height())
        orient = u"landscape"_s;

    if (m_orientationCache.size() >= 1024)
        m_orientationCache.clear();
    m_orientationCache.insert(cleanPath, orient);
    return orient;
}

QString Wallpapers::defaultWallpaper() {
    return wallpaper::defaultWallpaper();
}

QString Wallpapers::categoryFor(const models::FileSystemEntry* entry) {
    if (!entry)
        return {};
    auto category = entry->parentDir().mid(wallpaperDir().size() + 1);
    if (const auto idx = category.indexOf(u'/'); idx != -1)
        return category.mid(0, idx);
    return category;
}

void Wallpapers::loadState() {
    if (m_storing)
        return;
    bool ok = false;
    const auto path = wallpaper::currentWallpaper(&ok);
    const auto stored = ok ? path : wallpaper::defaultWallpaper();
    const auto resolved = isShippedPicture(stored) ? stylePicture() : stored;
    const bool changedMeanwhile = !m_currentCommitted.isEmpty() && resolved != m_currentCommitted;
    applyState(resolved, true);
    if (changedMeanwhile) {
        recordCurrentProfileCommitted();
        saveMudaState();
    }
}

void Wallpapers::applyState(const QString& path, bool committed) {
    if (m_current != path) {
        m_current = path;
        emit currentChanged();

        media::analyseForPath(path).then(this, [this, path, committed](const media::Analysis& analysis) {
            if (path != m_current)
                return;

            const auto oldColours = m_analysis.colours;
            m_analysis = analysis;

            if (oldColours != m_analysis.colours)
                emit coloursChanged();
            emit analysisDone(committed);
        });
    }

    if (committed && m_currentCommitted != path) {
        m_currentCommitted = path;
        emit currentCommittedChanged();
    }

    syncCommittedFlag();
}

} // namespace caelestia::shell::scheme
