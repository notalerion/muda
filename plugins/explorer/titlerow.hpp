// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "dolphin.hpp"
#include "words.hpp"
#include <KIO/Global>

namespace muda {

constexpr int tabFoot = 4;

inline void hyprland(const QString &code) { QProcess::startDetached(QStringLiteral("hyprctl"), {QStringLiteral("eval"), code}); }

// From: modules/twins/kit/Frame.qml, fill() and filled
inline void fillScreen() { hyprland(QStringLiteral("hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))")); }

inline bool fillsScreen(const QWidget *window) { return window->screen() && window->width() >= window->screen()->geometry().width() - 24; }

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

class TabRow : public QToolBar
{
    Q_OBJECT
public:
    TabRow(QMainWindow *window, QTabWidget *pages) : QToolBar(window), m_pages(pages)
    {
        setObjectName("mudaTabs");
        layout()->setContentsMargins(0, 0, 0, 0); // read from the style sheet before it had this name
        setMovable(false);
        toggleViewAction()->setVisible(false);
        m_tabs = new Tabs(this);
        m_tabs->setObjectName("mudaTabBar");
        m_tabs->setDrawBase(false);
        m_tabs->setExpanding(false);
        m_tabs->setTabsClosable(true);
        m_tabs->setMovable(true);
        m_tabs->setUsesScrollButtons(true);
        m_tabs->setElideMode(Qt::ElideNone);
        m_tabs->setIconSize({16, 16});
        m_tabs->setFocusPolicy(Qt::NoFocus);
        auto *plus = new QToolButton(this);
        plus->setIcon(QIcon::fromTheme("list-add"));
        plus->setToolTip(name("newtab"));
        connect(plus, &QToolButton::clicked, window, [window] { QMetaObject::invokeMethod(window, dolphin::openTab, Q_ARG(QUrl, homePage)); });
        // The window says itself that it draws its frame, so no title bar is put above it, with or without our plugin for Hyprland
        const bool frame = qEnvironmentVariableIsSet("HYPRLAND_INSTANCE_SIGNATURE");
        addWidget(new TitleRow(m_tabs, plus, frame, this));
        if (frame) {
            window->overrideWindowFlags(window->windowFlags() | Qt::FramelessWindowHint);
            if (QWindow *handle = window->windowHandle()) handle->setFlag(Qt::FramelessWindowHint);
        }

        QTabBar *real = m_pages->tabBar();
        real->setAutoHide(false);
        real->hide();
        real->installEventFilter(this);
        connect(m_tabs, &QTabBar::currentChanged, this, [this](int i) { if (!m_syncing) m_pages->setCurrentIndex(i); });
        connect(m_tabs, &QTabBar::tabMoved, this, [this, real](int from, int to) { if (!m_syncing) real->moveTab(from, to); });
        connect(m_tabs, &QTabBar::tabCloseRequested, this, [real](int i) { if (i < real->count()) Q_EMIT real->tabCloseRequested(i); });
        connect(real, &QTabBar::tabMoved, this, &TabRow::changed);
        connect(m_pages, dolphin::tabCountChanged, this, SIGNAL(changed()));
    }

    void sync(const QUrl &here)
    {
        m_syncing = true;
        QTabBar *real = m_pages->tabBar();
        while (m_tabs->count() > real->count()) m_tabs->removeTab(m_tabs->count() - 1);
        while (m_tabs->count() < real->count()) m_tabs->addTab({});
        if (real->currentIndex() >= 0 && here.isValid()) real->setTabToolTip(real->currentIndex(), here.toDisplayString(QUrl::PreferLocalFile)); // Dolphin leaves out the first
        for (int i = 0; i < real->count(); ++i) {
            const QUrl url = i == real->currentIndex() ? here : QUrl::fromUserInput(real->tabToolTip(i));
            const QString ours = pageName(url);
            m_tabs->setTabText(i, ours.isEmpty() ? real->tabText(i) : ours);
            m_tabs->setTabToolTip(i, ours.isEmpty() ? url.toDisplayString(QUrl::PreferLocalFile) : ours);
            m_tabs->setTabIcon(i, QIcon::fromTheme(url.isEmpty() ? QStringLiteral("folder") : isPc(url) ? QStringLiteral("computer") : isHome(url) ? QStringLiteral("user-home") : isRoot(url) ? QStringLiteral("drive-harddisk") : KIO::iconNameForUrl(url)));
        }
        m_tabs->setCurrentIndex(real->currentIndex());
        m_syncing = false;
    }

Q_SIGNALS:
    void changed();

protected:
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() == QEvent::Resize) Q_EMIT changed();
        if (e->type() == QEvent::Show) QTimer::singleShot(0, static_cast<QWidget *>(o), &QWidget::hide);
        return false;
    }

private:
    QTabWidget *m_pages;
    Tabs *m_tabs;
    bool m_syncing = false;
};

} // namespace muda
