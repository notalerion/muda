#pragma once

#include <qfuture.h>
#include <qimage.h>
#include <qnamespace.h>
#include <qsize.h>
#include <qstring.h>
#include <qthreadpool.h>

#include <caelestia/utils/cache.hpp>

namespace caelestia::shell::multimedia {

class ImageCache : public utils::FileCache {
public:
    using Read = QImage (*)(const QString& path, const QSize& bucket, Qt::AspectRatioMode mode);

    ~ImageCache() override;

    static ImageCache* instance();

    [[nodiscard]] static QSize bucketFor(const QSize& devicePixels);
    [[nodiscard]] static QString keyFor(const QString& path, const QSize& bucket, Qt::AspectRatioMode mode);

    QFuture<bool> store(
        const QString& key, const QString& path, const QSize& bucket, Qt::AspectRatioMode mode, Read read);

private:
    explicit ImageCache();

    QThreadPool m_newestFirst;
    int m_asked = 0;
};

} // namespace caelestia::shell::multimedia
