// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/quickshell-mirror/quickshell/blob/master/src/core/desktopentry.cpp (LGPL-3.0-only)
#include "programfiles.hpp"

#include <qdir.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qset.h>
#include <qtconcurrentrun.h>

#include <sys/stat.h>

#include <algorithm>
#include <ranges>
#include <utility>

namespace caelestia::shell::models {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr qint64 largestFile = 1024 * 1024;
constexpr int deepestFolder = 4;
constexpr qsizetype mostFolders = 200;
constexpr qsizetype mostFiles = 5000;

struct Language {
    QString name;
    QString territory;
    QString modifier;
};

struct Said {
    int nearness = 0;
    QString value;
};

using Group = QHash<QString, Said>;

Language languageOf(const QString& locale) {
    const auto modifier = locale.section(u'@', 1);
    const auto place = locale.section(u'@', 0, 0).section(u'.', 0, 0);
    return { .name = place.section(u'_', 0, 0), .territory = place.section(u'_', 1), .modifier = modifier };
}

const Language& ours() {
    static const auto language = [] {
        const auto messages = qEnvironmentVariable("LC_MESSAGES");
        return languageOf(messages.isEmpty() ? qEnvironmentVariable("LANG") : messages);
    }();
    return language;
}

int nearnessOf(const Language& said) {
    if (said.name.isEmpty() || said.name != ours().name)
        return 0;
    if (!said.modifier.isEmpty() && said.modifier != ours().modifier)
        return 0;
    if (!said.territory.isEmpty() && said.territory != ours().territory)
        return 0;
    return 1 + (said.territory.isEmpty() ? 0 : 2) + (said.modifier.isEmpty() ? 0 : 1);
}

QHash<QString, Group> groupsOf(const QString& text) {
    QHash<QString, Group> groups;
    Group* group = nullptr;

    for (const auto& whole : QStringView(text).split(u'\n', Qt::SkipEmptyParts)) {
        const auto line = whole.trimmed();
        if (line.isEmpty() || line.startsWith(u'#'))
            continue;
        if (line.startsWith(u'[') && line.endsWith(u']')) {
            group = &groups[line.sliced(1, line.size() - 2).toString()];
            continue;
        }

        const auto equals = line.indexOf(u'=');
        if (!group || equals == -1)
            continue;

        const auto key = line.first(equals).trimmed();
        const auto bracket = key.indexOf(u'[');
        const bool plain = bracket == -1;
        const auto word = (plain ? key : key.first(bracket)).toString();
        const int nearness = plain ? 0 : nearnessOf(languageOf(key.sliced(bracket + 1).chopped(1).toString()));

        const auto old = group->constFind(word);
        if (old == group->cend() || nearness > old->nearness || (old->nearness == 0 && plain))
            group->insert(word, { .nearness = nearness, .value = line.sliced(equals + 1).trimmed().toString() });
    }

    return groups;
}

QStringList commandOf(const QString& exec) {
    QStringList command;
    QString word;
    bool quoted = false;
    bool percent = false;
    int escape = 0;

    const auto finish = [&] {
        if (!word.isEmpty())
            command << std::exchange(word, {});
    };

    for (const auto c : exec) {
        if (escape == 0 && c == u'\\') {
            escape = 1;
        } else if (quoted) {
            if (c == u'\\') {
                if (++escape == 4) {
                    word += u'\\';
                    escape = 0;
                }
            } else if (escape == 2) {
                word += c;
                escape = 0;
            } else if (escape != 0) {
                static const QHash<QChar, QChar> meant{ { u's', u' ' }, { u'n', u'\n' }, { u't', u'\t' },
                    { u'r', u'\r' } };
                word += meant.value(c, c);
                escape = 0;
            } else if (c == u'"' || c == u'\'') {
                quoted = false;
            } else {
                word += c;
            }
        } else if (escape != 0) {
            word += c;
            escape = 0;
        } else if (percent) {
            if (c == u'%')
                word += c;
            percent = false;
        } else if (c == u'%') {
            percent = true;
        } else if (c == u'"' || c == u'\'') {
            quoted = true;
        } else if (c == u' ') {
            finish();
        } else {
            word += c;
        }
    }

    finish();
    return command;
}

ProgramWords wordsOf(const QString& id, const QString& text) {
    const auto groups = groupsOf(text);
    const auto main = groups.value(u"Desktop Entry"_s);
    const auto said = [&main](const QString& key) { return main.value(key).value; };
    const auto list = [&said](const QString& key) { return said(key).split(u';', Qt::SkipEmptyParts); };

    if (said(u"Type"_s) != u"Application"_s)
        return {};

    QList<ProgramActionWords> actions;
    for (const auto& action : list(u"Actions"_s)) {
        const auto group = groups.constFind(u"Desktop Action "_s + action);
        if (group == groups.cend())
            continue;
        const auto exec = group->value(u"Exec"_s).value;
        actions << ProgramActionWords{
            .id = action,
            .name = group->value(u"Name"_s).value,
            .icon = group->value(u"Icon"_s).value,
            .execString = exec,
            .command = commandOf(exec),
        };
    }

    return {
        .id = id,
        .name = said(u"Name"_s),
        .genericName = said(u"GenericName"_s),
        .startupClass = said(u"StartupWMClass"_s),
        .comment = said(u"Comment"_s),
        .icon = said(u"Icon"_s),
        .execString = said(u"Exec"_s),
        .command = commandOf(said(u"Exec"_s)),
        .workingDirectory = said(u"Path"_s),
        .categories = list(u"Categories"_s),
        .keywords = list(u"Keywords"_s),
        .actions = actions,
        .noDisplay = said(u"NoDisplay"_s) == u"true"_s,
        .hidden = said(u"Hidden"_s) == u"true"_s,
        .runInTerminal = said(u"Terminal"_s) == u"true"_s,
    };
}

QStringList programPaths() {
    auto home = qEnvironmentVariable("XDG_DATA_HOME");
    if (home.isEmpty())
        home = QDir::homePath() + u"/.local/share"_s;
    auto shared = qEnvironmentVariable("XDG_DATA_DIRS");
    if (shared.isEmpty())
        shared = u"/usr/local/share:/usr/share"_s;

    QStringList paths;
    for (const auto& folder : QStringList{ home } + shared.split(u':', Qt::SkipEmptyParts)) {
        if (QDir::isAbsolutePath(folder))
            paths << QDir::cleanPath(folder + u"/applications"_s);
    }
    paths.removeDuplicates();
    return paths;
}

quint64 nodeOf(const QString& path) {
    struct stat found{};
    return ::stat(QFile::encodeName(path).constData(), &found) == 0 ? found.st_ino : 0;
}

ProgramFolder folderOf(const QString& path) {
    ProgramFolder folder;
    QString at = u"/"_s;
    for (const auto& part : path.split(u'/', Qt::SkipEmptyParts)) {
        const QFileInfo next(QDir(at).filePath(part));
        if (next.isSymLink() || !next.exists())
            folder.leadingTo << at;
        if (!next.exists())
            return folder;
        at = next.filePath();
    }
    folder.real = QFileInfo(at).canonicalFilePath();
    folder.node = nodeOf(at);
    return folder;
}

QList<ProgramFolder> foldersOf(const QStringList& paths) {
    QList<ProgramFolder> folders;
    for (const auto& path : paths)
        folders << folderOf(path);
    return folders;
}

void readFolder(const QDir& folder, const QString& prefix, int depth, QSet<QString>& seen, ProgramReading& reading) {
    const auto real = folder.canonicalPath();
    if (real.isEmpty() || seen.contains(real) || depth > deepestFolder || reading.folders.size() >= mostFolders)
        return;
    seen.insert(real);
    reading.folders << real;

    const bool canChange = QFileInfo(real).isWritable();
    for (const auto& found : folder.entryInfoList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot)) {
        if (found.isDir()) {
            readFolder(QDir(found.filePath()), prefix + found.fileName() + u'-', depth + 1, seen, reading);
            continue;
        }
        if (found.suffix() != u"desktop"_s || !found.isFile() || reading.read >= mostFiles)
            continue;

        QFile file(found.filePath());
        if (found.size() > largestFile || !file.open(QFile::ReadOnly))
            continue;
        ++reading.read;
        if (canChange)
            reading.files << found.filePath();

        const auto id = prefix + found.completeBaseName();
        const auto words = wordsOf(id, QString::fromUtf8(file.read(largestFile)));
        if (words.hidden)
            reading.table.remove(id);
        else if (!words.name.isEmpty())
            reading.table.insert(id, words);
    }
}

ProgramReading readAll(const QList<ProgramFolder>& folders) {
    ProgramReading reading;
    for (const auto& folder : folders | std::views::reverse) {
        QSet<QString> seen;
        if (!folder.real.isEmpty())
            readFolder(QDir(folder.real), {}, 0, seen, reading);
    }
    return reading;
}

} // namespace

ProgramAction::ProgramAction(ProgramActionWords words, QObject* parent)
    : QObject(parent)
    , m_words(std::move(words)) {}

Program::Program(const ProgramWords& words, QObject* parent)
    : QObject(parent)
    , m_words(words) {
    makeActions();
}

void Program::makeActions() {
    for (auto* action : std::exchange(m_actions, {}))
        action->deleteLater();
    for (const auto& words : std::as_const(m_words.actions))
        m_actions << new ProgramAction(words, this);
}

void Program::take(const ProgramWords& words) {
    const auto before = std::exchange(m_words, words);
    const bool otherActions = before.actions != m_words.actions;
    if (otherActions)
        makeActions();

    const auto tell = [this, &before](auto word, auto changed) {
        if (before.*word != m_words.*word)
            emit(this->*changed)();
    };
    tell(&ProgramWords::name, &Program::nameChanged);
    tell(&ProgramWords::genericName, &Program::genericNameChanged);
    tell(&ProgramWords::startupClass, &Program::startupClassChanged);
    tell(&ProgramWords::comment, &Program::commentChanged);
    tell(&ProgramWords::icon, &Program::iconChanged);
    tell(&ProgramWords::execString, &Program::execStringChanged);
    tell(&ProgramWords::command, &Program::commandChanged);
    tell(&ProgramWords::workingDirectory, &Program::workingDirectoryChanged);
    tell(&ProgramWords::categories, &Program::categoriesChanged);
    tell(&ProgramWords::keywords, &Program::keywordsChanged);
    tell(&ProgramWords::noDisplay, &Program::noDisplayChanged);
    tell(&ProgramWords::runInTerminal, &Program::runInTerminalChanged);
    if (otherActions)
        emit actionsChanged();
}

ProgramFiles::ProgramFiles(QObject* parent)
    : QObject(parent)
    , m_paths(programPaths()) {
    m_quiet.setSingleShot(true);
    m_quiet.setInterval(100);
    connect(&m_quiet, &QTimer::timeout, this, &ProgramFiles::lookAgain);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_quiet, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this](const QString& path) {
        if (m_read.contains(path) || foldersOf(m_paths) != m_folders)
            m_quiet.start();
    });
    connect(&m_reader, &QFutureWatcher<ProgramReading>::finished, this, [this] {
        const auto reading = m_reader.result();
        const bool foundMore = watch(reading);
        take(reading.table);
        if (foundMore || std::exchange(m_again, false))
            lookAgain();
    });

    watchFolders();
    const auto reading = readAll(m_folders);
    if (watch(reading))
        m_quiet.start();
    take(reading.table);
}

void ProgramFiles::watchFolders() {
    auto folders = foldersOf(m_paths);
    if (folders == m_folders)
        return;
    m_folders = std::move(folders);

    if (const auto old = m_watcher.directories() + m_watcher.files(); !old.isEmpty())
        m_watcher.removePaths(old);
    m_read.clear();
    QStringList wanted;
    for (const auto& folder : std::as_const(m_folders)) {
        wanted << folder.leadingTo;
        if (!folder.real.isEmpty()) {
            wanted << folder.real;
            m_read.insert(folder.real);
        }
    }
    wanted.removeDuplicates();
    if (!wanted.isEmpty())
        m_watcher.addPaths(wanted);
}

bool ProgramFiles::watch(const ProgramReading& reading) {
    const auto missingIn = [](const QStringList& wanted, const QStringList& watched) {
        const QSet<QString> have(watched.begin(), watched.end());
        QStringList missing;
        std::ranges::copy_if(wanted, std::back_inserter(missing), [&have](const QString& path) {
            return !have.contains(path);
        });
        missing.removeDuplicates();
        return missing;
    };

    if (const auto files = missingIn(reading.files, m_watcher.files()); !files.isEmpty())
        m_watcher.addPaths(files);

    const auto folders = missingIn(reading.folders, m_watcher.directories());
    if (folders.isEmpty())
        return false;
    const auto refused = m_watcher.addPaths(folders);
    m_read.unite(QSet<QString>(folders.begin(), folders.end()));
    return refused.size() < folders.size();
}

void ProgramFiles::lookAgain() {
    if (m_reader.isRunning()) {
        m_again = true;
        return;
    }
    watchFolders();
    m_reader.setFuture(QtConcurrent::run(readAll, m_folders));
}

void ProgramFiles::take(const ProgramTable& table) {
    if (table == m_table)
        return;

    QList<Program*> gone;
    for (const auto& id : m_table.keys()) {
        if (!table.contains(id))
            gone << m_byId.take(id);
    }
    m_table = table;
    for (const auto& words : table) {
        if (auto* program = m_byId.value(words.id))
            program->take(words);
        else
            m_byId.insert(words.id, new Program(words, this));
    }

    arrange();
    ++m_revision;
    emit revisionChanged();
    for (auto* program : std::as_const(gone))
        program->deleteLater();
}

void ProgramFiles::arrange() {
    m_list.clear();
    m_byLowerId.clear();
    m_byClass.clear();
    m_byLowerClass.clear();

    const auto shownFirst = [](QHash<QString, Program*>& index, const QString& key, Program* program) {
        auto*& place = index[key];
        if (!place || (place->noDisplay() && !program->noDisplay()))
            place = program;
    };
    for (const auto& words : std::as_const(m_table)) {
        auto* program = m_byId.value(words.id);
        m_byLowerId.insert(words.id.toLower(), program);
        if (!words.noDisplay)
            m_list << program;
        if (!words.startupClass.isEmpty()) {
            shownFirst(m_byClass, words.startupClass, program);
            shownFirst(m_byLowerClass, words.startupClass.toLower(), program);
        }
    }
}

Program* ProgramFiles::byId(const QString& id) const {
    auto* exact = m_byId.value(id);
    return exact ? exact : m_byLowerId.value(id.toLower());
}

Program* ProgramFiles::heuristicLookup(const QString& name) const {
    if (auto* program = byId(name))
        return program;
    auto* exact = m_byClass.value(name);
    return exact ? exact : m_byLowerClass.value(name.toLower());
}

} // namespace caelestia::shell::models
