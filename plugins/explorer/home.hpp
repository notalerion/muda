// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "words.hpp"
#include <KIO/Global>

namespace muda {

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

} // namespace muda
