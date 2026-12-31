// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "tree.hpp"
#include <KFilePlacesModel>

namespace muda {

class Pane : public QScrollArea // Home, Dolphin's Places and This PC, in the dock of the Places
{
    Q_OBJECT
public:
    Pane(QDockWidget *dock, QListView *places) : QScrollArea(dock), m_places(places)
    {
        setObjectName("mudaPane");
        setWidgetResizable(true);
        setFrameShape(QFrame::NoFrame);
        setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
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
        connect(m_home, &QPushButton::clicked, this, [this] { Q_EMIT chosen(homePage); m_home->setChecked(true); });
        rows->addWidget(m_home);
        rows->addWidget(line());
        m_clip = new QWidget;
        rows->addWidget(m_clip);
        m_line = line();
        rows->addWidget(m_line);
        m_tree = new FolderTree(column);
        connect(m_tree, &FolderTree::chosen, this, &Pane::chosen);
        rows->addWidget(m_tree);
        rows->addStretch();
        setWidget(column);
        dock->setWidget(this);
        m_places->setParent(m_clip);
        m_places->setVerticalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
        m_places->show();
        m_clip->installEventFilter(this);
        m_places->viewport()->installEventFilter(this);
        const auto again = [this] { Q_EMIT changed(); QTimer::singleShot(500, this, &Pane::changed); }; // KDE lets new places grow
        connect(m_places->model(), &QAbstractItemModel::rowsInserted, this, again);
        connect(m_places->model(), &QAbstractItemModel::rowsRemoved, this, again);
        connect(m_places->model(), &QAbstractItemModel::dataChanged, this, again);
        connect(m_places->model(), &QAbstractItemModel::modelReset, this, again);
        again();
    }

    void sync(const QUrl &url)
    {
        places();
        const QString dir = url.isLocalFile() ? url.adjusted(QUrl::StripTrailingSlash).toLocalFile() : QString();
        bool isPlace = false;
        for (int i = 0; i < m_places->model()->rowCount(); ++i)
            isPlace |= !m_places->isRowHidden(i)
                && m_places->model()->index(i, 0).data(KFilePlacesModel::UrlRole).toUrl().matches(url, QUrl::StripTrailingSlash);
        if (!isPlace) m_places->clearSelection();
        m_tree->mark(isPlace || !url.isLocalFile() ? QString() : dir.isEmpty() ? QStringLiteral("/") : dir, isPc(url));
        m_home->setChecked(isHome(url));
    }

Q_SIGNALS:
    void chosen(const QUrl &url);
    void changed();

private:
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
        if (e->type() == QEvent::Resize && o == m_clip) places();
        if (e->type() == QEvent::Resize && o == m_places->viewport()) Q_EMIT changed();
        if (e->type() == QEvent::Paint && o == m_places->viewport()) // KDE shows hidden rows again now and then
            for (int i = 0; i < m_places->model()->rowCount(); ++i)
                if (!m_places->isRowHidden(i) && shownElsewhere(i)) {
                    Q_EMIT changed();
                    break;
                }
        return QScrollArea::eventFilter(o, e);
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

    QListView *m_places;
    QWidget *m_clip, *m_line;
    QPushButton *m_home;
    FolderTree *m_tree;
};

} // namespace muda
