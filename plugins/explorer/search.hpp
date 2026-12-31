// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "dolphin.hpp"
#include "words.hpp"

namespace muda {

class SearchBox : public QLineEdit // hands the words to Dolphin's own search
{
    Q_OBJECT
public:
    SearchBox(QToolBar *main, std::function<QWidget *()> view) : QLineEdit(main), m_view(std::move(view))
    {
        setObjectName("mudaSearch");
        setClearButtonEnabled(true);
        setFixedSize(230, 32);
        addAction(icon("muda-files-search", "search"), QLineEdit::TrailingPosition);
        for (QAction *a : main->actions())
            if (a->objectName() == dolphin::toggleSearch) m_toggle = a;
        main->insertWidget(m_toggle, this);
        if (m_toggle) main->removeAction(m_toggle);
        connect(this, &QLineEdit::returnPressed, this, [this] { find(text()); });
        connect(this, &QLineEdit::textChanged, this, [this](const QString &t) { if (t.isEmpty() && !m_syncing) find(t); });
    }

    void sync(const QUrl &url, const QString &place)
    {
        if (url.scheme().contains("search")) return;
        if (m_hidden) m_hidden->show(); // Ctrl+F needs it
        m_hidden = nullptr;
        m_syncing = true;
        if (!hasFocus()) clear();
        m_syncing = false;
        setPlaceholderText(name("search").arg(place));
    }

private:
    void find(const QString &words)
    {
        if (m_toggle && m_toggle->isChecked() == words.isEmpty()) m_toggle->trigger();
        QWidget *view = m_view();
        if (words.isEmpty() || !view) return;
        for (QWidget *bar : view->findChildren<QWidget *>()) {
            if (!bar->inherits(dolphin::SearchBar)) continue;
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

    std::function<QWidget *()> m_view;
    QPointer<QLineEdit> m_hidden;
    QPointer<QAction> m_toggle; // KDE's search button, out of the toolbar
    bool m_syncing = false;
};

} // namespace muda
