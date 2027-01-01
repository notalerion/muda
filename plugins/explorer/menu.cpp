// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#include "menu.hpp"
#include "dolphin.hpp"
#include <KActionCollection>
#include <KXmlGuiWindow>
#include <Solid/Block>
#include <Solid/Camera>
#include <Solid/PortableMediaPlayer>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>

namespace muda {

static bool isTool(const QAction *a) // an entry of a service menu, such as those of modules/filetools, or a menu of them
{
    if (a->menu()) return !a->menu()->actions().isEmpty() && isTool(a->menu()->actions().constFirst());
    return a->objectName() == "menuaction";
}

static QMenu *submenu(QMenu *menu, const char *key, const char *ours, const char *theirs)
{
    auto *sub = new QMenu(name(key), menu);
    sub->setIcon(menuIcon(ours, theirs));
    return sub;
}

// The row of pictures with their names below them
static QWidgetAction *pictures(QMenu *menu, const QHash<QString, QAction *> &found, QAction *share)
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
        button->setIcon(menuIcon(ours, theirs));
        button->setIconSize({16, 16});
        button->setText(name(key));
        button->setFont(small);
        button->setStyleSheet(QStringLiteral("QToolButton { border: none; border-radius: %1px; background: transparent; padding: 4px 0; } QToolButton:hover { background: rgba(128, 128, 128, 20%); } QToolButton::menu-indicator { image: none; }").arg(look.buttonRadius));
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
        const QString key = a->inherits(dolphin::RemoveAction) ? QStringLiteral("remove") : a->objectName();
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
        if (look.menuPictures && *picture) a->setIcon(QIcon::fromTheme(QLatin1String(picture), a->icon()));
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
        if (QPointer<QWidget> files = window ? window->focusWidget() : nullptr; files && files->inherits(dolphin::Files)) {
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
        if (!open.isEmpty() && !found.contains("open_in_new_tab")) pack(open, submenu(menu, "openwith", "muda-menu-open-with", "document-open"));
        put("open_in_new_tab", "");
        put("open_in_new_tabs", "");
        put("open_in_new_window", "");
        for (QAction *a : QList(tools)) // archives: Unpack here stands by itself, as "Extract all" does
            if (a->icon().name() == "archive-extract") {
                tools.removeOne(a);
                rest.removeOne(a);
                menu->addAction(a);
            }
        if (!tools.isEmpty()) pack(tools, submenu(menu, "tools", "muda-menu-zip", "configure"));
        put("open_terminal_here", "");
        put("copy_location", "muda-menu-copy-path");
    } else {
        put("view_mode", "muda-menu-view");
        put("sort", "muda-menu-sort");
        if (QAction *again = qobject_cast<KXmlGuiWindow *>(window) ? static_cast<KXmlGuiWindow *>(window)->actionCollection()->action(QStringLiteral("view_redisplay")) : nullptr) {
            auto *refresh = new QAction(look.menuPictures ? QIcon::fromTheme("muda-menu-refresh", again->icon()) : again->icon(), name("refresh"), menu);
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
    QMenu *more = submenu(menu, "more", "muda-menu-more-options", "view-more-symbolic");
    for (QAction *a : std::as_const(rest)) {
        if (look.explorer && (strangers.contains(a->objectName()) || (a->menu() && strangers.contains(a->icon().name())))) continue;
        if (a->isSeparator() && (more->actions().isEmpty() || more->actions().constLast()->isSeparator())) continue;
        more->addAction(a);
    }
    while (!more->actions().isEmpty() && more->actions().constLast()->isSeparator()) more->removeAction(more->actions().constLast());
    if (!more->isEmpty()) {
        line();
        menu->addMenu(more);
    }
}

static bool canBeTakenOut(Solid::Device device)
{
    for (; device.isValid(); device = device.parent())
        if (const auto *drive = device.as<Solid::StorageDrive>())
            return drive->driveType() != Solid::StorageDrive::CdromDrive && (drive->isHotpluggable() || drive->isRemovable());
    return false;
}

static QString command(const char *program, const char *file)
{
    const QString own = QStandardPaths::findExecutable(QLatin1String(program));
    if (!own.isEmpty()) return own;
    const QFileInfo beside(QFileInfo(qEnvironmentVariable("MUDA_FILES_OPEN")).dir().filePath(QLatin1String(file)));
    return qEnvironmentVariableIsSet("MUDA_FILES_OPEN") && beside.isExecutable() ? beside.absoluteFilePath() : QString();
}

static QString placeOfPhotos(const Solid::Device &device)
{
    if (const auto *files = device.as<Solid::StorageAccess>())
        return files->isAccessible() && QFileInfo(files->filePath() + "/DCIM").isDir() ? files->filePath() : QString();
    const QString udev = QStringLiteral("/org/kde/solid/udev");
    const bool shoots = device.is<Solid::Camera>() || device.is<Solid::PortableMediaPlayer>();
    return shoots && device.udi().startsWith(udev) ? device.udi().mid(udev.size()) : QString();
}

static void addPhotos(QMenu *menu, const Solid::Device &device)
{
    const QString place = placeOfPhotos(device), program = command("muda-photos", "../photos/open");
    if (place.isEmpty() || program.isEmpty()) return;
    menu->addAction(QIcon::fromTheme("camera-photo"), name("photos"), menu, [program, place] { QProcess::startDetached(program, {place}); });
}

void addDeviceActions(QMenu *menu, const KFilePlacesModel *places, const QModelIndex &at)
{
    if (!places || !at.isValid() || !places->isDevice(at)) return;
    const Solid::Device device = places->deviceForIndex(at);
    addPhotos(menu, device);
    const auto *block = device.as<Solid::Block>();
    const QString program = command("muda-format", "../disk-management/open-format");
    if (!block || program.isEmpty() || !canBeTakenOut(device)) return;
    menu->addAction(QIcon::fromTheme("edit-clear-all"), name("format"), menu, [program, what = block->device()] { QProcess::startDetached(program, {what}); });
}

constexpr int textLeft = 44, chevronRoom = 36;

void drawRow(const QStyleOptionMenuItem *o, QPainter *p)
{
    const Look::Menu &s = look.menu();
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
        p->drawRoundedRect(r.adjusted(4, 1, -4, -1), look.plateRadius, look.plateRadius);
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

QSize rowSize(const QStyleOptionMenuItem *item)
{
    if (item->menuItemType == QStyleOptionMenuItem::Separator) return {10, 9};
    const QStringList text = item->text.split('\t');
    const QFontMetrics m(item->font);
    int wide = textLeft + m.size(Qt::TextShowMnemonic | Qt::TextSingleLine, text.first()).width() + 16;
    if (text.size() > 1) wide += m.horizontalAdvance(text.last()) + 24;
    if (item->menuItemType == QStyleOptionMenuItem::SubMenu) wide += chevronRoom - 12;
    return {qMax(wide, 160), look.menuRow};
}

} // namespace muda
