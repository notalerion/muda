#pragma once

#include <qhash.h>
#include <qjsengine.h>
#include <qqmlengine.h>
#include <qqmlintegration.h>
#include <qvariant.h>

#include <caelestia/media/analysis.hpp>
#include <caelestia/utils/filewatcher.hpp>

#include "models/filesystemmodel.hpp"

namespace caelestia::shell::scheme {

class Wallpapers : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    /// Wallpapers follow the same commit model as Colours.
    Q_PROPERTY(bool committed READ committed NOTIFY committedChanged)

    Q_PROPERTY(QString current READ current NOTIFY currentChanged)
    Q_PROPERTY(QString currentCommitted READ currentCommitted NOTIFY currentCommittedChanged)

    Q_PROPERTY(QString activeProfile READ activeProfile WRITE setActiveProfile NOTIFY activeProfileChanged)
    Q_PROPERTY(QVariantMap screenWallpapers READ screenWallpapers NOTIFY screenWallpapersChanged)

    Q_PROPERTY(bool newcomer READ newcomer CONSTANT)

    Q_PROPERTY(QList<QColor> colours READ colours NOTIFY coloursChanged)

    Q_PROPERTY(caelestia::shell::models::FileSystemModel* model READ model CONSTANT)

public:
    static Wallpapers* instance();
    static Wallpapers* create(QQmlEngine* engine, QJSEngine* jsEngine);

    [[nodiscard]] bool committed() const;

    [[nodiscard]] QString current() const;

    [[nodiscard]] QString currentCommitted() const;

    [[nodiscard]] QString activeProfile() const;
    void setActiveProfile(const QString& profile);

    [[nodiscard]] QVariantMap screenWallpapers() const;

    [[nodiscard]] bool newcomer() const;

    [[nodiscard]] QList<QColor> colours() const;
    [[nodiscard]] const media::Analysis& analysis() const;

    [[nodiscard]] models::FileSystemModel* model() const;

    /// Pictures a style brings along: DIR/STYLE-MODE-landscape.webp and -portrait.webp.
    /// Shown while the user has not picked one for that style.
    Q_INVOKABLE void setStyleDefaults(const QString& dir, const QString& mode);

    Q_INVOKABLE void commit();
    Q_INVOKABLE void reset();

    Q_INVOKABLE void setRandom(bool commit = true);
    Q_INVOKABLE void setWallpaper(const QString& path, bool commit = true);

    Q_INVOKABLE [[nodiscard]] QString wallpaperForScreen(const QString& screenName) const;
    Q_INVOKABLE [[nodiscard]] bool hasScreenWallpaper(const QString& screenName) const;
    Q_INVOKABLE void setWallpaperForScreen(const QString& screenName, const QString& path, bool commit = true);
    Q_INVOKABLE void clearScreenWallpaper(const QString& screenName, bool commit = true);
    Q_INVOKABLE void setRandomForScreen(
        const QString& screenName, bool preferPortrait = false, bool commit = true);
    Q_INVOKABLE [[nodiscard]] QString mediaOrientation(const QString& path) const;

    Q_INVOKABLE static QString defaultWallpaper();
    /// The picture Muda ships for the active style.
    Q_INVOKABLE [[nodiscard]] QString stylePicture() const;
    Q_INVOKABLE static QString categoryFor(const caelestia::shell::models::FileSystemEntry* entry);

signals:
    void committedChanged();
    void currentChanged();
    void currentCommittedChanged();
    void activeProfileChanged();
    void screenWallpapersChanged();
    void coloursChanged();

    void analysisDone(bool committed);

private:
    struct ProfileWallpaperState {
        QString global;
        QHash<QString, QString> screens;
    };

    explicit Wallpapers(QObject* parent = nullptr);

    bool m_committed = true;
    bool m_storing = false;
    bool m_newcomer = false;
    QString m_current;
    QString m_currentCommitted;

    QString m_activeProfile;
    QString m_styleDir;
    QString m_styleMode;
    QHash<QString, QString> m_screenWallpapers;
    QHash<QString, QString> m_screenWallpapersCommitted;
    QHash<QString, ProfileWallpaperState> m_profilesState;
    mutable QHash<QString, QString> m_orientationCache;

    media::Analysis m_analysis;
    utils::FileWatcher m_watcher;
    models::FileSystemModel* const m_model;

    [[nodiscard]] static QString profileKey(const QString& profile);
    [[nodiscard]] static QString mudaWallpapersStatePath();
    [[nodiscard]] static bool nothingYet();

    [[nodiscard]] QString styleDefault(const QString& key) const;
    [[nodiscard]] QString ownPicture(const QString& key) const;
    [[nodiscard]] bool isStyleDefault(const QString& path) const;
    [[nodiscard]] bool isShippedPicture(const QString& path) const;
    void showCommitted(const QString& path);
    void storeInOrder();

    void loadMudaState();
    void saveMudaState() const;
    void recordCurrentProfileCommitted();
    void syncCommittedFlag();

    void loadState();
    void applyState(const QString& path, bool committed);
};

} // namespace caelestia::shell::scheme
