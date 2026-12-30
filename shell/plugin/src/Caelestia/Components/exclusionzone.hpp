// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qqmlparserstatus.h>
#include <qscreen.h>

struct wl_surface;
struct wl_proxy;

namespace caelestia::components {

// Keeps an edge of a screen free of windows, and shows nothing.
// A window of Qt does the same, but each has a drawing thread and a graphics context of its own, some 15 to 20 MB. This is
// one clear pixel on a layer surface of its own, without Qt Quick
class ExclusionZone : public QObject, public QQmlParserStatus {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT

    Q_PROPERTY(QString screen READ screen WRITE setScreen NOTIFY screenChanged)
    Q_PROPERTY(QString name MEMBER m_name)
    // Qt::TopEdge and so on
    Q_PROPERTY(int edge MEMBER m_edge)
    Q_PROPERTY(int zone READ zone WRITE setZone NOTIFY zoneChanged)

public:
    explicit ExclusionZone(QObject* parent = nullptr);
    ~ExclusionZone() override;

    [[nodiscard]] QString screen() const;
    void setScreen(const QString& screen);
    [[nodiscard]] int zone() const;
    void setZone(int zone);

    void classBegin() override {}
    void componentComplete() override;

    void configured(quint32 serial);
    void closed();
    void show();

signals:
    void screenChanged();
    void zoneChanged();

private:
    void hide();

    QString m_screen;
    QString m_name;
    int m_edge = Qt::TopEdge;
    int m_zone = 0;
    bool m_complete = false;
    bool m_mapped = false;
    wl_surface* m_surface = nullptr;
    wl_proxy* m_layer = nullptr;
};

} // namespace caelestia::components
