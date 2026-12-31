// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "dolphin.hpp"
#include <KConfigGroup>
#include <KFileItem>
#include <KSharedConfig>
#include <QtWidgets>

namespace muda {

class Preview : public QObject
{
    Q_OBJECT
public:
    explicit Preview(QWidget *view) : QObject(view), m_view(view)
    {
        m_follows = connect(view, dolphin::selectionChanged, this, SLOT(marked(KFileItemList)));
        view->installEventFilter(this);
        connect(qApp, &QGuiApplication::focusWindowChanged, this, [this](QWindow *now) {
            if (now != m_view->window()->windowHandle()) close();
        });
    }

    static Preview *ofFocusedFileView(QObject *focused)
    {
        if (!focused->inherits(dolphin::Files) || focused != QApplication::focusWidget()) return nullptr;
        for (QObject *up = focused->parent(); up; up = up->parent())
            if (up->inherits(dolphin::View)) return up->findChild<Preview *>(Qt::FindDirectChildrenOnly);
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

} // namespace muda
