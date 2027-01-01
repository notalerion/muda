// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "menu.hpp"
#include "words.hpp"
#include <KColorScheme>
#include <KFilePlacesModel>
#include <KIO/FileSystemFreeSpaceJob>
#include <KIO/Global>
#include <KPropertiesDialog>

namespace muda {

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
        const QString own = full ? look.full : look.used;
        const QColor bar = own == "text" ? palette().color(QPalette::Text)
            : !own.isEmpty()             ? QColor(own)
            : full                       ? KColorScheme(QPalette::Active).foreground(KColorScheme::NegativeText).color()
                                         : palette().color(QPalette::Highlight);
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
            addDeviceActions(menu, m_model, at);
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

} // namespace muda
