// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "words.hpp"
#include <KIO/Global>

namespace muda {

// --- Left pane: This PC ---

class FolderTree : public QTreeWidget
{
    Q_OBJECT
public:
    explicit FolderTree(QWidget *parent) : QTreeWidget(parent)
    {
        setHeaderHidden(true);
        setFrameShape(QFrame::NoFrame);
        setIndentation(14);
        setIconSize({16, 16});
        setVerticalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        setTextElideMode(Qt::ElideRight);
        setUniformRowHeights(true);
        setFocusPolicy(Qt::TabFocus);
        auto *pc = new QTreeWidgetItem(this, {name("pc")});
        pc->setIcon(0, QIcon::fromTheme("computer"));
        add(pc, QDir::homePath(), QDir::home().dirName(), true)->setIcon(0, QIcon::fromTheme("folder"));
        add(pc, "/", name("disk"), true)->setIcon(0, QIcon::fromTheme("drive-harddisk"));
        connect(this, &QTreeWidget::itemExpanded, this, [this](QTreeWidgetItem *i) { fill(i); fit(); });
        connect(this, &QTreeWidget::itemCollapsed, this, [this](QTreeWidgetItem *i) {
            if (!path(i).isEmpty()) m_watch.removePath(path(i));
            fit();
        });
        connect(this, &QTreeWidget::itemClicked, this, [this](QTreeWidgetItem *i) {
            if (path(i).isEmpty()) Q_EMIT chosen(pcPage);
            else Q_EMIT chosen(QUrl::fromLocalFile(path(i)));
        });
        connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this](const QString &dir) {
            for (QTreeWidgetItemIterator it(this); *it; ++it)
                if (path(*it) == dir && (*it)->isExpanded()) fill(*it);
            fit();
        });
        pc->setExpanded(true);
        // Right click on This PC: the page about this computer (modules/twins/open)
        setContextMenuPolicy(Qt::CustomContextMenu);
        connect(this, &QWidget::customContextMenuRequested, this, [this, pc](const QPoint &at) {
            const QString command = QStandardPaths::findExecutable(QStringLiteral("muda-properties"));
            if (itemAt(at) != pc || command.isEmpty()) return;
            auto *menu = new QMenu(this);
            menu->setAttribute(Qt::WA_DeleteOnClose);
            menu->addAction(QIcon::fromTheme("document-properties"), name("properties"), menu, [command] { QProcess::startDetached(command, {"pc:"}); });
            menu->popup(viewport()->mapToGlobal(at));
        });
    }

    void mark(const QString &dir, bool pc) // open the way to a folder and select it; empty selects nothing
    {
        if (m_marked && m_markedDir == dir && m_markedPc == pc) return;
        m_marked = true;
        m_markedDir = dir;
        m_markedPc = pc;
        const QSignalBlocker quiet(this);
        clearSelection();
        setCurrentItem(nullptr);
        if (pc) topLevelItem(0)->setSelected(true);
        else if (!dir.isEmpty()) {
            const QString home = QDir::homePath();
            const bool own = dir == home || dir.startsWith(home + '/');
            QTreeWidgetItem *at = topLevelItem(0)->child(own ? 0 : 1);
            const QString rest = own ? dir.mid(home.size()) : dir;
            topLevelItem(0)->setExpanded(true);
            for (const QString &part : rest.split('/', Qt::SkipEmptyParts)) {
                fill(at);
                QTreeWidgetItem *next = nullptr;
                for (int i = 0; i < at->childCount() && !next; ++i)
                    if (QFileInfo(path(at->child(i))).fileName() == part) next = at->child(i);
                if (!next) break; // a hidden folder: its parent is marked
                at->setExpanded(true);
                at = next;
            }
            at->setSelected(true);
            QTimer::singleShot(30, this, [this] { // once the pane has its new height
                const QList<QTreeWidgetItem *> marked = selectedItems();
                for (QWidget *w = parentWidget(); w && !marked.isEmpty(); w = w->parentWidget())
                    if (auto *pane = qobject_cast<QScrollArea *>(w)) {
                        const QPoint at = mapTo(pane->widget(), visualItemRect(marked.first()).center());
                        return pane->ensureVisible(0, at.y(), 0, 60);
                    }
            });
        }
        fit();
    }

    void fit()
    {
        int rows = 0;
        for (QTreeWidgetItem *i = topLevelItem(0); i; i = itemBelow(i)) ++rows;
        setFixedHeight(rows * qMax(1, sizeHintForRow(0)) + 8);
    }

Q_SIGNALS:
    void chosen(const QUrl &url);

private:
    static QString path(const QTreeWidgetItem *i) { return i->data(0, Qt::UserRole).toString(); }

    static bool hasFolders(const QString &dir) { return QDirIterator(dir, QDir::Dirs | QDir::NoDotAndDotDot).hasNext(); }

    static QIcon folderIcon(const QString &dir)
    {
        static const QHash<QString, QIcon> special = [] {
            QHash<QString, QIcon> map;
            for (auto place : {QStandardPaths::DesktopLocation, QStandardPaths::DownloadLocation, QStandardPaths::DocumentsLocation,
                               QStandardPaths::PicturesLocation, QStandardPaths::MusicLocation, QStandardPaths::MoviesLocation}) {
                const QString p = QStandardPaths::writableLocation(place);
                if (!p.isEmpty() && p != QDir::homePath())
                    map.insert(p, QIcon::fromTheme(KIO::iconNameForUrl(QUrl::fromLocalFile(p)), QIcon::fromTheme("folder")));
            }
            return map;
        }();
        static const QIcon plain = QIcon::fromTheme("folder");
        return special.value(dir, plain);
    }

    QTreeWidgetItem *add(QTreeWidgetItem *parent, const QString &dir, const QString &text, bool checkChildren = false)
    {
        auto *i = new QTreeWidgetItem(parent, {text});
        i->setData(0, Qt::UserRole, dir);
        i->setIcon(0, folderIcon(dir));
        // Avoid statting every subfolder synchronously on the GUI thread; fill() resolves empty folders on expand
        i->setChildIndicatorPolicy(!checkChildren || hasFolders(dir) ? QTreeWidgetItem::ShowIndicator : QTreeWidgetItem::DontShowIndicator);
        return i;
    }

    void fill(QTreeWidgetItem *item)
    {
        const QString dir = path(item);
        if (dir.isEmpty()) return;
        QStringList now = QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (int i = item->childCount() - 1; i >= 0; --i)
            if (!now.removeOne(item->child(i)->text(0))) delete item->child(i);
        for (const QString &n : std::as_const(now)) add(item, QDir(dir).filePath(n), n, false);
        item->sortChildren(0, Qt::AscendingOrder);
        item->setChildIndicatorPolicy(item->childCount() ? QTreeWidgetItem::ShowIndicator : QTreeWidgetItem::DontShowIndicator);
        if (!m_watch.directories().contains(dir)) m_watch.addPath(dir);
    }

    QFileSystemWatcher m_watch;
    QString m_markedDir;
    bool m_markedPc = false;
    bool m_marked = false;
};

} // namespace muda
