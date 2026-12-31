// SPDX-License-Identifier: GPL-3.0-or-later
// Explorer look for Dolphin: see README.md
#include <KActionCollection>
#include <KColorScheme>
#include <KConfigGroup>
#include <KFilePlacesModel>
#include <KIO/FileSystemFreeSpaceJob>
#include <KIO/Global>
#include <KLocalizedString>
#include <KPropertiesDialog>
#include <KSharedConfig>
#include <KUrlNavigator>
#include <KXMLGUIFactory>
#include <KXmlGuiWindow>
#include <QtWidgets>

namespace {

// Windows: all of Explorer. Nothing: our layout, names and This PC. Plain: names and This PC in the user's own Dolphin
enum class Look { Windows, Nothing, Plain };
Look look = Look::Windows;

const QUrl homePage(QStringLiteral("recentlyused:/files"));
const QUrl pcPage(QStringLiteral("recentlyused:/locations")); // an address that Dolphin can open; the page covers its list

bool isPc(const QUrl &url) { return url.scheme() == pcPage.scheme() && url.path().startsWith(pcPage.path()); }
bool isHome(const QUrl &url) { return look == Look::Windows && url.scheme() == homePage.scheme() && !isPc(url); }
bool isRoot(const QUrl &url) { return url.isLocalFile() && url.path() == "/"; }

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
        {"disk", {"Local Disk (C:)", "Disco Local (C:)", "Disco Local (C:)", "Disco local (C:)"}},
        {"system", {"System", "Sistema", "Sistema", "Sistema"}},
        {"folders", {"Folders", "Pastas", "Pastas", "Carpetas"}},
        {"drives", {"Devices and drives", "Dispositivos e unidades", "Dispositivos e unidades", "Dispositivos y unidades"}},
        {"network", {"Network locations", "Localizações de rede", "Locais de rede", "Ubicaciones de red"}},
        {"free", {"%1 free of %2", "%1 livres de %2", "%1 livres de %2", "%1 disponibles de %2"}},
        {"openwith", {"Open with", "Abrir com", "Abrir com", "Abrir con"}},
        {"share", {"Share", "Partilhar", "Compartilhar", "Compartir"}},
        {"tools", {"File tools", "Ferramentas de ficheiros", "Ferramentas de arquivos", "Herramientas de archivos"}},
        {"refresh", {"Refresh", "Atualizar", "Atualizar", "Actualizar"}},
        {"more", {"Show more options", "Mostrar mais opções", "Mostrar mais opções", "Mostrar más opciones"}},
        {"eject", {"Eject", "Ejetar", "Ejetar", "Expulsar"}},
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

QString rootName() { return name(look == Look::Windows ? "disk" : "system"); }

// The label of a disk is often the name of the system on it: no window shows that. The disk keeps its label
QString neutral(const QString &label)
{
    static const QStringList real = [] {
        QStringList out{QSysInfo::prettyProductName(), QSysInfo::productType(), QSysInfo::machineHostName()};
        QSettings os(QStringLiteral("/etc/os-release"), QSettings::IniFormat);
        out << os.value("NAME").toString() << os.value("ID").toString();
        out.removeIf([](const QString &s) { return s.size() < 3; });
        return out;
    }();
    for (const QString &r : real)
        if (label.contains(r, Qt::CaseInsensitive)) return look == Look::Windows ? name("disk").section(" (", 0, 0) : name("system");
    return label;
}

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

// --- This PC: folders, drives with their free space, places in the network ---

class Tile : public QAbstractButton // one click selects, two open
{
    Q_OBJECT
public:
    Tile(const QIcon &icon, const QString &text, QWidget *parent) : QAbstractButton(parent)
    {
        setIcon(icon);
        setText(text);
        setCheckable(true);
        setAutoExclusive(true);
        setFocusPolicy(Qt::StrongFocus);
        setAttribute(Qt::WA_Hover);
        setContextMenuPolicy(Qt::CustomContextMenu);
        connect(this, &QWidget::customContextMenuRequested, this, [this] { setChecked(true); });
    }
    void setSpace(qulonglong size, qulonglong free)
    {
        m_size = size;
        m_free = free;
        update();
    }
Q_SIGNALS:
    void opened();

protected:
    void mouseDoubleClickEvent(QMouseEvent *e) override { if (e->button() == Qt::LeftButton) Q_EMIT opened(); }
    void keyPressEvent(QKeyEvent *e) override
    {
        if (e->key() == Qt::Key_Return || e->key() == Qt::Key_Enter) Q_EMIT opened();
        else QAbstractButton::keyPressEvent(e);
    }
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        const qreal strength = isChecked() ? (underMouse() ? 0.18 : 0.13) : underMouse() ? 0.07 : 0;
        p.setBrush(veil(palette(), strength));
        p.drawRoundedRect(rect(), 4, 4);
        icon().paint(&p, QRect(8, (height() - 48) / 2, 48, 48));
        const int left = 64, wide = width() - left - 10, line = fontMetrics().height();
        const int rows = m_size ? line * 2 + 20 : line;
        int y = (height() - rows) / 2;
        const auto write = [&](const QString &text, qreal strength) {
            p.setPen(veil(palette(), strength));
            p.drawText(QRect(left, y, wide, line), Qt::AlignLeft | Qt::AlignVCenter, fontMetrics().elidedText(text, Qt::ElideRight, wide));
            y += line;
        };
        write(text(), 1);
        if (!m_size) return;
        const double used = 1 - double(m_free) / m_size;
        const bool full = used > 0.9;
        const QColor bar = look == Look::Windows ? QColor(full ? "#da2626" : "#26a0da")
            : look == Look::Nothing              ? (full ? QColor("#d71921") : palette().color(QPalette::Text))
                                                 : (full ? KColorScheme(QPalette::Active).foreground(KColorScheme::NegativeText).color() : palette().color(QPalette::Highlight));
        const QRectF track(left, y + 3, wide, 14);
        QPainterPath shape;
        shape.addRoundedRect(track, 2, 2);
        p.setPen(Qt::NoPen);
        p.fillPath(shape, veil(palette(), 0.14));
        p.setClipPath(shape);
        p.fillRect(QRectF(track.x(), track.y(), track.width() * used, track.height()), bar);
        p.setClipping(false);
        y += 20;
        const auto size = [](qulonglong b) { return QLocale::system().formattedDataSize(b, b < (10ULL << 30) ? 2 : 0, QLocale::DataSizeTraditionalFormat); };
        write(name("free").arg(size(m_free), size(m_size)), 0.7);
    }

private:
    qulonglong m_size = 0, m_free = 0;
};

class PcPage : public QScrollArea
{
    Q_OBJECT
public:
    PcPage(QWidget *view, KFilePlacesModel *model, const QHash<QString, QString> &shown) : QScrollArea(view), m_view(view), m_model(model), m_shown(shown)
    {
        setObjectName("mudaPc");
        setFrameShape(QFrame::NoFrame);
        setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        setWidgetResizable(true);
        m_ground = new QWidget;
        m_ground->setAutoFillBackground(true);
        m_ground->setBackgroundRole(QPalette::Base);
        setWidget(m_ground);
        setContextMenuPolicy(Qt::PreventContextMenu); // else that of the toolbars opens
        m_ground->setContextMenuPolicy(Qt::PreventContextMenu);
        m_soon.setSingleShot(true);
        m_soon.setInterval(100);
        connect(&m_soon, &QTimer::timeout, this, [this] { if (isVisible()) fill(); });
        const auto again = qOverload<>(&QTimer::start);
        connect(model, &QAbstractItemModel::rowsInserted, &m_soon, again);
        connect(model, &QAbstractItemModel::rowsRemoved, &m_soon, again);
        connect(model, &QAbstractItemModel::dataChanged, &m_soon, again);
        connect(model, &QAbstractItemModel::modelReset, &m_soon, again);
        connect(model, &KFilePlacesModel::setupDone, this, [this](const QModelIndex &i, bool good) {
            if (good && i == m_wanted) Q_EMIT chosen(m_model->url(i));
            m_wanted = QPersistentModelIndex();
        });
        view->installEventFilter(this);
    }

    void setShown(bool on)
    {
        if (on == !isHidden() && on == m_filled) return;
        m_filled = on;
        setGeometry(m_view->rect());
        setVisible(on);
        if (!on) return;
        raise();
        fill();
        setFocus();
    }

Q_SIGNALS:
    void chosen(const QUrl &url);
    void beside(const QUrl &url); // in a new tab

protected:
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (o == m_view && e->type() == QEvent::Resize) setGeometry(m_view->rect());
        return QScrollArea::eventFilter(o, e);
    }
    void resizeEvent(QResizeEvent *e) override
    {
        QScrollArea::resizeEvent(e);
        place();
    }

private:
    struct Group {
        QString key;
        QToolButton *head;
        QList<Tile *> tiles;
    };

    void fill()
    {
        for (const Group &g : std::as_const(m_groups)) {
            g.head->deleteLater();
            for (Tile *t : g.tiles) {
                t->hide();
                t->deleteLater();
            }
        }
        m_groups.clear();
        group("folders");
        for (auto place : {QStandardPaths::DesktopLocation, QStandardPaths::DocumentsLocation, QStandardPaths::DownloadLocation,
                           QStandardPaths::MusicLocation, QStandardPaths::PicturesLocation, QStandardPaths::MoviesLocation}) {
            const QString dir = QStandardPaths::writableLocation(place);
            if (!QFileInfo(dir).isDir() || dir == QDir::homePath()) continue;
            const QUrl url = QUrl::fromLocalFile(dir);
            add(QIcon::fromTheme(KIO::iconNameForUrl(url)), m_shown.value(dir, QDir(dir).dirName()), url, {}, false);
        }
        group("drives");
        const QUrl root = QUrl::fromLocalFile("/");
        add(icon("muda-drive-system", "drive-harddisk"), rootName(), root, {}, true);
        for (int i = 0; i < m_model->rowCount(); ++i) {
            const QModelIndex at = m_model->index(i, 0);
            if (m_model->isDevice(at) && !m_model->isHidden(at) && !isRoot(m_model->url(at)))
                add(at.data(KFilePlacesModel::IconNameRole).toString().isEmpty() ? QIcon::fromTheme(at.data(KFilePlacesModel::FixedDeviceRole).toBool() ? "drive-harddisk" : "drive-removable-media") : m_model->icon(at), neutral(m_model->text(at)), m_model->url(at), at, true);
        }
        for (int i = 0; i < m_model->rowCount(); ++i) {
            const QModelIndex at = m_model->index(i, 0);
            if (!m_model->isDevice(at) && !m_model->isHidden(at) && m_model->url(at).isLocalFile() && at.data(KFilePlacesModel::IconNameRole).toString() == "drive-harddisk")
                add(m_model->icon(at), m_model->text(at), m_model->url(at), at, true);
        }
        group("network");
        for (int i = 0; i < m_model->rowCount(); ++i) {
            const QModelIndex at = m_model->index(i, 0);
            if (!m_model->isDevice(at) && !m_model->isHidden(at) && m_model->groupType(at) == KFilePlacesModel::RemoteType)
                add(m_model->icon(at), m_model->text(at), m_model->url(at), at, false);
        }
        place();
    }

    void group(const char *key)
    {
        auto *head = new QToolButton(m_ground);
        head->setText(" " + name(key));
        head->setToolButtonStyle(Qt::ToolButtonTextBesideIcon);
        head->setAutoRaise(true);
        head->setStyleSheet("QToolButton { border: none; background: transparent; font-weight: 600; }");
        connect(head, &QToolButton::clicked, this, [this, k = QString(key)] {
            if (!m_closed.removeOne(k)) m_closed << k;
            place();
        });
        m_groups << Group{key, head, {}};
    }

    void add(const QIcon &picture, const QString &text, const QUrl &url, const QPersistentModelIndex &at, bool space)
    {
        auto *tile = new Tile(picture, text, m_ground);
        const auto open = [this, url, at] {
            if (at.isValid() && m_model->setupNeeded(at)) {
                m_wanted = at;
                m_model->requestSetup(at); // asks for a password by itself
            } else {
                Q_EMIT chosen(at.isValid() ? m_model->url(at) : url);
            }
        };
        connect(tile, &Tile::opened, this, open);
        connect(tile, &QWidget::customContextMenuRequested, this, [this, tile, url, at, open](const QPoint &where) {
            auto *menu = new QMenu(this);
            menu->setAttribute(Qt::WA_DeleteOnClose);
            menu->addAction(QIcon::fromTheme("document-open"), name("open"), this, open);
            const bool there = !at.isValid() || !m_model->setupNeeded(at);
            if (there) menu->addAction(icon("tab-new", "tab-new"), name("open_in_new_tab"), this, [this, url] { Q_EMIT beside(url); });
            const bool eject = at.isValid() && m_model->isEjectAllowed(at);
            if (eject || (at.isValid() && m_model->isTeardownAllowed(at) && !at.data(KFilePlacesModel::FixedDeviceRole).toBool()))
                menu->addAction(QIcon::fromTheme("media-eject"), name("eject"), this, [this, at, eject] {
                    if (at.isValid()) eject ? m_model->requestEject(at) : m_model->requestTeardown(at);
                });
            if (there && url.isLocalFile()) {
                menu->addSeparator();
                menu->addAction(QIcon::fromTheme("document-properties"), name("properties"), this, [this, url] {
                    KPropertiesDialog::showDialog(url, window(), false); // ours takes its place, see ownProperties
                });
            }
            menu->popup(tile->mapToGlobal(where));
        });
        if (space && url.isValid() && (!at.isValid() || !m_model->setupNeeded(at))) {
            KIO::FileSystemFreeSpaceJob *job = KIO::fileSystemFreeSpace(url);
            connect(job, &KJob::result, tile, [tile, job] { if (!job->error()) tile->setSpace(job->size(), job->availableSize()); });
        }
        m_groups.last().tiles << tile;
    }

    void place()
    {
        const int width = viewport()->width(), columns = qMax(1, (width - 24) / 270);
        int y = 10;
        for (const Group &g : std::as_const(m_groups)) {
            const bool any = !g.tiles.isEmpty(), open = any && !m_closed.contains(g.key);
            g.head->setVisible(any);
            if (!any) continue;
            g.head->setIcon(QIcon::fromTheme(open ? "arrow-down" : "arrow-right"));
            g.head->setIconSize({12, 12});
            g.head->setGeometry(QRect(QPoint(12, y), g.head->sizeHint()).adjusted(0, 0, 0, 4));
            y += g.head->height() + 6;
            for (int i = 0; i < g.tiles.size(); ++i) {
                g.tiles[i]->setVisible(open);
                g.tiles[i]->setGeometry(16 + i % columns * 270, y + i / columns * 76, 262, 72);
            }
            if (open) y += (g.tiles.size() + columns - 1) / columns * 76 + 8;
        }
        m_ground->setMinimumHeight(y);
    }

    QWidget *m_view, *m_ground;
    KFilePlacesModel *m_model;
    QHash<QString, QString> m_shown;
    QList<Group> m_groups;
    QStringList m_closed;
    QPersistentModelIndex m_wanted;
    QTimer m_soon;
    bool m_filled = false;
};

// The row of the system's disk in KDE's own list of places, under a neutral name
class RootRow : public QStyledItemDelegate
{
public:
    RootRow(QAbstractItemView *view) : QStyledItemDelegate(view), m_view(view) {}
    QSize sizeHint(const QStyleOptionViewItem &o, const QModelIndex &i) const override { return m_view->itemDelegate()->sizeHint(o, i); }
    void paint(QPainter *p, const QStyleOptionViewItem &o, const QModelIndex &i) const override
    {
        const int size = m_view->iconSize().height(), high = qMin(o.rect.height(), qMax(size + 8, o.fontMetrics.height() + 8));
        const QRect row = o.rect.adjusted(0, o.rect.height() - high, 0, 0); // above it can stand the name of the group
        p->save();
        p->setClipRect(o.rect.adjusted(0, 0, 0, -high));
        m_view->itemDelegate()->paint(p, o, i);
        p->restore();
        QStyleOptionViewItem mine = o;
        mine.rect = row;
        m_view->style()->drawPrimitive(QStyle::PE_PanelItemViewItem, &mine, p, m_view);
        const int gap = m_view->style()->pixelMetric(QStyle::PM_FocusFrameHMargin) + 4;
        i.data(Qt::DecorationRole).value<QIcon>().paint(p, QRect(row.x() + gap, row.y() + (high - size) / 2, size, size));
        p->setPen(o.palette.color(o.state & QStyle::State_Selected ? QPalette::HighlightedText : QPalette::Text));
        p->drawText(row.adjusted(gap + size + gap, 0, -gap, 0), Qt::AlignLeft | Qt::AlignVCenter, rootName());
    }

private:
    QAbstractItemView *m_view;
};

// --- Another style ---

// A program cannot change its style while it runs. A window with one tab opens again in the look of the new
// style, same folder, same desktop, and this one goes; what it still copies is finished first (KIO holds the
// program). Windows with several tabs stay: their other folders would be lost.
void openAgain(QMainWindow *window, const QUrl &url)
{
    auto env = QProcessEnvironment::systemEnvironment();
    for (const char *list : {"PATH", "XDG_CONFIG_DIRS", "XDG_DATA_DIRS", "QT_PLUGIN_PATH"}) { // without the old look
        QStringList parts = env.value(list).split(':', Qt::SkipEmptyParts);
        parts.removeIf([](const QString &part) { return part.contains("/muda/files/") || part.endsWith("/muda/qt"); });
        if (parts.isEmpty()) env.remove(list);
        else env.insert(list, parts.join(':'));
    }
    env.remove("MUDA_FILES_UI");
    env.remove("MUDA_FILES_STATE");
    env.remove("LANGUAGE");
    QProcess open;
    open.setProcessEnvironment(env);
    open.setProgram("python3");
    const QString page = isPc(url) || isHome(url) ? "computer" : url.scheme() == "trash" ? "trash" : url.isLocalFile() ? url.toLocalFile() : url.toString();
    open.setArguments({env.value("MUDA_FILES_OPEN"), "--instead-of", QString::number(QCoreApplication::applicationPid()), page});
    if (open.startDetached()) QTimer::singleShot(1500, window, &QWidget::close);
}

// --- The title row ---

const int tabFoot = 4;

void hyprland(const QString &code) { QProcess::startDetached(QStringLiteral("hyprctl"), {QStringLiteral("eval"), code}); }

// From: modules/twins/kit/Frame.qml, fill() and filled
void fillScreen() { hyprland(QStringLiteral("hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))")); }

bool fillsScreen(const QWidget *window) { return window->screen() && window->width() >= window->screen()->geometry().width() - 24; }

void drawGlyph(QPainter *p, const QRect &room, const char *picture, const QColor &ink)
{
    const qreal scale = p->device()->devicePixelRatio();
    QPixmap glyph = QIcon::fromTheme(QLatin1String(picture)).pixmap(QSize(16, 16), scale);
    QPainter tint(&glyph);
    tint.setCompositionMode(QPainter::CompositionMode_SourceIn);
    tint.fillRect(QRect(0, 0, 16, 16), ink);
    tint.end();
    p->drawPixmap(room.x() + (room.width() - 16) / 2, room.y() + (room.height() - 16) / 2, glyph);
}

class Tabs : public QTabBar
{
    Q_OBJECT
public:
    using QTabBar::QTabBar;

    void draw(const QStyleOptionTab *o, QPainter *p) const
    {
        const bool on = o->state & QStyle::State_Selected, over = o->state & QStyle::State_MouseOver;
        const QRectF r = QRectF(o->rect).adjusted(tabFoot, 0, -tabFoot, 0);
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(Qt::NoPen);
        if (on || over) {
            const qreal round = 8, end = r.bottom();
            QPainterPath shape(QPointF(r.left() - tabFoot, end));
            shape.quadTo(r.left(), end, r.left(), end - tabFoot);
            shape.lineTo(r.left(), r.top() + round);
            shape.arcTo(r.left(), r.top(), 2 * round, 2 * round, 180, -90);
            shape.arcTo(r.right() - 2 * round, r.top(), 2 * round, 2 * round, 90, -90);
            shape.lineTo(r.right(), end - tabFoot);
            shape.quadTo(r.right(), end, r.right() + tabFoot, end);
            shape.closeSubpath();
            p->fillPath(shape, on ? palette().color(QPalette::Button) : veil(palette(), 0.06));
        } else if (o->position != QStyleOptionTab::End && o->position != QStyleOptionTab::OnlyOneTab && o->selectedPosition != QStyleOptionTab::NextIsSelected) {
            p->fillRect(QRectF(o->rect.right(), r.top() + 8, 1, r.height() - 16), veil(palette(), 0.2));
        }
        o->icon.paint(p, QRect(int(r.left()) + 9, o->rect.center().y() - 7, 16, 16));
        QFont font = this->font();
        font.setPixelSize(12);
        if (on) font.setWeight(QFont::DemiBold);
        p->setFont(font);
        p->setPen(palette().color(QPalette::WindowText));
        const QRect words(int(r.left()) + 35, o->rect.top(), int(r.width()) - 35 - 38, o->rect.height());
        QString text = o->text;
        text.remove('&');
        if (words.width() > 8) p->drawText(words, Qt::AlignLeft | Qt::AlignVCenter, p->fontMetrics().elidedText(text, Qt::ElideRight, words.width()));
        p->restore();
    }

    static const Tabs *around(const QWidget *w) // the row itself, or the X in it: a style sheet hands on the row in its place
    {
        const auto *row = qobject_cast<const Tabs *>(w);
        return row || !w ? row : qobject_cast<const Tabs *>(w->parentWidget());
    }

    static QRect cross(const QRect &tab) { return QRect(tab.right() + 1 - tabFoot - 38, tab.top() + (tab.height() - 24) / 2, 32, 24); }

protected:
    QSize tabSizeHint(int) const override { return {240 + 2 * tabFoot, 32}; }
    QSize minimumTabSizeHint(int) const override { return {140, 32}; }
};

class Caption : public QAbstractButton
{
    Q_OBJECT
public:
    enum Kind { Minimize, Maximize, Close };
    Caption(Kind kind, QWidget *parent) : QAbstractButton(parent), m_kind(kind)
    {
        setFixedSize(46, 30);
        setFocusPolicy(Qt::NoFocus);
        setAttribute(Qt::WA_Hover);
        connect(this, &QAbstractButton::clicked, this, [this] {
            if (m_kind == Close) window()->close();
            else if (m_kind == Maximize) fillScreen();
            else hyprland(QStringLiteral("require('hyprland.minimize').minimize()"));
        });
    }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        const bool over = underMouse(), closes = m_kind == Close;
        if (over) p.fillRect(rect(), closes ? QColor(isDown() ? 0xb62d1f : 0xc42b1c) : veil(palette(), isDown() ? 0.04 : 0.07));
        static const char *const pictures[] = {"muda-files-minimize", "muda-files-maximize", "muda-files-close"};
        const QColor ink = over && closes ? QColor(Qt::white) : isActiveWindow() ? palette().color(QPalette::WindowText) : veil(palette(), 0.5);
        drawGlyph(&p, rect(), m_kind == Maximize && fillsScreen(window()) ? "muda-files-restore" : pictures[m_kind], ink);
    }

private:
    Kind m_kind;
};

class TitleRow : public QWidget
{
    Q_OBJECT
public:
    TitleRow(Tabs *tabs, QToolButton *plus, bool frame, QWidget *parent) : QWidget(parent), m_frame(frame)
    {
        setProperty("_kde_no_window_grab", true); // Breeze would move it too
        setFixedHeight(40);
        setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
        auto *row = new QHBoxLayout(this);
        row->setContentsMargins(8 - tabFoot, 0, 0, 0);
        row->setSpacing(0);
        tabs->setSizePolicy(QSizePolicy::Preferred, QSizePolicy::Fixed);
        row->addWidget(tabs, 0, Qt::AlignBottom);
        row->addSpacing(2);
        row->addWidget(plus, 0, Qt::AlignBottom);
        row->addSpacing(40);
        row->addStretch(1);
        if (!frame) return;
        for (auto kind : {Caption::Minimize, Caption::Maximize, Caption::Close}) row->addWidget(new Caption(kind, this), 0, Qt::AlignTop);
    }

protected:
    void mousePressEvent(QMouseEvent *e) override
    {
        m_held = e->button() == Qt::LeftButton;
        m_from = e->position().toPoint();
        if (m_frame && e->button() == Qt::RightButton)
            hyprland(QStringLiteral("local w = hl.get_active_window(); if w then require('hyprland.window_menu').open(w.address) end"));
    }
    void mouseMoveEvent(QMouseEvent *e) override
    {
        if (!m_held || (e->position().toPoint() - m_from).manhattanLength() < 4) return;
        m_held = false;
        if (QWindow *handle = window()->windowHandle()) handle->startSystemMove();
    }
    void mouseReleaseEvent(QMouseEvent *) override { m_held = false; }
    void mouseDoubleClickEvent(QMouseEvent *e) override
    {
        m_held = false;
        if (m_frame && e->button() == Qt::LeftButton) fillScreen();
    }
    void changeEvent(QEvent *e) override
    {
        if (e->type() == QEvent::ActivationChange) update();
        QWidget::changeEvent(e);
    }

private:
    bool m_frame, m_held = false;
    QPoint m_from;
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
        connect(w, &QWidget::windowTitleChanged, this, [this] {
            if (!m_naming) m_theirs = m_window->windowTitle();
            title();
            m_later.start();
        });
        m_pages = w->findChild<QTabWidget *>("tabWidget");
        if (look == Look::Windows) {
            pane();
            dress();
        } else if (auto *dock = w->findChild<QDockWidget *>("placesDock")) {
            m_list = qobject_cast<QListView *>(dock->widget());
        }
        if (m_pages) connect(m_pages, &QTabWidget::currentChanged, this, [this] { m_later.start(); });
        if (m_pages)
            if (KUrlNavigator *address = navigator()) m_url = address->locationUrl();
        m_later.start();
        // The file is replaced as a whole, so its folder is watched
        if (!qEnvironmentVariableIsSet("MUDA_FILES_OPEN")) return; // not opened by modules/files/open
        m_style.addPath(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/muda");
        connect(&m_style, &QFileSystemWatcher::directoryChanged, &m_restyle, qOverload<>(&QTimer::start));
        m_restyle.setSingleShot(true);
        m_restyle.setInterval(3000); // the look for the file manager is made in that time
        connect(&m_restyle, &QTimer::timeout, this, &Window::follow);
    }

    void dress() // also after KDE has made the toolbars again
    {
        if (look != Look::Windows) return;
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
        title();
        m_later.start();
    }

private:
    static QString pageName(const QUrl &url) // ours, for the pages and the disk that Dolphin calls otherwise
    {
        return isPc(url) ? name("pc") : isHome(url) ? name("home") : isRoot(url) ? rootName() : QString();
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

    void crumbs() // the first button of the path has the label of the disk
    {
        KUrlNavigator *bar = navigator();
        if (!bar) return;
        for (QAbstractButton *b : bar->findChildren<QAbstractButton *>())
            if (b->inherits("KDEPrivate::KUrlNavigatorButton") && !b->text().isEmpty()) {
                const QString text = b->text();
                const QUrl at = m_model ? m_model->url(m_model->closestItem(m_url)) : QUrl();
                if (isRoot(at) && text == m_model->text(m_model->closestItem(m_url)) && text != rootName()) {
                    b->setText(rootName());
                    b->setMinimumWidth(b->sizeHint().width());
                }
                break;
            }
    }

    KFilePlacesModel *model()
    {
        QListView *list = m_places ? m_places : m_list;
        if (!m_model && list) m_model = qobject_cast<KFilePlacesModel *>(list->model());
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
            connect(page, &PcPage::beside, this, [this](const QUrl &url) { QMetaObject::invokeMethod(m_window, "openNewTabAndActivate", Q_ARG(QUrl, url)); });
        }
        if (page) page->setShown(isPc(m_url));
    }

    void go(const QUrl &url) { QMetaObject::invokeMethod(m_window, "changeUrl", Q_ARG(QUrl, url)); }

    QWidget *activeView() const // the DolphinViewContainer of the open tab
    {
        QWidget *page = m_pages ? m_pages->currentWidget() : nullptr;
        if (!page) return nullptr;
        for (QWidget *w : page->findChildren<QWidget *>())
            if (w->inherits("DolphinViewContainer") && !w->isHidden()) return w;
        return nullptr;
    }

    void follow()
    {
        QFile file(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/muda/profile");
        if (!file.open(QIODevice::ReadOnly)) return;
        const QString style = QString::fromUtf8(file.readAll()).trimmed();
        const bool plain = style.isEmpty() || style == "default" || style == "none";
        if (!plain && style != "windows" && style != "nothing") return; // a style of the user: it may have any look
        if (look == (plain ? Look::Plain : style == "windows" ? Look::Windows : Look::Nothing)) return;
        if (m_pages && m_pages->count() == 1 && m_url.isValid()) openAgain(m_window, m_url);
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

    void address(const QString &page, const QString &picture) // "> Home" in place of KDE's "recentlyused: > Recent Files"
    {
        KUrlNavigator *bar = navigator();
        if (!bar) return;
        if (!bar->isPlacesSelectorVisible()) bar->setPlacesSelectorVisible(true); // the picture in front of the path
        if (!bar->property("muda").toBool()) {
            bar->setProperty("muda", true);
            connect(bar, &KUrlNavigator::editableStateChanged, &m_later, qOverload<>(&QTimer::start));
        }
        auto *cover = bar->findChild<QLabel *>("mudaAddress");
        if (page.isEmpty() || bar->isUrlEditable()) {
            if (cover) cover->hide();
            return;
        }
        if (!cover) {
            cover = new QLabel(bar);
            cover->setIndent(34);
            (new QLabel(cover))->setGeometry(8, 0, 16, 28);
            cover->setObjectName("mudaAddress");
            cover->setAttribute(Qt::WA_TransparentForMouseEvents);
            bar->installEventFilter(this);
        }
        cover->setText("›    " + page);
        cover->findChild<QLabel *>()->setPixmap(QIcon::fromTheme(picture).pixmap(QSize(16, 16), bar->devicePixelRatio()));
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
        m_tabRow->layout()->setContentsMargins(0, 0, 0, 0); // read from the style sheet before it had this name
        m_tabRow->setMovable(false);
        m_tabRow->toggleViewAction()->setVisible(false);
        auto *tabs = new Tabs(m_tabRow);
        m_tabs = tabs;
        m_tabs->setObjectName("mudaTabBar");
        m_tabs->setDrawBase(false);
        m_tabs->setExpanding(false);
        m_tabs->setTabsClosable(true);
        m_tabs->setMovable(true);
        m_tabs->setUsesScrollButtons(true);
        m_tabs->setElideMode(Qt::ElideNone);
        m_tabs->setIconSize({16, 16});
        m_tabs->setFocusPolicy(Qt::NoFocus);
        auto *plus = new QToolButton(m_tabRow);
        plus->setIcon(QIcon::fromTheme("list-add"));
        plus->setToolTip(name("newtab"));
        connect(plus, &QToolButton::clicked, this, [this] { QMetaObject::invokeMethod(m_window, "openNewTabAndActivate", Q_ARG(QUrl, homePage)); });
        // The window says itself that it draws its frame, so no title bar is put above it, with or without our plugin for Hyprland
        const bool frame = qEnvironmentVariableIsSet("HYPRLAND_INSTANCE_SIGNATURE");
        m_tabRow->addWidget(new TitleRow(tabs, plus, frame, m_tabRow));
        if (frame) {
            m_window->overrideWindowFlags(m_window->windowFlags() | Qt::FramelessWindowHint);
            if (QWindow *handle = m_window->windowHandle()) handle->setFlag(Qt::FramelessWindowHint);
        }

        QTabBar *real = m_pages->tabBar();
        real->setAutoHide(false);
        real->hide();
        real->installEventFilter(this);
        connect(m_tabs, &QTabBar::currentChanged, this, [this](int i) { if (!m_syncing) m_pages->setCurrentIndex(i); });
        connect(m_tabs, &QTabBar::tabMoved, this, [this, real](int from, int to) { if (!m_syncing) real->moveTab(from, to); });
        connect(m_tabs, &QTabBar::tabCloseRequested, this, [real](int i) { if (i < real->count()) Q_EMIT real->tabCloseRequested(i); });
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
        static const QUrl homeUrl = QUrl::fromLocalFile(QDir::homePath());
        const QUrl url = m_places->model()->index(row, 0).data(KFilePlacesModel::UrlRole).toUrl();
        return url.isLocalFile() && (url.path() == "/" || url.matches(homeUrl, QUrl::StripTrailingSlash));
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
        const bool home = isHome(m_url), computer = isPc(m_url);
        title();
        model();
        pc();
        if (auto *gui = qobject_cast<KXmlGuiWindow *>(m_window); gui && computer != m_onPc && look != Look::Plain) {
            m_onPc = computer; // nothing there can be cut or renamed
            for (const char *own : {"edit_cut", "edit_copy", "renamefile", "movetotrash"})
                if (QAction *a = gui->actionCollection()->action(QLatin1String(own)); a && (computer || own == QLatin1String("edit_copy"))) a->setEnabled(!computer);
        }
        if (look != Look::Windows) {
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
            address(computer ? name("pc") : QString(), "computer");
            return crumbs();
        }
        if (m_tabs) {
            m_syncing = true;
            QTabBar *real = m_pages->tabBar();
            while (m_tabs->count() > real->count()) m_tabs->removeTab(m_tabs->count() - 1);
            while (m_tabs->count() < real->count()) m_tabs->addTab({});
            if (real->currentIndex() >= 0 && m_url.isValid()) real->setTabToolTip(real->currentIndex(), m_url.toDisplayString(QUrl::PreferLocalFile)); // Dolphin leaves out the first
            for (int i = 0; i < real->count(); ++i) {
                const QUrl url = i == real->currentIndex() ? m_url : QUrl::fromUserInput(real->tabToolTip(i));
                const QString ours = pageName(url);
                m_tabs->setTabText(i, ours.isEmpty() ? real->tabText(i) : ours);
                m_tabs->setTabToolTip(i, ours.isEmpty() ? url.toDisplayString(QUrl::PreferLocalFile) : ours);
                m_tabs->setTabIcon(i, QIcon::fromTheme(url.isEmpty() ? QStringLiteral("folder") : isPc(url) ? QStringLiteral("computer") : isHome(url) ? QStringLiteral("user-home") : isRoot(url) ? QStringLiteral("drive-harddisk") : KIO::iconNameForUrl(url)));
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
            m_tree->mark(isPlace || !m_url.isLocalFile() ? QString() : dir.isEmpty() ? QStringLiteral("/") : dir, computer);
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
            m_box->setPlaceholderText(name("search").arg(!pageName(m_url).isEmpty() ? pageName(m_url) : m_pages ? m_pages->tabBar()->tabText(m_pages->currentIndex()).remove('&') : m_url.fileName()));
        }
        address(computer || home ? pageName(m_url) : QString(), computer ? "computer" : "user-home");
        crumbs();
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
    QTabWidget *m_pages = nullptr;
    QToolBar *m_tabRow = nullptr;
    QTabBar *m_tabs = nullptr;
    QPointer<QLineEdit> m_box;
    QPointer<QLineEdit> m_hidden;
    QPointer<QAction> m_toggle; // KDE's search button, out of the toolbar
    QListView *m_places = nullptr; // in our pane
    QListView *m_list = nullptr; // KDE's own, in the other styles
    QStyledItemDelegate *m_root = nullptr;
    KFilePlacesModel *m_model = nullptr;
    QWidget *m_clip = nullptr;
    QWidget *m_line = nullptr;
    QPushButton *m_home = nullptr;
    FolderTree *m_tree = nullptr;
    QTimer m_later;
    QTimer m_restyle;
    QFileSystemWatcher m_style;
    QString m_theirs; // the title Dolphin gave
    bool m_naming = false;
    QUrl m_url;
    bool m_syncing = false, m_onPc = false;
};

// --- Right click: short as in Windows 11, the rest behind "Show more options" ---

bool isTool(const QAction *a) // an entry of a service menu, such as those of modules/filetools, or a menu of them
{
    if (a->menu()) return !a->menu()->actions().isEmpty() && isTool(a->menu()->actions().constFirst());
    return a->objectName() == "menuaction";
}

QMenu *submenu(QMenu *menu, const char *key, const char *picture)
{
    auto *sub = new QMenu(name(key), menu);
    sub->setIcon(QIcon::fromTheme(QLatin1String(picture)));
    return sub;
}

// The row of pictures with their names below them
QWidgetAction *pictures(QMenu *menu, const QHash<QString, QAction *> &found, QAction *share)
{
    auto *row = new QWidget(menu);
    auto *line = new QHBoxLayout(row);
    line->setContentsMargins(4, 4, 4, 4);
    line->setSpacing(0);
    QFont small = menu->font();
    small.setPixelSize(12);
    const auto add = [&](const char *key, const char *ours, const char *theirs) {
        auto *button = new QToolButton(row);
        button->setObjectName("mudaMenuButton");
        button->setToolButtonStyle(Qt::ToolButtonTextUnderIcon);
        button->setIcon(look == Look::Windows ? icon(ours, theirs) : QIcon::fromTheme(theirs));
        button->setIconSize({16, 16});
        button->setText(name(key));
        button->setFont(small);
        button->setStyleSheet(QStringLiteral("QToolButton { border: none; border-radius: %1px; background: transparent; padding: 4px 0; } QToolButton:hover { background: rgba(128, 128, 128, 20%); } QToolButton::menu-indicator { image: none; }").arg(look == Look::Windows ? 4 : 12));
        button->setFixedSize(qMax(62, QFontMetrics(small).horizontalAdvance(name(key)) + 14), 50);
        line->addWidget(button);
        return button;
    };
    const QList<QList<const char *>> buttons{{"edit_cut", "muda-menu-cut", "edit-cut"}, {"edit_copy", "muda-menu-copy", "edit-copy"},
                                             {"edit_paste", "muda-menu-paste", "edit-paste"}, {"renamefile", "muda-menu-rename", "edit-rename"},
                                             {"movetotrash", "muda-menu-delete", "edit-delete"}};
    for (const auto &b : buttons) {
        if (b[0] == QLatin1String("movetotrash") && share) {
            QToolButton *button = add("share", "muda-menu-share", "document-share");
            button->setMenu(share->menu());
            button->setPopupMode(QToolButton::InstantPopup);
        }
        QPointer<QAction> action = found.value(b[0]);
        if (!action && b[0] == QLatin1String("movetotrash")) action = found.value("remove");
        // Paste belongs to folders, and only when there is something to paste
        if (!action || (b[0] == QLatin1String("edit_paste") && !action->isEnabled())) continue;
        QToolButton *button = add(b[0], b[1], b[2]);
        button->setEnabled(action->isEnabled());
        QObject::connect(button, &QToolButton::clicked, menu, [menu, action] {
            menu->close(); // first, as a menu does; the menu itself lives until this returns
            if (action) action->trigger();
        });
    }
    line->addStretch();
    if (line->count() == 1) {
        delete row;
        return nullptr;
    }
    auto *all = new QWidgetAction(menu);
    all->setDefaultWidget(row);
    return all;
}

void dressMenu(QMenu *menu)
{
    QMainWindow *window = qobject_cast<QMainWindow *>(menu->parentWidget() ? menu->parentWidget()->window() : nullptr);
    if (!window) window = qobject_cast<QMainWindow *>(QApplication::activeWindow());
    QList<QAction *> rest = menu->actions();
    QHash<QString, QAction *> found;
    for (QAction *a : std::as_const(rest)) {
        const QString key = a->inherits("DolphinRemoveAction") ? QStringLiteral("remove") : a->objectName();
        if (!key.isEmpty()) found.insert(key, a);
    }
    if (!found.contains("properties") || found.contains("restore_from_trash") || (window && window->windowTitle().isEmpty())) return; // the wastebasket keeps Dolphin's
    for (QAction *a : std::as_const(rest)) rename(a);
    const bool item = found.contains("renamefile");

    QList<QAction *> open, tools, top;
    QAction *share = nullptr;
    for (QAction *a : std::as_const(rest)) {
        if (a->objectName().startsWith("openwith", Qt::CaseInsensitive) || (a->menu() && a->menu()->menuAction()->objectName().startsWith("openwith", Qt::CaseInsensitive))) open << a;
        else if (isTool(a)) tools << a;
        else if (a->menu() && a->icon().name() == "document-share") share = a;
        else if (item && !a->isSeparator() && a->objectName().isEmpty() && top.isEmpty() && open.isEmpty()) open << a; // "Open with Ark" stands first, without a name
    }
    for (QAction *a : std::as_const(rest)) menu->removeAction(a);
    const auto put = [&](const char *key, const char *picture) {
        QAction *a = found.value(key);
        if (!a) return;
        rest.removeOne(a);
        if (look == Look::Windows && *picture) a->setIcon(QIcon::fromTheme(QLatin1String(picture), a->icon()));
        menu->addAction(a);
    };
    const auto line = [&] { if (!menu->actions().isEmpty()) menu->addSeparator(); };
    const auto pack = [&](const QList<QAction *> &what, QMenu *into) {
        for (QAction *a : what) {
            rest.removeOne(a);
            if (a->menu() && into->title() == name("openwith")) into->addActions(a->menu()->actions());
            else into->addAction(a);
        }
        menu->addMenu(into);
    };

    if (QWidgetAction *row = pictures(menu, found, item ? share : nullptr)) {
        menu->addAction(row);
        menu->addSeparator();
        for (const char *key : {"edit_cut", "edit_copy", "renamefile", "movetotrash", "remove"}) rest.removeOne(found.value(key));
        if (QAction *paste = found.value("edit_paste"); paste && paste->isEnabled()) rest.removeOne(paste);
        if (item) rest.removeOne(share);
    }
    if (item) {
        if (QPointer<QWidget> files = window ? window->focusWidget() : nullptr; files && files->inherits("KItemListContainer")) {
            auto *start = new QAction(found.contains("openwith") ? found["openwith"]->icon() : QIcon::fromTheme(found.contains("open_in_new_tab") ? "folder" : "document-open"), name("open") + "\tEnter", menu);
            QObject::connect(start, &QAction::triggered, files, [files] {
                QTimer::singleShot(0, files, [files] {
                    QKeyEvent press(QEvent::KeyPress, Qt::Key_Return, Qt::NoModifier), release(QEvent::KeyRelease, Qt::Key_Return, Qt::NoModifier);
                    QApplication::sendEvent(files, &press);
                    QApplication::sendEvent(files, &release);
                });
            });
            menu->addAction(start);
        }
        if (!open.isEmpty() && !found.contains("open_in_new_tab")) pack(open, submenu(menu, "openwith", look == Look::Windows ? "muda-menu-open-with" : "document-open"));
        put("open_in_new_tab", "");
        put("open_in_new_tabs", "");
        put("open_in_new_window", "");
        for (QAction *a : QList(tools)) // archives: Unpack here stands by itself, as "Extract all" does
            if (a->icon().name() == "archive-extract") {
                tools.removeOne(a);
                rest.removeOne(a);
                menu->addAction(a);
            }
        if (!tools.isEmpty()) pack(tools, submenu(menu, "tools", look == Look::Windows ? "muda-menu-zip" : "configure"));
        put("open_terminal_here", "");
        put("copy_location", "muda-menu-copy-path");
    } else {
        put("view_mode", "muda-menu-view");
        put("sort", "muda-menu-sort");
        if (QAction *again = qobject_cast<KXmlGuiWindow *>(window) ? static_cast<KXmlGuiWindow *>(window)->actionCollection()->action(QStringLiteral("view_redisplay")) : nullptr) {
            auto *refresh = new QAction(look == Look::Windows ? QIcon::fromTheme("muda-menu-refresh") : again->icon(), name("refresh"), menu);
            QObject::connect(refresh, &QAction::triggered, again, &QAction::trigger);
            menu->addAction(refresh);
        }
        line();
        for (QAction *a : std::as_const(rest)) // the menu New has no name of its own here
            if (a->menu() && a->icon().name() == "list-add" && !found.contains("new_menu")) found.insert("new_menu", a);
        put("new_menu", "muda-menu-new");
        line();
        put("open_terminal_here", "");
    }
    put("properties", "muda-menu-properties");

    // What is left: the whole menu of before, without what stands above
    static const QStringList strangers{"open_in_split_view", "duplicate", "tag", "activities", "preferences-desktop-activities"}; // Explorer has none of them; Ctrl+D stays
    QMenu *more = submenu(menu, "more", look == Look::Windows ? "muda-menu-more-options" : "view-more-symbolic");
    for (QAction *a : std::as_const(rest)) {
        if (look == Look::Windows && (strangers.contains(a->objectName()) || (a->menu() && strangers.contains(a->icon().name())))) continue;
        if (a->isSeparator() && (more->actions().isEmpty() || more->actions().constLast()->isSeparator())) continue;
        more->addAction(a);
    }
    while (!more->actions().isEmpty() && more->actions().constLast()->isSeparator()) more->removeAction(more->actions().constLast());
    if (!more->isEmpty()) {
        line();
        menu->addMenu(more);
    }
}

// How menus are drawn: sizes and colours of WMenuFlyout.qml, so that all menus of a style are alike
struct Skin {
    QColor pane, border, line, plate, hint;
    int radius, plateRadius, row;
};

Skin skin()
{
    const bool dark = QApplication::palette().color(QPalette::Base).lightnessF() < 0.5;
    if (look == Look::Windows)
        return dark ? Skin{"#2c2c2c", QColor(0, 0, 0, 89), QColor(255, 255, 255, 21), QColor(255, 255, 255, 15), QColor(255, 255, 255, 197), 8, 4, 32}
                    : Skin{"#f9f9f9", QColor(0, 0, 0, 36), QColor(0, 0, 0, 15), QColor(0, 0, 0, 9), QColor(0, 0, 0, 158), 8, 4, 32};
    return dark ? Skin{"#141414", "#2a2a2a", "#262626", "#262626", "#8a8a8a", 18, 12, 34}
                : Skin{"#ffffff", "#dcdcdc", "#e6e6e6", "#ececec", "#6a6a6a", 18, 12, 34};
}

constexpr int textLeft = 44, chevronRoom = 36;

void drawRow(const QStyleOptionMenuItem *o, QPainter *p)
{
    const Skin s = skin();
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    const QRect r = o->rect;
    if (o->menuItemType == QStyleOptionMenuItem::Separator) {
        p->fillRect(QRect(r.x() + 1, r.center().y(), r.width() - 2, 1), s.line);
        return p->restore();
    }
    const bool usable = o->state & QStyle::State_Enabled;
    if (usable && o->state & QStyle::State_Selected) {
        p->setPen(Qt::NoPen);
        p->setBrush(s.plate);
        p->drawRoundedRect(r.adjusted(4, 1, -4, -1), s.plateRadius, s.plateRadius);
    }
    QColor ink = QApplication::palette().color(QPalette::Text), faint = s.hint;
    if (!usable) ink.setAlphaF(0.36), faint = ink;
    if (o->checkType != QStyleOptionMenuItem::NotCheckable && o->checked) {
        const QPointF c(r.x() + 22, r.center().y() + 0.5);
        if (o->checkType == QStyleOptionMenuItem::Exclusive) {
            p->setPen(Qt::NoPen);
            p->setBrush(ink);
            p->drawEllipse(c, 2.5, 2.5);
        } else {
            p->setPen(QPen(ink, 1.3));
            p->drawPolyline(QPolygonF{c + QPointF(-5, 0), c + QPointF(-1.5, 3.5), c + QPointF(5, -3.5)});
        }
    } else if (!o->icon.isNull()) {
        o->icon.paint(p, QRect(r.x() + 14, r.center().y() - 7, 16, 16), Qt::AlignCenter, usable ? QIcon::Normal : QIcon::Disabled);
    }
    p->setFont(o->font);
    const QStringList text = o->text.split('\t');
    p->setPen(ink);
    p->drawText(r.adjusted(textLeft, 0, -12, 0), Qt::AlignLeft | Qt::AlignVCenter | Qt::TextShowMnemonic | Qt::TextHideMnemonic, text.first());
    if (text.size() > 1) {
        QFont small = o->font;
        small.setPixelSize(12);
        p->setFont(small);
        p->setPen(faint);
        p->drawText(r.adjusted(0, 0, -14, 0), Qt::AlignRight | Qt::AlignVCenter, QString(text.last()).replace("Return", "Enter"));
    }
    if (o->menuItemType == QStyleOptionMenuItem::SubMenu) {
        const QPointF c(r.right() - 17, r.center().y() + 0.5);
        p->setPen(QPen(faint, 1.2));
        p->drawPolyline(QPolygonF{c + QPointF(-2, -4), c + QPointF(2, 0), c + QPointF(-2, 4)});
    }
    p->restore();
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

class Preview : public QObject
{
    Q_OBJECT
public:
    explicit Preview(QWidget *view) : QObject(view), m_view(view)
    {
        m_follows = connect(view, SIGNAL(selectionChanged(KFileItemList)), this, SLOT(marked(KFileItemList)));
        view->installEventFilter(this);
        connect(qApp, &QGuiApplication::focusWindowChanged, this, [this](QWindow *now) {
            if (now != m_view->window()->windowHandle()) close();
        });
    }

    static Preview *ofFocusedFileView(QObject *focused)
    {
        if (!focused->inherits("KItemListContainer") || focused != QApplication::focusWidget()) return nullptr;
        for (QObject *up = focused->parent(); up; up = up->parent())
            if (up->inherits("DolphinView")) return up->findChild<Preview *>(Qt::FindDirectChildrenOnly);
        return nullptr;
    }

    bool claims(const QKeyEvent *key)
    {
        m_claimed = 0;
        if (key->modifiers() != Qt::NoModifier) return false;
        const bool ours = key->key() == Qt::Key_Space ? m_viewer || (m_follows && !m_file.isEmpty() && !command().isEmpty() && !isTyped(key))
                                                      : key->key() == Qt::Key_Escape && m_viewer;
        if (ours) m_claimed = key->key();
        return ours;
    }

    bool press(const QKeyEvent *key)
    {
        if (!m_claimed || key->key() != m_claimed || key->modifiers() != Qt::NoModifier) return false;
        if (key->isAutoRepeat()) return true;
        if (m_viewer) close();
        else if (key->key() == Qt::Key_Space) open();
        return true;
    }

private Q_SLOTS:
    void marked(const KFileItemList &items)
    {
        const QUrl url = items.size() == 1 ? items.first().mostLocalUrl() : QUrl();
        m_file = url.isLocalFile() ? QFile::encodeName(url.toLocalFile()) : QByteArray();
        if (m_viewer && !m_file.isEmpty()) send();
    }

private:
    bool eventFilter(QObject *, QEvent *e) override
    {
        if (e->type() == QEvent::Hide) close();
        return false;
    }

    // Dolphin's window accepts this event when Space belongs to a name that is being typed to find a file
    bool isTyped(const QKeyEvent *key) const
    {
        QKeyEvent question(QEvent::ShortcutOverride, key->key(), key->modifiers(), key->text());
        question.ignore();
        QCoreApplication::sendEvent(m_view->window(), &question);
        return question.isAccepted();
    }

    static QString command()
    {
        const QString opener = qEnvironmentVariable("MUDA_FILES_OPEN");
        const QFileInfo beside(QFileInfo(opener).dir(), QStringLiteral("preview"));
        return !opener.isEmpty() && beside.isExecutable() ? beside.filePath() : QStandardPaths::findExecutable(QStringLiteral("muda-preview"));
    }

    void open()
    {
        auto *viewer = new QProcess(qApp);
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert("QS_ICON_THEME", KSharedConfig::openConfig(QStringLiteral("kdeglobals"))->group(QStringLiteral("Icons")).readEntry("Theme", QStringLiteral("breeze")));
        viewer->setProcessEnvironment(env);
        viewer->setStandardOutputFile(QProcess::nullDevice());
        viewer->setStandardErrorFile(QProcess::nullDevice());
        connect(viewer, &QProcess::finished, viewer, &QObject::deleteLater);
        connect(viewer, &QProcess::errorOccurred, viewer, [viewer](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) viewer->deleteLater();
        });
        m_viewer = viewer;
        viewer->start(command(), QStringList());
        send();
    }

    void send() { m_viewer->write(m_file + '\0'); }

    void close()
    {
        if (m_viewer) m_viewer->closeWriteChannel();
        m_viewer = nullptr;
    }

    QWidget *m_view;
    QPointer<QProcess> m_viewer;
    QByteArray m_file;
    int m_claimed = 0;
    bool m_follows = false;
};

class Style : public QProxyStyle
{
    Q_OBJECT
public:
    Style() : QProxyStyle(look == Look::Plain ? nullptr : QStyleFactory::create(QStringLiteral("breeze"))) {}

    using QProxyStyle::polish;
    void polish(QPalette &p) override
    {
        QProxyStyle::polish(p);
        if (look == Look::Plain) return;
        p = KColorScheme::createApplicationPalette(KSharedConfig::openConfig(QStringLiteral("kdeglobals"))); // ours, whatever the theme of the desktop says
        if (look != Look::Windows) return;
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
        if (look != Look::Plain) {
            const KSharedConfigPtr globals = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
            if (const QString theme = globals->group(QStringLiteral("Icons")).readEntry("Theme"); !theme.isEmpty()) QIcon::setThemeName(theme);
            if (QFont font; font.fromString(globals->group(QStringLiteral("General")).readEntry("font"))) app->setFont(font);
            // Dolphin keeps the views of folders under this name, apart from those of the user's own Dolphin
            QCoreApplication::setOrganizationName(look == Look::Windows ? "muda/files-windows" : "muda/files-nothing");
        }
        // Programs started from Dolphin do not need our folder
        QByteArrayList dirs = qgetenv("QT_PLUGIN_PATH").split(':');
        dirs.removeIf([](const QByteArray &d) { return d.isEmpty() || d.endsWith("/files/current/qt"); });
        if (dirs.isEmpty()) qunsetenv("QT_PLUGIN_PATH");
        else qputenv("QT_PLUGIN_PATH", dirs.join(':'));
    }

    void drawPrimitive(PrimitiveElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        if (look != Look::Plain && (e == PE_PanelMenu || e == PE_FrameMenu) && qobject_cast<const QMenu *>(w)) {
            if (e == PE_FrameMenu) return;
            const Skin s = skin();
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(s.border);
            p->setBrush(s.pane);
            p->drawRoundedRect(QRectF(o->rect).adjusted(0.5, 0.5, -0.5, -0.5), s.radius, s.radius);
            p->restore();
            return;
        }
        if (look != Look::Windows) return QProxyStyle::drawPrimitive(e, o, p, w);
        if (const Tabs *tabs = e == PE_IndicatorTabClose ? Tabs::around(w) : nullptr) {
            if (o->state & (State_Raised | State_Sunken)) {
                p->save();
                p->setRenderHint(QPainter::Antialiasing);
                p->setPen(Qt::NoPen);
                p->setBrush(veil(o->palette, o->state & State_Sunken ? 0.04 : 0.08));
                p->drawRoundedRect(o->rect, 4, 4);
                p->restore();
            }
            return drawGlyph(p, o->rect, "muda-files-close", tabs->palette().color(QPalette::WindowText));
        }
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
        if (look != Look::Plain && qobject_cast<const QMenu *>(w)) {
            if (e == CE_MenuEmptyArea) return;
            if (const auto *item = qstyleoption_cast<const QStyleOptionMenuItem *>(o); e == CE_MenuItem && item) return drawRow(item, p);
        }
        if (const auto *tab = qstyleoption_cast<const QStyleOptionTab *>(o); e == CE_TabBarTab && tab)
            if (const auto *bar = qobject_cast<const Tabs *>(w)) return bar->draw(tab, p);
        const auto *h = qstyleoption_cast<const QStyleOptionHeader *>(o);
        if (look != Look::Windows || e != CE_Header || !h || !inFiles(w))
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
        if (look != Look::Plain && t == CT_MenuItem && item && qobject_cast<const QMenu *>(w)) {
            if (item->menuItemType == QStyleOptionMenuItem::Separator) return {10, 9};
            const QStringList text = item->text.split('\t');
            const QFontMetrics m(item->font);
            int wide = textLeft + m.size(Qt::TextShowMnemonic | Qt::TextSingleLine, text.first()).width() + 16;
            if (text.size() > 1) wide += m.horizontalAdvance(text.last()) + 24;
            if (item->menuItemType == QStyleOptionMenuItem::SubMenu) wide += chevronRoom - 12;
            return {qMax(wide, 160), skin().row};
        }
        if (look != Look::Windows) return size;
        if (t == CT_HeaderSection && !w) size.setHeight(28);
        return size;
    }

    int pixelMetric(PixelMetric m, const QStyleOption *o, const QWidget *w) const override
    {
        if (look != Look::Plain && qobject_cast<const QMenu *>(w)) {
            if (m == PM_MenuPanelWidth || m == PM_MenuHMargin) return 1;
            if (m == PM_MenuVMargin) return look == Look::Windows ? 3 : 6;
        }
        if (m == PM_TabBarScrollButtonWidth && Tabs::around(w)) return 32;
        if ((m == PM_TabCloseIndicatorWidth || m == PM_TabCloseIndicatorHeight) && Tabs::around(w))
            return m == PM_TabCloseIndicatorWidth ? 32 : 24;
        return QProxyStyle::pixelMetric(m, o, w);
    }

    QRect subElementRect(SubElement e, const QStyleOption *o, const QWidget *w) const override
    {
        if (e == SE_TabBarTabRightButton && qobject_cast<const Tabs *>(w)) return Tabs::cross(o->rect);
        return QProxyStyle::subElementRect(e, o, w);
    }

protected:
    bool eventFilter(QObject *o, QEvent *e) override
    {
        switch (e->type()) {
        case QEvent::Polish:
            if (look != Look::Plain)
                if (auto *menu = qobject_cast<QMenu *>(o)) {
                    QFont font = menu->font();
                    font.setPixelSize(look == Look::Windows ? 14 : 13);
                    menu->setFont(font);
                }
            if (o->inherits("DolphinMainWindow")) layout(qobject_cast<KXmlGuiWindow *>(o));
            break;
        case QEvent::ShortcutOverride: // Dolphin has Space and Escape as shortcuts, which come before the key
            if (Preview *preview = Preview::ofFocusedFileView(o); preview && preview->claims(static_cast<QKeyEvent *>(e))) {
                e->accept();
                return true;
            }
            break;
        case QEvent::KeyPress: {
            if (Preview *preview = Preview::ofFocusedFileView(o); preview && preview->press(static_cast<QKeyEvent *>(e))) return true;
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
            else if (o->inherits("DolphinView") && !o->findChild<Preview *>(Qt::FindDirectChildrenOnly)) new Preview(static_cast<QWidget *>(o));
            else if (o->objectName() == "mainToolBar" && o->parent())
                if (auto *window = o->parent()->findChild<Window *>(Qt::FindDirectChildrenOnly)) QTimer::singleShot(0, window, &Window::dress);
            break;
        case QEvent::ActionAdded:
            if (look != Look::Plain && o->inherits("DolphinContextMenu") && !o->property("mudaMenu").toBool()) {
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

private:
    // Our toolbars in place of those the user made for their own Dolphin, whose file is neither used nor written
    static void layout(KXmlGuiWindow *window)
    {
        if (!window || window->property("mudaLayout").toBool()) return;
        window->setProperty("mudaLayout", true);
        const QString file = qEnvironmentVariable("MUDA_FILES_UI");
        if (look != Look::Plain && QFileInfo(file).isFile()) {
            window->guiFactory()->removeClient(window);
            window->createGUI(file);
            // What they change is kept in the files of the user's own Dolphin
            for (const char *own : {"options_configure", "options_configure_toolbars", "options_configure_keybinding"})
                if (QAction *a = window->actionCollection()->action(QLatin1String(own))) a->setVisible(false);
            // The new layout switches all actions on; nothing is selected yet
            for (const char *own : {"edit_cut", "renamefile", "movetotrash"})
                if (QAction *a = window->actionCollection()->action(QLatin1String(own))) a->setEnabled(false);
        }
        // The size of the window and the like: kept in our folder, while programs started from here get the user's
        static const KSharedConfigPtr state = KSharedConfig::openStateConfig();
        if (qEnvironmentVariableIsSet("MUDA_FILES_STATE")) {
            const QByteArray theirs = qgetenv("MUDA_FILES_STATE");
            if (theirs.isEmpty()) qunsetenv("XDG_STATE_HOME");
            else qputenv("XDG_STATE_HOME", theirs);
            qunsetenv("MUDA_FILES_STATE");
        }
    }
};

class Plugin : public QStylePlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QStyleFactoryInterface_iid FILE "explorer.json")
public:
    QStyle *create(const QString &key) override 
    {
        const int found = QStringList{"muda-explorer", "muda-files", "muda-plain"}.indexOf(key.toLower());
        if (found < 0) return nullptr;
        look = Look(found);
        return new Style;
    }
};

} // namespace

#include "explorer.moc"
