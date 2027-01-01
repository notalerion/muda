#pragma once

#include <qfuture.h>
#include <qhash.h>
#include <qimage.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qquickpainteditem.h>
#include <qrect.h>

#include "annotationdocument.hpp"
#include "imageexporter.hpp"

class QScreen;

namespace caelestia::shell::components {

class CaptureSession : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(caelestia::shell::components::AnnotationDocument* document READ document CONSTANT FINAL)

public:
    explicit CaptureSession(QObject* parent = nullptr);

    [[nodiscard]] QFuture<QImage> capture(const QScreen* screen);

    Q_INVOKABLE void save(const QRect& region);
    Q_INVOKABLE void copy(const QRect& region);

    [[nodiscard]] AnnotationDocument* document() const { return m_document; }

signals:
    void unsupported();
    void saved(const QString& path);
    void saveFailed();
    void copied(const QString& path);
    void copyFailed();

private:
    struct Shot {
        QRect geometry;
        qreal scale;
        QImage image;
    };

    [[nodiscard]] QImage compose(const QRect& region) const;

    QHash<QString, Shot> m_shotByScreenName;
    AnnotationDocument* m_document;
    ImageExporter* m_exporter;
    bool m_unsupportedEmitted = false;
};

class ScreenCapture : public QQuickPaintedItem {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(caelestia::shell::components::CaptureSession* session READ session WRITE setSession NOTIFY sessionChanged
            REQUIRED)
    Q_PROPERTY(QImage image READ image NOTIFY imageChanged FINAL)

public:
    explicit ScreenCapture(QQuickItem* parent = nullptr);

    void paint(QPainter* painter) override;

    [[nodiscard]] CaptureSession* session() const { return m_session; }
    void setSession(CaptureSession* session);

    [[nodiscard]] QImage image() const { return m_image; }

signals:
    void sessionChanged();
    void imageChanged();

protected:
    void componentComplete() override;

private:
    CaptureSession* m_session = nullptr;
    QImage m_image;
    bool m_captureDone = false;

    void tryCapture();
};

} // namespace caelestia::shell::components
