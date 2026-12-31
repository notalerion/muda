// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "dolphin.hpp"
#include "words.hpp"
#include <KFilePlacesModel>
#include <KUrlNavigator>

namespace muda {

class Address : public QObject
{
    Q_OBJECT
public:
    explicit Address(QMainWindow *window) : QObject(window), m_window(window) {}

    KUrlNavigator *navigator() const
    {
        KUrlNavigator *any = nullptr;
        for (KUrlNavigator *n : m_window->findChildren<KUrlNavigator *>()) {
            if (n->isVisible()) return n;
            if (!any || n->locationUrl().isValid()) any = n;
        }
        return any;
    }

    void show(const QString &page, const QString &picture) // "> Home" in place of KDE's "recentlyused: > Recent Files"
    {
        KUrlNavigator *bar = navigator();
        if (!bar) return;
        if (!bar->isPlacesSelectorVisible()) bar->setPlacesSelectorVisible(true); // the picture in front of the path
        if (!bar->property("muda").toBool()) {
            bar->setProperty("muda", true);
            connect(bar, &KUrlNavigator::editableStateChanged, this, &Address::changed);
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
        cover->findChild<QLabel *>()->setPixmap(QIcon::fromTheme(picture).pixmap(QSize(16, 16), bar->devicePixelRatio()));
        const QColor b = bar->palette().color(QPalette::Button); // the field: 14 % grey on the toolbar, as in the qss
        const auto mix = [](int c) { return c + (128 - c) * 14 / 100; };
        const QString ground = QStringLiteral("background: rgb(%1, %2, %3);").arg(mix(b.red())).arg(mix(b.green())).arg(mix(b.blue()));
        if (cover->styleSheet() != ground) cover->setStyleSheet(ground);
        cover->setGeometry(bar->rect().adjusted(2, 2, -2, -2));
        cover->setText(cover->fontMetrics().elidedText("›    " + page, Qt::ElideRight, cover->width() - cover->indent()));
        cover->show();
        cover->raise();
    }

    void crumbs(const KFilePlacesModel *model, const QUrl &url) // the first button of the path has the label of the disk
    {
        KUrlNavigator *bar = navigator();
        if (!bar) return;
        for (QAbstractButton *b : bar->findChildren<QAbstractButton *>())
            if (b->inherits(dolphin::Crumb) && !b->text().isEmpty()) {
                const QString text = b->text();
                const QUrl at = model->url(model->closestItem(url));
                if (isRoot(at) && text == model->text(model->closestItem(url)) && text != rootName()) {
                    b->setText(rootName());
                    b->setMinimumWidth(b->sizeHint().width());
                }
                break;
            }
    }

Q_SIGNALS:
    void changed();

protected:
    bool eventFilter(QObject *, QEvent *e) override
    {
        if (e->type() == QEvent::Resize) Q_EMIT changed();
        return false;
    }

private:
    QMainWindow *m_window;
};

} // namespace muda
