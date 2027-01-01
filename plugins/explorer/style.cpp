// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#include "menu.hpp"
#include "preview.hpp"
#include "progress.hpp"
#include "window.hpp"
#include <KColorScheme>
#include <KFilePlacesView>
#include <KLocalizedString>
#include <KXMLGUIFactory>

namespace muda {

static bool inFiles(const QWidget *w) // the list of files, or a part of it
{
    for (; w; w = w->parentWidget())
        if (w->inherits(dolphin::Files)) return true;
    return false;
}

static bool usedKeys = false; // the outline of the current file shows only for who moves with the keys

// Files of this computer open the Properties window of modules/twins instead of KDE's. The
// command is there only when that module is; the wastebasket and remote files stay with KDE.
static void ownProperties(KPropertiesDialog *dialog)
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
    Style() : QProxyStyle(look.plain() ? nullptr : QStyleFactory::create(QStringLiteral("breeze"))) {}

    using QProxyStyle::polish;
    void polish(QPalette &p) override
    {
        QProxyStyle::polish(p);
        if (look.plain()) return;
        p = KColorScheme::createApplicationPalette(KSharedConfig::openConfig(QStringLiteral("kdeglobals"))); // ours, whatever the theme of the desktop says
        if (!look.explorer) return;
        for (auto group : {QPalette::Active, QPalette::Inactive}) { // Explorer marks in grey; blue stays in the frames of KDE
            const QColor base = p.color(group, QPalette::Base), text = p.color(group, QPalette::Text);
            const qreal k = base.lightnessF() < 0.5 ? look.markDark : look.markLight;
            p.setColor(group, QPalette::Highlight, QColor::fromRgbF(base.redF() + (text.redF() - base.redF()) * k, base.greenF() + (text.greenF() - base.greenF()) * k,
                                                                   base.blueF() + (text.blueF() - base.blueF()) * k));
            p.setColor(group, QPalette::HighlightedText, text);
        }
    }
    void polish(QApplication *app) override
    {
        QProxyStyle::polish(app);
        app->installEventFilter(this);
        if (!look.plain()) {
            const KSharedConfigPtr globals = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
            if (const QString theme = globals->group(QStringLiteral("Icons")).readEntry("Theme"); !theme.isEmpty()) QIcon::setThemeName(theme);
            if (QFont font; font.fromString(globals->group(QStringLiteral("General")).readEntry("font"))) app->setFont(font);
            // Dolphin keeps the views of folders under this name, apart from those of the user's own Dolphin
            QCoreApplication::setOrganizationName("muda/files-" + look.style);
        }
        // Programs started from Dolphin do not need our folder
        QByteArrayList dirs = qgetenv("QT_PLUGIN_PATH").split(':');
        dirs.removeIf([](const QByteArray &d) { return d.isEmpty() || d.endsWith("/files/current/qt"); });
        if (dirs.isEmpty()) qunsetenv("QT_PLUGIN_PATH");
        else qputenv("QT_PLUGIN_PATH", dirs.join(':'));
    }

    void drawPrimitive(PrimitiveElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const override
    {
        if (!look.plain() && (e == PE_PanelMenu || e == PE_FrameMenu) && qobject_cast<const QMenu *>(w)) {
            if (e == PE_FrameMenu) return;
            const Look::Menu &s = look.menu();
            p->save();
            p->setRenderHint(QPainter::Antialiasing);
            p->setPen(s.border);
            p->setBrush(s.pane);
            p->drawRoundedRect(QRectF(o->rect).adjusted(0.5, 0.5, -0.5, -0.5), look.menuRadius, look.menuRadius);
            p->restore();
            return;
        }
        if (!look.explorer) return QProxyStyle::drawPrimitive(e, o, p, w);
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
        if (!look.plain() && qobject_cast<const QMenu *>(w)) {
            if (e == CE_MenuEmptyArea) return;
            if (const auto *item = qstyleoption_cast<const QStyleOptionMenuItem *>(o); e == CE_MenuItem && item) return drawRow(item, p);
        }
        if (const auto *tab = qstyleoption_cast<const QStyleOptionTab *>(o); e == CE_TabBarTab && tab)
            if (const auto *bar = qobject_cast<const Tabs *>(w)) return bar->draw(tab, p);
        const auto *h = qstyleoption_cast<const QStyleOptionHeader *>(o);
        if (!look.explorer || e != CE_Header || !h || !inFiles(w))
            return QProxyStyle::drawControl(e, o, p, w);
        const QRect r = h->rect;
        p->save();
        p->fillRect(r, w->palette().color(QPalette::Base));
        if (!h->text.isEmpty()) {
            if (h->state & (State_MouseOver | State_Sunken)) p->fillRect(r, veil(w->palette(), 0.07));
            p->fillRect(QRect(r.right(), r.top(), 1, r.height()), veil(w->palette(), 0.25));
            static const QString theirs = i18ndc("dolphin", "@label", "Modified");
            const QString text = language() >= 0 && h->text == theirs ? muda::name(QStringLiteral("modified")) : h->text;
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
        if (!look.plain() && t == CT_MenuItem && item && qobject_cast<const QMenu *>(w)) {
            return rowSize(item);
        }
        if (!look.explorer) return size;
        if (t == CT_HeaderSection && !w) size.setHeight(28);
        return size;
    }

    int pixelMetric(PixelMetric m, const QStyleOption *o, const QWidget *w) const override
    {
        if (!look.plain() && qobject_cast<const QMenu *>(w)) {
            if (m == PM_MenuPanelWidth || m == PM_MenuHMargin) return 1;
            if (m == PM_MenuVMargin) return look.menuMargin;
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
            if (!look.plain())
                if (auto *menu = qobject_cast<QMenu *>(o)) {
                    QFont font = menu->font();
                    font.setPixelSize(look.menuFont);
                    menu->setFont(font);
                }
            if (o->inherits(dolphin::MainWindow)) {
                Progress::begin();
                layout(qobject_cast<KXmlGuiWindow *>(o));
            }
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
            if (auto *places = qobject_cast<KFilePlacesView *>(o))
                connect(places, &KFilePlacesView::contextMenuAboutToShow, this, &Style::offerFormat, Qt::UniqueConnection);
            if (auto *dialog = qobject_cast<KPropertiesDialog *>(o)) ownProperties(dialog);
            else if (o->inherits(dolphin::MainWindow) && !o->findChild<Window *>(Qt::FindDirectChildrenOnly)) new Window(static_cast<QMainWindow *>(o));
            else if (o->inherits(dolphin::View) && !o->findChild<Preview *>(Qt::FindDirectChildrenOnly)) new Preview(static_cast<QWidget *>(o));
            else if (o->objectName() == dolphin::mainToolBar && o->parent())
                if (auto *window = o->parent()->findChild<Window *>(Qt::FindDirectChildrenOnly)) QTimer::singleShot(0, window, &Window::dress);
            break;
        case QEvent::ActionAdded:
            if (!look.plain() && o->inherits(dolphin::ContextMenu) && !o->property("mudaMenu").toBool()) {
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
    void offerFormat(const QModelIndex &at, QMenu *menu)
    {
        if (const auto *view = qobject_cast<KFilePlacesView *>(sender())) addDeviceActions(menu, qobject_cast<KFilePlacesModel *>(view->model()), at);
    }

    // Our toolbars in place of those the user made for their own Dolphin, whose file is neither used nor written
    static void layout(KXmlGuiWindow *window)
    {
        if (!window || window->property("mudaLayout").toBool()) return;
        window->setProperty("mudaLayout", true);
        const QString file = qEnvironmentVariable("MUDA_FILES_UI");
        if (!look.plain() && QFileInfo(file).isFile()) {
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
        const int found = QStringList{"muda-explorer", "muda-plain"}.indexOf(key.toLower());
        if (found < 0) return nullptr;
        look = found == 0 ? readLook(qEnvironmentVariable("MUDA_FILES_LOOK")) : Look{};
        return new Style;
    }
};

} // namespace muda

#include "style.moc"
