// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/quickshell-mirror/quickshell/blob/master/src/core/desktopentry.hpp (LGPL-3.0-only)
#pragma once

#include <qfilesystemwatcher.h>
#include <qfuturewatcher.h>
#include <qhash.h>
#include <qlist.h>
#include <qmap.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qset.h>
#include <qstringlist.h>
#include <qtimer.h>

namespace caelestia::shell::models {

struct ProgramActionWords {
    QString id;
    QString name;
    QString icon;
    QString execString;
    QStringList command;

    bool operator==(const ProgramActionWords&) const = default;
};

struct ProgramWords {
    QString id;
    QString name;
    QString genericName;
    QString startupClass;
    QString comment;
    QString icon;
    QString execString;
    QStringList command;
    QString workingDirectory;
    QStringList categories;
    QStringList keywords;
    QList<ProgramActionWords> actions;
    bool noDisplay = false;
    bool hidden = false;
    bool runInTerminal = false;

    bool operator==(const ProgramWords&) const = default;
};

using ProgramTable = QMap<QString, ProgramWords>;

struct ProgramFolder {
    QString real;
    quint64 node = 0;
    QStringList leadingTo;

    bool operator==(const ProgramFolder&) const = default;
};

struct ProgramReading {
    ProgramTable table;
    QStringList folders;
    QStringList files;
    qsizetype read = 0;
};

class ProgramAction : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("A ProgramAction comes from a Program")

    Q_PROPERTY(QString id READ id CONSTANT)
    Q_PROPERTY(QString name READ name CONSTANT)
    Q_PROPERTY(QString icon READ icon CONSTANT)
    Q_PROPERTY(QString execString READ execString CONSTANT)
    Q_PROPERTY(QStringList command READ command CONSTANT)

public:
    explicit ProgramAction(ProgramActionWords words, QObject* parent);

    [[nodiscard]] QString id() const { return m_words.id; }
    [[nodiscard]] QString name() const { return m_words.name; }
    [[nodiscard]] QString icon() const { return m_words.icon; }
    [[nodiscard]] QString execString() const { return m_words.execString; }
    [[nodiscard]] QStringList command() const { return m_words.command; }

private:
    const ProgramActionWords m_words;
};

class Program : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("A Program comes from ProgramFiles")

    Q_PROPERTY(QString id READ id CONSTANT)
    Q_PROPERTY(QString name READ name NOTIFY nameChanged)
    Q_PROPERTY(QString genericName READ genericName NOTIFY genericNameChanged)
    Q_PROPERTY(QString startupClass READ startupClass NOTIFY startupClassChanged)
    Q_PROPERTY(QString comment READ comment NOTIFY commentChanged)
    Q_PROPERTY(QString icon READ icon NOTIFY iconChanged)
    Q_PROPERTY(QString execString READ execString NOTIFY execStringChanged)
    Q_PROPERTY(QStringList command READ command NOTIFY commandChanged)
    Q_PROPERTY(QString workingDirectory READ workingDirectory NOTIFY workingDirectoryChanged)
    Q_PROPERTY(QStringList categories READ categories NOTIFY categoriesChanged)
    Q_PROPERTY(QStringList keywords READ keywords NOTIFY keywordsChanged)
    Q_PROPERTY(bool noDisplay READ noDisplay NOTIFY noDisplayChanged)
    Q_PROPERTY(bool runInTerminal READ runInTerminal NOTIFY runInTerminalChanged)
    Q_PROPERTY(QList<caelestia::shell::models::ProgramAction*> actions READ actions NOTIFY actionsChanged)

public:
    explicit Program(const ProgramWords& words, QObject* parent);

    void take(const ProgramWords& words);

    [[nodiscard]] QString id() const { return m_words.id; }
    [[nodiscard]] QString name() const { return m_words.name; }
    [[nodiscard]] QString genericName() const { return m_words.genericName; }
    [[nodiscard]] QString startupClass() const { return m_words.startupClass; }
    [[nodiscard]] QString comment() const { return m_words.comment; }
    [[nodiscard]] QString icon() const { return m_words.icon; }
    [[nodiscard]] QString execString() const { return m_words.execString; }
    [[nodiscard]] QStringList command() const { return m_words.command; }
    [[nodiscard]] QString workingDirectory() const { return m_words.workingDirectory; }
    [[nodiscard]] QStringList categories() const { return m_words.categories; }
    [[nodiscard]] QStringList keywords() const { return m_words.keywords; }
    [[nodiscard]] bool noDisplay() const { return m_words.noDisplay; }
    [[nodiscard]] bool runInTerminal() const { return m_words.runInTerminal; }
    [[nodiscard]] QList<ProgramAction*> actions() const { return m_actions; }

signals:
    void nameChanged();
    void genericNameChanged();
    void startupClassChanged();
    void commentChanged();
    void iconChanged();
    void execStringChanged();
    void commandChanged();
    void workingDirectoryChanged();
    void categoriesChanged();
    void keywordsChanged();
    void noDisplayChanged();
    void runInTerminalChanged();
    void actionsChanged();

private:
    void makeActions();

    ProgramWords m_words;
    QList<ProgramAction*> m_actions;
};

class ProgramFiles : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QList<caelestia::shell::models::Program*> list READ list NOTIFY revisionChanged)
    Q_PROPERTY(int revision READ revision NOTIFY revisionChanged)

public:
    explicit ProgramFiles(QObject* parent = nullptr);

    [[nodiscard]] QList<Program*> list() const { return m_list; }
    [[nodiscard]] int revision() const { return m_revision; }

    Q_INVOKABLE [[nodiscard]] caelestia::shell::models::Program* byId(const QString& id) const;
    Q_INVOKABLE [[nodiscard]] caelestia::shell::models::Program* heuristicLookup(const QString& name) const;

signals:
    void revisionChanged();

private:
    void watchFolders();
    [[nodiscard]] bool watch(const ProgramReading& reading);
    void lookAgain();
    void take(const ProgramTable& table);
    void arrange();

    const QStringList m_paths;
    QList<ProgramFolder> m_folders;
    QSet<QString> m_read;
    QFileSystemWatcher m_watcher;
    QTimer m_quiet;
    QFutureWatcher<ProgramReading> m_reader;
    bool m_again = false;

    ProgramTable m_table;
    QHash<QString, Program*> m_byId;
    QHash<QString, Program*> m_byLowerId;
    QHash<QString, Program*> m_byClass;
    QHash<QString, Program*> m_byLowerClass;
    QList<Program*> m_list;
    int m_revision = 0;
};

} // namespace caelestia::shell::models
