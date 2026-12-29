// SPDX-License-Identifier: GPL-3.0-or-later
// Explorer look for Dolphin: see README.md
#include <KFilePlacesModel>
#include <KIO/Global>
#include <KLocalizedString>
#include <KPropertiesDialog>
#include <KUrlNavigator>
#include <QtWidgets>

namespace {

const QUrl homePage(QStringLiteral("recentlyused:/files"));

// --- Names as Windows has them: English, Portuguese, Brazilian Portuguese, Spanish ---

const QHash<QString, QStringList> &names()
{
    static const QHash<QString, QStringList> table{
        {"new_menu", {"New", "Novo", "Novo", "Nuevo"}},
        {"sort", {"Sort", "Ordenar", "Classificar", "Ordenar"}},
        {"view_mode", {"View", "Ver", "Visualizar", "Ver"}},
        {"edit_cut", {"Cut", "Cortar", "Recortar", "Cortar"}},
        {"edit_copy", {"Copy", "Copiar", "Copiar", "Copiar"}},
        {"edit_paste", {"Paste", "Colar", "Colar", "Pegar"}},
        {"renamefile", {"Rename", "Mudar o nome", "Renomear", "Cambiar nombre"}},
        {"movetotrash", {"Delete", "Eliminar", "Excluir", "Eliminar"}},
        {"open_in_new_tab", {"Open in new tab", "Abrir num novo separador", "Abrir em uma nova guia", "Abrir en una pestaña nueva"}},
        {"open_in_new_tabs", {"Open in new tabs", "Abrir em novos separadores", "Abrir em novas guias", "Abrir en pestañas nuevas"}},
        {"open_in_new_window", {"Open in new window", "Abrir numa nova janela", "Abrir em uma nova janela", "Abrir en una ventana nueva"}},
        {"copy_location", {"Copy as path", "Copiar como caminho", "Copiar como caminho", "Copiar como ruta de acceso"}},
        {"open_terminal_here", {"Open in Terminal", "Abrir no Terminal", "Abrir no Terminal", "Abrir en Terminal"}},
        {"properties", {"Properties", "Propriedades", "Propriedades", "Propiedades"}},
        {"open", {"Open", "Abrir", "Abrir", "Abrir"}},
        {"modified", {"Date modified", "Data de modificação", "Data de modificação", "Fecha de modificación"}},
        {"home", {"Home", "Base", "Início", "Inicio"}},
        {"quick", {"Quick access", "Acesso rápido", "Acesso rápido", "Acceso rápido"}},
        {"recent", {"Recent", "Recentes", "Recentes", "Recientes"}},
        {"local", {"Stored locally", "Armazenado localmente", "Armazenado localmente", "Almacenado localmente"}},
        {"pc", {"This PC", "Este PC", "Este Computador", "Este equipo"}},
        {"disk", {"Local Disk (/)", "Disco Local (/)", "Disco Local (/)", "Disco local (/)"}},
        {"search", {"Search %1", "Procurar em %1", "Pesquisar em %1", "Buscar en %1"}},
        {"newtab", {"Add new tab", "Adicionar novo separador", "Adicionar nova guia", "Agregar nueva pestaña"}},
    };
    return table;
}

int language() // column of the table, -1 for any other language
{
    static const int column = [] {
        const QString l = QLocale::system().uiLanguages().value(0).replace('_', '-');
        return l.startsWith("pt-BR") ? 2 : l.startsWith("pt") ? 1 : l.startsWith("es") ? 3 : l.startsWith("en") || l == "C" ? 0 : -1;
    }();
    return column;
}

QString name(const QString &key) { return names().value(key).value(qMax(0, language())); }

void rename(QAction *action)
{
    if (action && language() >= 0 && names().contains(action->objectName()) && action->text().remove('&') != name(action->objectName()))
        action->setText(name(action->objectName()));
}

QIcon icon(const char *ours, const char *theirs) { return QIcon::fromTheme(QLatin1String(ours), QIcon::fromTheme(QLatin1String(theirs))); }

QColor veil(const QPalette &p, qreal strength) // grey that lets the ground through
{
    QColor c = p.color(QPalette::Text);
    c.setAlphaF(strength);
    return c;
}

bool inFiles(const QWidget *w) // the list of files, or a part of it
{
    for (; w; w = w->parentWidget())
        if (w->inherits("KItemListContainer")) return true;
    return false;
}

bool usedKeys = false; // the outline of the current file shows only for who moves with the keys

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
        add(pc, QDir::homePath(), QDir::home().dirName())->setIcon(0, QIcon::fromTheme("folder"));
        add(pc, "/", name("disk"))->setIcon(0, QIcon::fromTheme("drive-harddisk"));
        connect(this, &QTreeWidget::itemExpanded, this, [this](QTreeWidgetItem *i) { fill(i); fit(); });
        connect(this, &QTreeWidget::itemCollapsed, this, [this](QTreeWidgetItem *i) {
            if (!path(i).isEmpty()) m_watch.removePath(path(i));
            fit();
        });
        connect(this, &QTreeWidget::itemClicked, this, [this](QTreeWidgetItem *i) {
            if (path(i).isEmpty()) i->setExpanded(!i->isExpanded());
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

    void mark(const QString &dir) // open the way to a folder and select it; empty selects nothing
    {
        const QSignalBlocker quiet(this);
        clearSelection();
        setCurrentItem(nullptr);
        if (!dir.isEmpty()) {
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

    QTreeWidgetItem *add(QTreeWidgetItem *parent, const QString &dir, const QString &text)
    {
        auto *i = new QTreeWidgetItem(parent, {text});
        i->setData(0, Qt::UserRole, dir);
        i->setIcon(0, QIcon::fromTheme(KIO::iconNameForUrl(QUrl::fromLocalFile(dir)), QIcon::fromTheme("folder")));
        i->setChildIndicatorPolicy(hasFolders(dir) ? QTreeWidgetItem::ShowIndicator : QTreeWidgetItem::DontShowIndicator);
        return i;
    }

    void fill(QTreeWidgetItem *item)
    {
        const QString dir = path(item);
        if (dir.isEmpty()) return;
        QStringList now = QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (int i = item->childCount() - 1; i >= 0; --i)
            if (!now.removeOne(item->child(i)->text(0))) delete item->child(i);
        for (const QString &n : std::as_const(now)) add(item, QDir(dir).filePath(n), n);
        item->sortChildren(0, Qt::AscendingOrder);
        item->setChildIndicatorPolicy(item->childCount() ? QTreeWidgetItem::ShowIndicator : QTreeWidgetItem::DontShowIndicator);
        if (!m_watch.directories().contains(dir)) m_watch.addPath(dir);
    }

    QFileSystemWatcher m_watch;
};

// --- Home: Quick access above the recent files ---

class QuickAccess : public QWidget
{
    Q_OBJECT
public:
    QuickAccess(QWidget *view, const QHash<QString, QString> &shown) : QWidget(view)
    {
        setAutoFillBackground(true);
        setBackgroundRole(QPalette::Base);
        m_quick = heading(name("quick"));
        m_recent = heading(name("recent"));
        for (auto place : {QStandardPaths::DesktopLocation, QStandardPaths::DownloadLocation, QStandardPaths::DocumentsLocation,
                           QStandardPaths::PicturesLocation, QStandardPaths::MusicLocation, QStandardPaths::MoviesLocation, QStandardPaths::HomeLocation}) {
            const QString dir = QStandardPaths::writableLocation(place);
            if (!QFileInfo(dir).isDir() || (place != QStandardPaths::HomeLocation && dir == QDir::homePath())) continue;
            const QUrl url = QUrl::fromLocalFile(dir);
            auto *tile = new QPushButton(QIcon::fromTheme(place == QStandardPaths::HomeLocation ? QStringLiteral("folder") : KIO::iconNameForUrl(url)), "  " + shown.value(dir, QDir(dir).dirName()) + "\n  " + name("local"), this);
            tile->setFlat(true);
            tile->setIconSize({48, 48});
            tile->setStyleSheet("QPushButton { text-align: left; border: none; border-radius: 4px; padding: 8px; background: transparent; }"
                                "QPushButton:hover, QPushButton:focus { background: rgba(128, 128, 128, 16%); }");
            connect(tile, &QPushButton::clicked, this, [this, url] { Q_EMIT chosen(url); });
            m_tiles << tile;
        }
        view->installEventFilter(this);
        place();
    }

    void setShown(bool on)
    {
        setVisible(on);
        place();
    }

Q_SIGNALS:
    void chosen(const QUrl &url);

protected:
    bool eventFilter(QObject *, QEvent *e) override
    {
        if (e->type() == QEvent::Resize) place();
        return false;
    }

private:
    QLabel *heading(const QString &text)
    {
        auto *l = new QLabel(text, this);
        QFont f = l->font();
        f.setWeight(QFont::DemiBold);
        l->setFont(f);
        return l;
    }

    void place()
    {
        const int width = parentWidget()->width(), columns = qBound(1, (width - 24) / 230, 4);
        m_quick->setGeometry(20, 12, width - 40, 24);
        for (int i = 0; i < m_tiles.size(); ++i)
            m_tiles[i]->setGeometry(12 + i % columns * 230, 42 + i / columns * 70, 224, 66);
        const int bottom = 42 + (m_tiles.size() + columns - 1) / columns * 70;
        m_recent->setGeometry(20, bottom + 10, width - 40, 24);
        setGeometry(0, 0, width, bottom + 42);
        if (parentWidget()->layout()) parentWidget()->layout()->setContentsMargins(0, isHidden() ? 0 : height(), 0, 0);
    }

    QLabel *m_quick, *m_recent;
    QList<QPushButton *> m_tiles;
};

// --- One window ---

class Window : public QObject
{
    Q_OBJECT
public:
    explicit Window(QMainWindow *w) : QObject(w), m_window(w)
    {
        m_later.setSingleShot(true);
        m_later.setInterval(0);
        connect(&m_later, &QTimer::timeout, this, &Window::refresh);
        connect(w, SIGNAL(urlChanged(QUrl)), this, SLOT(moved(QUrl)));
        connect(w, &QWidget::windowTitleChanged, this, [this] { m_later.start(); });
        m_pages = w->findChild<QTabWidget *>("tabWidget");
        pane();
        dress();
        if (m_pages)
            if (KUrlNavigator *address = navigator()) m_url = address->locationUrl();
        m_later.start();
    }

    void dress() // also after KDE has made the toolbars again
    {
        auto *main = m_window->findChild<QToolBar *>("mainToolBar");
        if (!main) return;
        if (m_pages && !m_tabs) tabs();
        if (m_tabs) {
            m_window->insertToolBar(main, m_tabRow);
            if (!m_window->toolBarBreak(main)) m_window->insertToolBarBreak(main);
            m_tabRow->show();
        }
        if (m_window->findChild<QToolBar *>("commandBar") && !main->findChild<QLineEdit *>("mudaSearch")) search(main); // only in our layout
        for (QToolBar *bar : m_window->findChildren<QToolBar *>())
            for (QAction *a : bar->actions()) rename(a);
    }

    QTabWidget *pages() const { return m_pages; }

public Q_SLOTS:
    void moved(const QUrl &url)
    {
        m_url = url;
        m_later.start();
    }

private:
    void go(const QUrl &url) { QMetaObject::invokeMethod(m_window, "changeUrl", Q_ARG(QUrl, url)); }

    QWidget *activeView() const // the DolphinViewContainer of the open tab
    {
        QWidget *page = m_pages ? m_pages->currentWidget() : nullptr;
        if (!page) return nullptr;
        for (QWidget *w : page->findChildren<QWidget *>())
            if (w->inherits("DolphinViewContainer") && !w->isHidden()) return w;
        return nullptr;
    }

    KUrlNavigator *navigator() const
    {
        KUrlNavigator *any = nullptr;
        for (KUrlNavigator *n : m_window->findChildren<KUrlNavigator *>()) {
            if (n->isVisible()) return n;
            if (!any || n->locationUrl().isValid()) any = n;
        }
        return any;
    }

    void address(bool home) // "> Home" in place of KDE's "recentlyused: > Recent Files"
    {
        KUrlNavigator *bar = navigator();
        if (!bar) return;
        if (!bar->isPlacesSelectorVisible()) bar->setPlacesSelectorVisible(true); // the picture in front of the path
        if (!bar->property("muda").toBool()) {
            bar->setProperty("muda", true);
            connect(bar, &KUrlNavigator::editableStateChanged, &m_later, qOverload<>(&QTimer::start));
        }
        auto *cover = bar->findChild<QLabel *>("mudaAddress");
        if (!home || bar->isUrlEditable()) {
            if (cover) cover->hide();
            return;
        }
        if (!cover) {
            cover = new QLabel("›    " + name("home"), bar);
            cover->setIndent(34);
            auto *picture = new QLabel(cover);
            picture->setPixmap(QIcon::fromTheme("user-home").pixmap(QSize(16, 16), bar->devicePixelRatio()));
            picture->setGeometry(8, 0, 16, 28);
            cover->setObjectName("mudaAddress");
            cover->setAttribute(Qt::WA_TransparentForMouseEvents);
            bar->installEventFilter(this);
        }
        const QColor b = bar->palette().color(QPalette::Button); // the field: 14 % grey on the toolbar, as in the qss
        const auto mix = [](int c) { return c + (128 - c) * 14 / 100; };
        const QString look = QStringLiteral("background: rgb(%1, %2, %3);").arg(mix(b.red())).arg(mix(b.green())).arg(mix(b.blue()));
        if (cover->styleSheet() != look) cover->setStyleSheet(look);
        cover->setGeometry(bar->rect().adjusted(2, 2, -2, -2));
        cover->show();
        cover->raise();
    }

    void tabs()
    {
        m_tabRow = new QToolBar(m_window);
        m_tabRow->setObjectName("mudaTabs");
        m_tabRow->setMovable(false);
        m_tabRow->toggleViewAction()->setVisible(false);
        m_tabs = new QTabBar(m_tabRow);
        m_tabs->setObjectName("mudaTabBar");
        m_tabs->setDrawBase(false);
        m_tabs->setExpanding(false);
        m_tabs->setTabsClosable(true);
        m_tabs->setMovable(true);
        m_tabs->setElideMode(Qt::ElideRight);
        m_tabs->setIconSize({16, 16});
        m_tabs->setFocusPolicy(Qt::NoFocus);
        m_tabRow->addWidget(m_tabs);
        auto *plus = new QToolButton(m_tabRow);
        plus->setIcon(QIcon::fromTheme("list-add"));
        plus->setToolTip(name("newtab"));
        connect(plus, &QToolButton::clicked, this, [this] { QMetaObject::invokeMethod(m_window, "openNewTabAndActivate", Q_ARG(QUrl, homePage)); });
        m_tabRow->addWidget(plus);

        QTabBar *real = m_pages->tabBar();
        real->setAutoHide(false);
        real->hide();
        real->installEventFilter(this);
        connect(m_tabs, &QTabBar::currentChanged, this, [this](int i) { if (!m_syncing) m_pages->setCurrentIndex(i); });
        connect(m_tabs, &QTabBar::tabMoved, this, [this, real](int from, int to) { if (!m_syncing) real->moveTab(from, to); });
        connect(m_tabs, &QTabBar::tabCloseRequested, this, [real](int i) { Q_EMIT real->tabCloseRequested(i); });
        connect(m_pages, &QTabWidget::currentChanged, this, [this] { m_later.start(); });
        connect(real, &QTabBar::tabMoved, this, [this] { m_later.start(); });
        connect(m_pages, SIGNAL(tabCountChanged(int)), &m_later, SLOT(start()));
    }

    void search(QToolBar *main)
    {
        auto *box = new QLineEdit(main);
        box->setObjectName("mudaSearch");
        box->setClearButtonEnabled(true);
        box->setFixedSize(230, 32);
        box->addAction(icon("muda-files-search", "search"), QLineEdit::TrailingPosition);
        QAction *button = nullptr;
        for (QAction *a : main->actions())
            if (a->objectName() == "toggle_search") button = a;
        main->insertWidget(button, box);
        m_toggle = button;
        if (button) main->removeAction(button);
        connect(box, &QLineEdit::returnPressed, this, [this, box] { find(box->text()); });
        connect(box, &QLineEdit::textChanged, this, [this](const QString &t) { if (t.isEmpty() && !m_syncing) find(t); });
        m_box = box;
    }

    void find(const QString &words)
    {
        if (m_toggle && m_toggle->isChecked() == words.isEmpty()) m_toggle->trigger();
        QWidget *view = activeView();
        if (words.isEmpty() || !view) return;
        for (QWidget *bar : view->findChildren<QWidget *>()) {
            if (!bar->inherits("Search::Bar")) continue;
            if (auto *line = bar->findChild<QLineEdit *>()) {
                line->setText(words);
                Q_EMIT line->textEdited(words);
                Q_EMIT line->returnPressed();
                line->hide(); // the words stand in our box already
                m_hidden = line;
            }
            return;
        }
    }

    void pane()
    {
        auto *dock = m_window->findChild<QDockWidget *>("placesDock");
        m_places = dock ? qobject_cast<QListView *>(dock->widget()) : nullptr;
        if (!m_places) return;
        auto *scroll = new QScrollArea(dock);
        scroll->setObjectName("mudaPane");
        scroll->setWidgetResizable(true);
        scroll->setFrameShape(QFrame::NoFrame);
        scroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        auto *column = new QWidget;
        column->setObjectName("mudaPaneColumn");
        auto *rows = new QVBoxLayout(column);
        rows->setContentsMargins(4, 6, 4, 6);
        rows->setSpacing(4);
        m_home = new QPushButton(QIcon::fromTheme("user-home"), "  " + name("home"));
        m_home->setObjectName("mudaHome");
        m_home->setCheckable(true);
        m_home->setFlat(true);
        m_home->setIconSize({16, 16});
        connect(m_home, &QPushButton::clicked, this, [this] { go(homePage); m_home->setChecked(true); });
        rows->addWidget(m_home);
        rows->addWidget(line());
        m_clip = new QWidget;
        rows->addWidget(m_clip);
        m_line = line();
        rows->addWidget(m_line);
        m_tree = new FolderTree(column);
        connect(m_tree, &FolderTree::chosen, this, &Window::go);
        rows->addWidget(m_tree);
        rows->addStretch();
        scroll->setWidget(column);
        dock->setWidget(scroll);
        m_places->setParent(m_clip);
        m_places->setVerticalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        m_places->show();
        m_clip->installEventFilter(this);
        m_places->viewport()->installEventFilter(this);
        const auto again = [this] { m_later.start(); QTimer::singleShot(500, this, &Window::refresh); }; // KDE lets new places grow
        connect(m_places->model(), &QAbstractItemModel::rowsInserted, this, again);
        connect(m_places->model(), &QAbstractItemModel::rowsRemoved, this, again);
        connect(m_places->model(), &QAbstractItemModel::dataChanged, this, again);
        connect(m_places->model(), &QAbstractItemModel::modelReset, this, again);
        again();
    }

    static QWidget *line()
    {
        auto *l = new QWidget;
        l->setObjectName("mudaLine");
        l->setAttribute(Qt::WA_StyledBackground);
        l->setFixedHeight(1);
        return l;
    }

    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() == QEvent::Resize) o == m_clip ? places() : m_later.start();
        if (e->type() == QEvent::Paint && m_places && o == m_places->viewport()) { // KDE shows hidden rows again now and then
            for (int i = 0; i < m_places->model()->rowCount(); ++i)
                if (!m_places->isRowHidden(i) && shownElsewhere(i)) m_later.start();
        }
        if (e->type() == QEvent::Show && m_pages && o == m_pages->tabBar()) QTimer::singleShot(0, m_pages->tabBar(), &QWidget::hide);
        return false;
    }

    bool shownElsewhere(int row) const // the user's folder and the root are under This PC
    {
        const QUrl url = m_places->model()->index(row, 0).data(KFilePlacesModel::UrlRole).toUrl();
        return url.isLocalFile() && (url.path() == "/" || url.matches(QUrl::fromLocalFile(QDir::homePath()), QUrl::StripTrailingSlash));
    }

    void places() // all rows, without the heading "Places" and without what Home and This PC show already
    {
        int first = -1, last = -1;
        for (int i = 0; i < m_places->model()->rowCount(); ++i) {
            if (shownElsewhere(i)) m_places->setRowHidden(i, true);
            if (m_places->isRowHidden(i)) continue;
            if (first < 0) first = i;
            last = i;
        }
        m_line->setVisible(last >= 0);
        if (last < 0) return m_clip->setFixedHeight(0);
        const auto rect = [this](int row) { return m_places->visualRect(m_places->model()->index(row, 0)); };
        int head = 0;
        if (last > first) head = qMax(0, rect(first).height() - rect(first + 1).height());
        const int bottom = rect(last).bottom() + 2;
        m_places->setGeometry(0, -head, m_clip->width(), bottom);
        m_clip->setFixedHeight(qMax(0, bottom - head));
    }

    void refresh()
    {
        const bool home = m_url.scheme() == homePage.scheme();
        if (m_tabs) {
            m_syncing = true;
            QTabBar *real = m_pages->tabBar();
            while (m_tabs->count() > real->count()) m_tabs->removeTab(m_tabs->count() - 1);
            while (m_tabs->count() < real->count()) m_tabs->addTab({});
            if (real->currentIndex() >= 0 && m_url.isValid()) real->setTabToolTip(real->currentIndex(), m_url.toDisplayString(QUrl::PreferLocalFile)); // Dolphin leaves out the first
            for (int i = 0; i < real->count(); ++i) {
                const QUrl url = i == real->currentIndex() ? m_url : QUrl::fromUserInput(real->tabToolTip(i));
                const bool isHome = url.scheme() == homePage.scheme();
                m_tabs->setTabText(i, isHome ? name("home") : real->tabText(i));
                m_tabs->setTabToolTip(i, isHome ? name("home") : url.toDisplayString(QUrl::PreferLocalFile));
                m_tabs->setTabIcon(i, QIcon::fromTheme(isHome ? QStringLiteral("user-home") : KIO::iconNameForUrl(url)));
            }
            m_tabs->setCurrentIndex(real->currentIndex());
            m_syncing = false;
        }
        if (m_places) {
            places();
            const QString dir = m_url.isLocalFile() ? m_url.adjusted(QUrl::StripTrailingSlash).toLocalFile() : QString();
            bool isPlace = false;
            for (int i = 0; i < m_places->model()->rowCount(); ++i)
                isPlace |= !m_places->isRowHidden(i)
                    && m_places->model()->index(i, 0).data(KFilePlacesModel::UrlRole).toUrl().matches(m_url, QUrl::StripTrailingSlash);
            if (!isPlace) m_places->clearSelection();
            m_tree->mark(isPlace || !m_url.isLocalFile() ? QString() : dir.isEmpty() ? QStringLiteral("/") : dir);
            m_home->setChecked(home);
        }
        if (m_hidden && !m_url.scheme().contains("search")) { // Ctrl+F needs it
            m_hidden->show();
            m_hidden = nullptr;
        }
        if (m_box && !m_url.scheme().contains("search")) {
            m_syncing = true;
            if (!m_box->hasFocus()) m_box->clear();
            m_syncing = false;
            m_box->setPlaceholderText(name("search").arg(home ? name("home") : m_pages ? m_pages->tabBar()->tabText(m_pages->currentIndex()).remove('&') : m_url.fileName()));
        }
        address(home);
        if (QWidget *view = activeView()) {
            auto *quick = view->findChild<QuickAccess *>(Qt::FindDirectChildrenOnly);
            if (home && !quick) {
                QHash<QString, QString> shown; // the names Places has, except of the user's own folder
                for (int i = 0; m_places && i < m_places->model()->rowCount(); ++i) {
                    const QModelIndex place = m_places->model()->index(i, 0);
                    shown.insert(place.data(KFilePlacesModel::UrlRole).toUrl().adjusted(QUrl::StripTrailingSlash).toLocalFile(), place.data().toString());
                }
                shown.remove(QDir::homePath());
                quick = new QuickAccess(view, shown);
                connect(quick, &QuickAccess::chosen, this, &Window::go);
            }
            if (quick) quick->setShown(home);
        }
    }

    QMainWindow *m_window;
    QTabWidget *m_pages = nullptr;
    QToolBar *m_tabRow = nullptr;
    QTabBar *m_tabs = nullptr;
    QPointer<QLineEdit> m_box;
    QPointer<QLineEdit> m_hidden;
    QPointer<QAction> m_toggle; // KDE's search button, out of the toolbar
    QListView *m_places = nullptr;
    QWidget *m_clip = nullptr;
    QWidget *m_line = nullptr;
    QPushButton *m_home = nullptr;
    FolderTree *m_tree = nullptr;
    QTimer m_later;
    QUrl m_url;
    bool m_syncing = false;
};

// --- Right click ---

void dressMenu(QMenu *menu)
{
    QMainWindow *window = qobject_cast<QMainWindow *>(menu->parentWidget() ? menu->parentWidget()->window() : nullptr);
    if (!window) window = qobject_cast<QMainWindow *>(QApplication::activeWindow());
    QHash<QString, QAction *> found;
    for (QAction *a : menu->actions())
        found.insert(a->inherits("DolphinRemoveAction") ? QStringLiteral("remove") : a->objectName(), a);
    for (QAction *a : menu->actions()) rename(a);
    static const QStringList strangers{"open_in_split_view", "duplicate", "tag", "activities", "preferences-desktop-activities"}; // Explorer has none of them; Ctrl+D stays
    for (QAction *a : menu->actions())
        if (strangers.contains(a->objectName()) || (a->menu() && strangers.contains(a->icon().name()))) menu->removeAction(a);
    if (!found.contains("renamefile")) return; // on the ground of a folder

    auto *row = new QWidget(menu);
    auto *line = new QHBoxLayout(row);
    line->setContentsMargins(8, 4, 8, 4);
    line->setSpacing(4);
    const QList<QList<const char *>> buttons{{"edit_cut", "muda-files-cut", "edit-cut"}, {"edit_copy", "muda-files-copy", "edit-copy"},
                                             {"edit_paste", "muda-files-paste", "edit-paste"}, {"renamefile", "muda-files-rename", "edit-rename"},
                                             {"remove", "muda-files-delete", "edit-delete"}, {"movetotrash", "muda-files-delete", "edit-delete"}};
    for (const auto &b : buttons) {
        QPointer<QAction> action = found.value(b[0]);
        if (!action) continue;
        auto *button = new QToolButton(row);
        button->setAutoRaise(true);
        button->setIcon(icon(b[1], b[2]));
        button->setIconSize({16, 16});
        button->setFixedSize(36, 32);
        button->setEnabled(action->isEnabled());
        button->setToolTip(action->text().remove('&'));
        QObject::connect(button, &QToolButton::clicked, menu, [menu, action] {
            menu->close(); // first, as a menu does; the menu itself lives until this returns
            if (action) action->trigger();
        });
        line->addWidget(button);
        menu->removeAction(action);
    }
    line->addStretch();
    QAction *top = menu->actions().value(0);
    auto *pictures = new QWidgetAction(menu);
    pictures->setDefaultWidget(row);
    menu->insertAction(top, pictures);
    menu->insertSeparator(top);

    if (QPointer<QWidget> files = window ? window->focusWidget() : nullptr; files && files->inherits("KItemListContainer")) {
        auto *open = new QAction(QIcon::fromTheme("document-open"), name("open"), menu);
        QObject::connect(open, &QAction::triggered, files, [files] {
            QTimer::singleShot(0, files, [files] {
                QKeyEvent press(QEvent::KeyPress, Qt::Key_Return, Qt::NoModifier), release(QEvent::KeyRelease, Qt::Key_Return, Qt::NoModifier);
                QApplication::sendEvent(files, &press);
                QApplication::sendEvent(files, &release);
            });
        });
        menu->insertAction(top, open);
    }
}

// --- The style ---

// Files of this computer open the Properties window of modules/twins instead of KDE's. The
// command is there only when that module is; the wastebasket and remote files stay with KDE.
void ownProperties(KPropertiesDialog *dialog)
{
    const QString command = QStandardPaths::findExecutable(QStringLiteral("muda-properties"));
    QStringList paths;
    for (const KFileItem &item : dialog->items()) {
        const QUrl url = item.mostLocalUrl();
        if (!url.isLocalFile() || item.url().scheme() == "trash") return;
        paths << url.toLocalFile();
    }
    if (command.isEmpty() || paths.isEmpty() || !QProcess::startDetached(command, paths)) return;
    dialog->setAttribute(Qt::WA_DontShowOnScreen);
    QTimer::singleShot(0, dialog, &QDialog::reject);
}

class Style : public QProxyStyle
{
    Q_OBJECT
public:
    Style() : QProxyStyle(QStringLiteral("breeze")) {}

    using QProxyStyle::polish;
    void polish(QPalette &p) override
    {
        QProxyStyle::polish(p);
        for (auto group : {QPalette::Active, QPalette::Inactive}) { // Explorer marks in grey; blue stays in the frames of KDE
            const QColor base = p.color(group, QPalette::Base), text = p.color(group, QPalette::Text);
            const qreal k = base.lightnessF() < 0.5 ? 0.14 : 0.12;
            p.setColor(group, QPalette::Highlight, QColor::fromRgbF(base.redF() + (text.redF() - base.redF()) * k, base.greenF() + (text.greenF() - base.greenF()) * k,
                                                                   base.blueF() + (text.blueF() - base.blueF()) * k));
            p.setColor(group, QPalette::HighlightedText, text);
        }
    }
    void polish(QApplication *app) override
    {
        QProxyStyle::polish(app);
        app->installEventFilter(this);
        // Programs started from Dolphin do not need our folder
        QByteArrayList dirs = qgetenv("QT_PLUGIN_PATH").split(':');
        dirs.removeIf([](const QByteArray &d) { return d.isEmpty() || d.endsWith("/files/current/qt"); });
        if (dirs.isEmpty()) qunsetenv("QT_PLUGIN_PATH");
        else qputenv("QT_PLUGIN_PATH", dirs.join(':'));
    }

    void drawPrimitive(PrimitiveElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        if (e == PE_PanelItemViewItem) {
            const bool selected = o->state & State_Selected, hover = o->state & State_MouseOver && o->state & State_Enabled;
            if (!selected && !hover) return;
            const bool files = inFiles(w);
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(Qt::NoPen);
            p->setBrush(veil(o->palette, selected ? (hover ? 0.18 : 0.13) : 0.07));
            p->drawRoundedRect(o->rect, files ? 2 : 4, files ? 2 : 4);
            p->restore();
            return;
        }
        if (e == PE_FrameFocusRect && !w) return;
        if (e == PE_IndicatorBranch && qobject_cast<const FolderTree *>(w)) { // only the arrow, no lines
            if (!(o->state & State_Children)) return;
            const QPointF c = QRectF(o->rect).center();
            const bool open = o->state & State_Open;
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(QPen(veil(o->palette, 0.75), 1.2));
            p->drawPolyline(open ? QPolygonF{c + QPointF(-4, -2), c + QPointF(0, 2), c + QPointF(4, -2)}
                                 : QPolygonF{c + QPointF(-2, -4), c + QPointF(2, 0), c + QPointF(-2, 4)});
            p->restore();
            return;
        }
        if (e == PE_FrameFocusRect && inFiles(w)) {
            if (!usedKeys) return;
            p->save();
            p->setPen(veil(o->palette, 0.6));
            p->drawRect(o->rect.adjusted(0, 0, -1, -1));
            p->restore();
            return;
        }
        QProxyStyle::drawPrimitive(e, o, p, w);
    }

    void drawControl(ControlElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        const auto *h = qstyleoption_cast<const QStyleOptionHeader *>(o);
        if (e != CE_Header || !h || !inFiles(w))
            return QProxyStyle::drawControl(e, o, p, w);
        const QRect r = h->rect;
        p->save();
        p->fillRect(r, w->palette().color(QPalette::Base));
        if (!h->text.isEmpty()) {
            if (h->state & (State_MouseOver | State_Sunken)) p->fillRect(r, veil(w->palette(), 0.07));
            p->fillRect(QRect(r.right(), r.top(), 1, r.height()), veil(w->palette(), 0.25));
            static const QString theirs = i18ndc("dolphin", "@label", "Modified");
            const QString text = language() >= 0 && h->text == theirs ? ::name(QStringLiteral("modified")) : h->text;
            p->setPen(veil(w->palette(), 0.85));
            const QRect inner = r.adjusted(8, 0, -6, 0);
            p->drawText(inner, Qt::AlignLeft | Qt::AlignVCenter, p->fontMetrics().elidedText(text, Qt::ElideRight, inner.width()));
            if (h->sortIndicator != QStyleOptionHeader::None) { // a small arrow above the name
                const bool up = h->sortIndicator == QStyleOptionHeader::SortDown;
                const QPointF c(r.center().x() + 0.5, r.top() + 4.5);
                p->setRenderHint(QPainter::Antialiasing);
                p->drawPolyline(QPolygonF{c + QPointF(-4, up ? 2 : -2), c + QPointF(0, up ? -2 : 2), c + QPointF(4, up ? 2 : -2)});
            }
        }
        p->restore();
    }

    QSize sizeFromContents(ContentsType t, const QStyleOption *o, const QSize &s, const QWidget *w) const override
    {
        QSize size = QProxyStyle::sizeFromContents(t, o, s, w);
        const auto *item = qstyleoption_cast<const QStyleOptionMenuItem *>(o);
        if (t == CT_MenuItem && item && item->menuItemType != QStyleOptionMenuItem::Separator) size.setHeight(qMax(size.height(), 32));
        if (t == CT_HeaderSection && !w) size.setHeight(28);
        return size;
    }

protected:
    bool eventFilter(QObject *o, QEvent *e) override
    {
        switch (e->type()) {
        case QEvent::KeyPress: {
            const int key = static_cast<QKeyEvent *>(e)->key();
            if (key == Qt::Key_Tab || (key >= Qt::Key_Home && key <= Qt::Key_PageDown)) usedKeys = true;
            break;
        }
        case QEvent::MouseButtonPress:
            usedKeys = false;
            break;
        case QEvent::Show:
            if (auto *dialog = qobject_cast<KPropertiesDialog *>(o)) ownProperties(dialog);
            else if (o->inherits("DolphinMainWindow") && !o->findChild<Window *>(Qt::FindDirectChildrenOnly)) new Window(static_cast<QMainWindow *>(o));
            else if (o->objectName() == "mainToolBar" && o->parent())
                if (auto *window = o->parent()->findChild<Window *>(Qt::FindDirectChildrenOnly)) QTimer::singleShot(0, window, &Window::dress);
            break;
        case QEvent::ActionAdded:
            if (o->inherits("DolphinContextMenu") && !o->property("mudaMenu").toBool()) {
                o->setProperty("mudaMenu", true);
                auto *menu = static_cast<QMenu *>(o);
                connect(menu, &QMenu::aboutToShow, menu, [menu] { dressMenu(menu); }, Qt::SingleShotConnection);
            }
            break;
        default:
            break;
        }
        return QProxyStyle::eventFilter(o, e);
    }
};

class Plugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "explorer.json")
public:
    QStyle *create(const QString &key) override { return key.compare("muda-explorer", Qt::CaseInsensitive) ? nullptr : new Style; }
};

} // namespace

#include "explorer.moc"
