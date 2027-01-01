// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qqmlparserstatus.h>
#include <qscreen.h>
#include <qsize.h>

struct wl_buffer;
struct wl_surface;
struct wl_proxy;

namespace caelestia::components {

// Keeps an edge of a screen free of windows, and shows nothing.
// A window of Qt does the same, but each has a drawing thread and a graphics context of its own, some 15 to 20 MB. This is
// one clear pixel on a layer surface of its own, without Qt Quick.
// With `sensitive` it says in `hovered` whether the pointer is on it, over the whole `size`; else clicks go through
class ExclusionZone : public QObject, public QQmlParserStatus {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT

    Q_PROPERTY(QString screen READ screen WRITE setScreen NOTIFY screenChanged)
    Q_PROPERTY(QString name MEMBER m_name)
    Q_PROPERTY(int edge MEMBER m_edge)
    // -1: at the very edge, whatever others keep free
    Q_PROPERTY(int zone READ zone WRITE setZone NOTIFY zoneChanged)
    Q_PROPERTY(QSize size READ size WRITE setSize NOTIFY sizeChanged)
    Q_PROPERTY(bool sensitive MEMBER m_sensitive)
    Q_PROPERTY(bool hovered READ hovered NOTIFY hoveredChanged)

public:
    explicit ExclusionZone(QObject* parent = nullptr);
    ~ExclusionZone() override;

    [[nodiscard]] QString screen() const { return m_screen; }
    void setScreen(const QString& screen);
    [[nodiscard]] int zone() const { return m_zone; }
    void setZone(int zone);
    [[nodiscard]] QSize size() const { return m_size; }
    void setSize(QSize size);
    [[nodiscard]] bool hovered() const { return m_hovered; }
    void setHovered(bool hovered);

    void classBegin() override {}
    void componentComplete() override;

    void configured(quint32 serial);
    void closed();
    void show();

signals:
    void screenChanged();
    void zoneChanged();
    void sizeChanged();
    void hoveredChanged();

private:
    void hide();

    QString m_screen;
    QString m_name;
    int m_edge = Qt::TopEdge;
    int m_zone = 0;
    QSize m_size{ 1, 1 };
    bool m_sensitive = false;
    bool m_hovered = false;
    bool m_complete = false;
    bool m_mapped = false;
    wl_surface* m_surface = nullptr;
    wl_proxy* m_layer = nullptr;
    wl_buffer* m_picture = nullptr;
};

} // namespace caelestia::components
