#pragma once

#include <qabstractitemmodel.h>
#include <qdir.h>
#include <qdiriterator.h>
#include <qfilesystemwatcher.h>
#include <qfuture.h>
#include <qmimedatabase.h>
#include <qmimetype.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qqmllist.h>
#include <qtimer.h>

#include "util/refgated.hpp"

namespace caelestia::shell::models {

class FileSystemEntry : public util::RefGated {
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("FileSystemEntry instances can only be retrieved from a FileSystemModel")

    Q_PROPERTY(QString path READ path CONSTANT)
    Q_PROPERTY(QString relativePath READ relativePath NOTIFY relativePathChanged)
    Q_PROPERTY(QString name READ name CONSTANT)
    Q_PROPERTY(QString baseName READ baseName CONSTANT)
    Q_PROPERTY(QString parentDir READ parentDir CONSTANT)
    Q_PROPERTY(QString suffix READ suffix CONSTANT)
    Q_PROPERTY(qint64 size READ size CONSTANT)
    Q_PROPERTY(bool isDir READ isDir CONSTANT)
    Q_PROPERTY(bool isImage READ isImage CONSTANT)
    Q_PROPERTY(QString mimeType READ mimeType CONSTANT)
    Q_PROPERTY(QString mimeComment READ mimeComment CONSTANT)

public:
    explicit FileSystemEntry(const QString& path, QString relativePath, QObject* parent = nullptr);

    [[nodiscard]] QString path() const { return m_path; }
    [[nodiscard]] QString relativePath() const { return m_relativePath; }
    [[nodiscard]] QString name() const { return m_fileInfo.fileName(); }
    [[nodiscard]] QString baseName() const { return m_fileInfo.baseName(); }
    [[nodiscard]] QString parentDir() const { return m_fileInfo.absolutePath(); }
    [[nodiscard]] QString suffix() const { return m_fileInfo.suffix(); }
    [[nodiscard]] qint64 size() const { return m_fileInfo.size(); }
    [[nodiscard]] bool isDir() const { return m_fileInfo.isDir(); }
    [[nodiscard]] bool isImage() const;
    [[nodiscard]] QString mimeType() const;
    [[nodiscard]] QString mimeComment() const;

    void updateRelativePath(const QDir& dir);

signals:
    void relativePathChanged();

private:
    const QFileInfo m_fileInfo;

    const QString m_path;
    QString m_relativePath;

    mutable bool m_isImage;
    mutable bool m_isImageInitialised;

    mutable QMimeType m_mime;
    mutable bool m_mimeInitialised;

    [[nodiscard]] const QMimeType& mime() const;

    friend class FileSystemModel;
};

class FileSystemModel : public QAbstractListModel {
    Q_OBJECT
    QML_NAMED_ELEMENT(FileSystemModel)

    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(bool recursive READ recursive WRITE setRecursive NOTIFY recursiveChanged)
    Q_PROPERTY(bool watchChanges READ watchChanges WRITE setWatchChanges NOTIFY watchChangesChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)
    Q_PROPERTY(bool sortReverse READ sortReverse WRITE setSortReverse NOTIFY sortReverseChanged)
    Q_PROPERTY(
        caelestia::shell::models::FileSystemModel::Filters filter READ filter WRITE setFilter NOTIFY filterChanged)
    Q_PROPERTY(QStringList nameFilters READ nameFilters WRITE setNameFilters NOTIFY nameFiltersChanged)

    Q_PROPERTY(QQmlListProperty<caelestia::shell::models::FileSystemEntry> entries READ entries NOTIFY entriesChanged)

public:
    enum class Filter : quint8 {
        NoFilter = 0x0,
        Images = 0x1,
        Videos = 0x2,
        Files = 0x4,
        Dirs = 0x8,
    };
    Q_DECLARE_FLAGS(Filters, Filter)
    Q_FLAG(Filters)

    explicit FileSystemModel(QObject* parent = nullptr);

    [[nodiscard]] int rowCount(const QModelIndex& parent = QModelIndex()) const override;
    [[nodiscard]] QVariant data(const QModelIndex& index, int role = Qt::DisplayRole) const override;
    [[nodiscard]] QHash<int, QByteArray> roleNames() const override;

    [[nodiscard]] QString path() const { return m_path; }
    void setPath(const QString& path);

    [[nodiscard]] bool recursive() const { return m_recursive; }
    void setRecursive(bool recursive) { change(m_recursive, recursive, &FileSystemModel::recursiveChanged); }

    [[nodiscard]] bool watchChanges() const { return m_watchChanges; }
    void setWatchChanges(bool watchChanges) {
        change(m_watchChanges, watchChanges, &FileSystemModel::watchChangesChanged);
    }

    [[nodiscard]] bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool showHidden) { change(m_showHidden, showHidden, &FileSystemModel::showHiddenChanged); }

    [[nodiscard]] bool sortReverse() const { return m_sortReverse; }
    void setSortReverse(bool sortReverse) { change(m_sortReverse, sortReverse, &FileSystemModel::sortReverseChanged); }

    [[nodiscard]] Filters filter() const { return m_filter; }
    void setFilter(Filters filter) { change(m_filter, filter, &FileSystemModel::filterChanged); }

    [[nodiscard]] QStringList nameFilters() const { return m_nameFilters; }
    void setNameFilters(const QStringList& nameFilters) {
        change(m_nameFilters, nameFilters, &FileSystemModel::nameFiltersChanged);
    }

    [[nodiscard]] QQmlListProperty<FileSystemEntry> entries();

signals:
    void pathChanged();
    void recursiveChanged();
    void watchChangesChanged();
    void showHiddenChanged();
    void sortReverseChanged();
    void filterChanged();
    void nameFiltersChanged();
    void entriesChanged();

private:
    struct PathDiff {
        QSet<QString> removed;
        QSet<QString> added;
        QSet<QString> unread;
    };

    struct ScanFilters {
        QStringList nameFilters;
        QDir::Filters filters;
        std::function<bool(const QFileInfo&)> filterFn = nullptr;
    };

    QDir m_dir;
    QFileSystemWatcher m_watcher;
    // Reads the folder again when a file has been written to the end
    QTimer m_written;
    QList<FileSystemEntry*> m_entries;
    QHash<QString, QFuture<PathDiff>> m_futures;

    QString m_path;
    bool m_recursive;
    bool m_watchChanges;
    bool m_showHidden;
    bool m_sortReverse = false;
    Filters m_filter;
    QStringList m_nameFilters;

    template <typename T> void change(T& member, const T& value, void (FileSystemModel::*changed)()) {
        if (member == value)
            return;
        member = value;
        emit (this->*changed)();
        update();
    }

    void watchDirIfRecursive(const QString& path);
    void update();
    void updateWatcher();
    void updateEntries();
    void updateEntriesForDir(const QString& dir);
    [[nodiscard]] static ScanFilters filtersFor(Filters filter, const QStringList& nameFilters, bool showHidden);
    [[nodiscard]] static std::optional<QSet<QString>> scanDir(const QString& dir, const ScanFilters& filters,
        QDirIterator::IteratorFlags flags, const QPromise<PathDiff>& promise, QSet<QString>& unread);
    void watchUnread(const QString& dir, const QSet<QString>& paths);
    void applyChanges(const QSet<QString>& removedPaths, const QSet<QString>& addedPaths);
    [[nodiscard]] bool compareEntries(const FileSystemEntry* a, const FileSystemEntry* b) const;
};

} // namespace caelestia::shell::models

Q_DECLARE_OPERATORS_FOR_FLAGS(caelestia::shell::models::FileSystemModel::Filters)
