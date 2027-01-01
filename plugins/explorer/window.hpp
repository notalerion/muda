// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "address.hpp"
#include "home.hpp"
#include "pane.hpp"
#include "pc.hpp"
#include "search.hpp"
#include "titlerow.hpp"
#include <KActionCollection>
#include <KXmlGuiWindow>

namespace muda {

// --- Another style ---

// A program cannot change its style while it runs. A window with one tab opens again in the look of the new
// style, same folder, same desktop, and this one goes; what it still copies is finished first (KIO holds the
// program). Windows with several tabs stay: their other folders would be lost.
inline void openAgain(QMainWindow *window, const QUrl &url)
{
    auto env = QProcessEnvironment::systemEnvironment();
    for (const char *list : {"PATH", "XDG_CONFIG_DIRS", "XDG_DATA_DIRS", "QT_PLUGIN_PATH"}) { // without the old look
        QStringList parts = env.value(list).split(':', Qt::SkipEmptyParts);
        parts.removeIf([](const QString &part) { return part.contains("/muda/files/") || part.endsWith("/muda/qt"); });
        if (parts.isEmpty()) env.remove(list);
        else env.insert(list, parts.join(':'));
    }
    env.remove("MUDA_FILES_UI");
    env.remove("MUDA_FILES_LOOK");
    env.remove("MUDA_FILES_STATE");
    env.remove("LANGUAGE");
    QProcess open;
    open.setProcessEnvironment(env);
    open.setProgram("python3");
    const QString page = isPc(url) || isHome(url) ? "computer" : url.scheme() == "trash" ? "trash" : url.isLocalFile() ? url.toLocalFile() : url.toString();
    open.setArguments({env.value("MUDA_FILES_OPEN"), "--instead-of", QString::number(QCoreApplication::applicationPid()), page});
    if (open.startDetached()) QTimer::singleShot(1500, window, &QWidget::close);
}

class Window : public QObject
{
    Q_OBJECT
public:
    explicit Window(QMainWindow *w) : QObject(w), m_window(w), m_address(new Address(w))
    {
        m_later.setSingleShot(true);
        m_later.setInterval(0);
        connect(&m_later, &QTimer::timeout, this, &Window::refresh);
        connect(w, dolphin::urlChanged, this, SLOT(moved(QUrl)));
        connect(w, &QWidget::windowTitleChanged, this, [this] {
            if (!m_naming) m_theirs = m_window->windowTitle();
            title();
            m_later.start();
        });
        connect(m_address, &Address::changed, &m_later, qOverload<>(&QTimer::start));
        m_pages = w->findChild<QTabWidget *>(dolphin::tabWidget);
        auto *dock = w->findChild<QDockWidget *>(dolphin::placesDock);
        m_list = dock ? qobject_cast<QListView *>(dock->widget()) : nullptr;
        if (look.explorer && m_list) {
            m_pane = new Pane(dock, m_list);
            connect(m_pane, &Pane::chosen, this, &Window::go);
            connect(m_pane, &Pane::changed, &m_later, qOverload<>(&QTimer::start));
        }
        dress();
        if (m_pages) connect(m_pages, &QTabWidget::currentChanged, this, [this] { m_later.start(); });
        if (m_pages)
            if (KUrlNavigator *address = m_address->navigator()) tellFolder(address->locationUrl());
        m_later.start();
        if (!qEnvironmentVariableIsSet("MUDA_FILES_OPEN")) return; // not opened by modules/files/open
        m_style.addPaths({ourFolder(), ourFolder() + "/files"});
        connect(&m_style, &QFileSystemWatcher::directoryChanged, &m_restyle, qOverload<>(&QTimer::start));
        m_restyle.setSingleShot(true);
        m_restyle.setInterval(3000); // the look for the file manager is made in that time
        connect(&m_restyle, &QTimer::timeout, this, &Window::follow);
    }

    void dress() // also after KDE has made the toolbars again
    {
        if (!look.explorer) return;
        auto *main = m_window->findChild<QToolBar *>(dolphin::mainToolBar);
        if (!main) return;
        if (m_pages && !m_tabs) {
            m_tabs = new TabRow(m_window, m_pages);
            connect(m_tabs, &TabRow::changed, &m_later, qOverload<>(&QTimer::start));
        }
        if (m_tabs) {
            m_window->insertToolBar(main, m_tabs);
            if (!m_window->toolBarBreak(main)) m_window->insertToolBarBreak(main);
            m_tabs->show();
        }
        if (m_window->findChild<QToolBar *>(dolphin::commandBar) && !main->findChild<SearchBox *>()) m_box = new SearchBox(main, [this] { return activeView(); }); // only in our layout
        for (QToolBar *bar : m_window->findChildren<QToolBar *>())
            for (QAction *a : bar->actions()) rename(a);
    }

public Q_SLOTS:
    void moved(const QUrl &url)
    {
        tellFolder(url);
        title();
        m_later.start();
    }

private:
    void tellFolder(const QUrl &url)
    {
        m_url = url;
        m_window->setWindowFilePath(url.toLocalFile());
    }

    void title()
    {
        const QString ours = pageName(m_url);
        const QString wanted = ours.isEmpty() ? m_theirs : ours; // Dolphin may name the window before or after it says where it is
        if (wanted.isEmpty() || m_window->windowTitle() == wanted) return;
        m_naming = true;
        m_window->setWindowTitle(wanted);
        m_naming = false;
    }

    KFilePlacesModel *model()
    {
        if (!m_model && m_list) m_model = qobject_cast<KFilePlacesModel *>(m_list->model());
        if (!m_model) m_model = new KFilePlacesModel(this);
        return m_model;
    }

    QHash<QString, QString> shownNames() // the names Places has, except of the user's own folder
    {
        QHash<QString, QString> shown;
        for (int i = 0; i < model()->rowCount(); ++i) {
            const QModelIndex place = m_model->index(i, 0);
            shown.insert(m_model->url(place).adjusted(QUrl::StripTrailingSlash).toLocalFile(), m_model->text(place));
        }
        shown.remove(QDir::homePath());
        return shown;
    }

    void pc()
    {
        QWidget *view = activeView();
        if (!view) return;
        auto *page = view->findChild<PcPage *>(Qt::FindDirectChildrenOnly);
        if (isPc(m_url) && !page) {
            page = new PcPage(view, model(), shownNames());
            connect(page, &PcPage::chosen, this, &Window::go);
            connect(page, &PcPage::beside, this, [this](const QUrl &url) { QMetaObject::invokeMethod(m_window, dolphin::openTab, Q_ARG(QUrl, url)); });
        }
        if (page) page->setShown(isPc(m_url));
    }

    void go(const QUrl &url) { QMetaObject::invokeMethod(m_window, dolphin::changeUrl, Q_ARG(QUrl, url)); }

    QWidget *activeView() const // the DolphinViewContainer of the open tab
    {
        QWidget *page = m_pages ? m_pages->currentWidget() : nullptr;
        if (!page) return nullptr;
        for (QWidget *w : page->findChildren<QWidget *>())
            if (w->inherits(dolphin::Page) && !w->isHidden()) return w;
        return nullptr;
    }

    static QString ourFolder() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/muda"; }

    void follow()
    {
        const QString now = QFileInfo(QFile::symLinkTarget(ourFolder() + "/files/current")).fileName();
        if (now != look.style && m_pages && m_pages->count() == 1 && m_url.isValid()) openAgain(m_window, m_url);
    }

    void refresh()
    {
        const bool home = isHome(m_url), computer = isPc(m_url);
        title();
        model();
        pc();
        if (auto *gui = qobject_cast<KXmlGuiWindow *>(m_window); gui && computer != m_onPc && !look.plain()) {
            m_onPc = computer; // nothing there can be cut or renamed
            for (const char *own : {"edit_cut", "edit_copy", "renamefile", "movetotrash"})
                if (QAction *a = gui->actionCollection()->action(QLatin1String(own)); a && (computer || own == QLatin1String("edit_copy"))) a->setEnabled(!computer);
        }
        if (!look.explorer) {
            if (m_pages)
                for (int i = 0; i < m_pages->count(); ++i) {
                    const QString ours = pageName(i == m_pages->currentIndex() ? m_url : QUrl::fromUserInput(m_pages->tabToolTip(i)));
                    if (!ours.isEmpty() && m_pages->tabText(i) != ours) m_pages->setTabText(i, ours);
                }
            for (int i = 0; m_list && i < m_model->rowCount(); ++i) {
                const bool mine = isRoot(m_model->url(m_model->index(i, 0)));
                if (mine && !m_root) m_root = new RootRow(m_list);
                if (mine || m_list->itemDelegateForRow(i)) m_list->setItemDelegateForRow(i, mine ? m_root : nullptr);
            }
        }
        if (m_tabs) m_tabs->sync(m_url);
        if (m_pane) m_pane->sync(m_url);
        if (m_box) m_box->sync(m_url, !pageName(m_url).isEmpty() ? pageName(m_url) : m_pages ? m_pages->tabBar()->tabText(m_pages->currentIndex()).remove('&') : m_url.fileName());
        m_address->show(computer || home ? pageName(m_url) : QString(), computer ? "computer" : "user-home");
        m_address->crumbs(m_model, m_url);
        if (QWidget *view = activeView()) {
            auto *quick = view->findChild<QuickAccess *>(Qt::FindDirectChildrenOnly);
            if (home && !quick) {
                quick = new QuickAccess(view, shownNames());
                connect(quick, &QuickAccess::chosen, this, &Window::go);
            }
            if (quick) quick->setShown(home);
        }
    }

    QMainWindow *m_window;
    Address *m_address;
    QTabWidget *m_pages = nullptr;
    QListView *m_list = nullptr;
    Pane *m_pane = nullptr;
    TabRow *m_tabs = nullptr;
    QPointer<SearchBox> m_box;
    QStyledItemDelegate *m_root = nullptr;
    KFilePlacesModel *m_model = nullptr;
    QTimer m_later;
    QTimer m_restyle;
    QFileSystemWatcher m_style;
    QString m_theirs; // the title Dolphin gave
    QUrl m_url;
    bool m_naming = false, m_onPc = false;
};

} // namespace muda
