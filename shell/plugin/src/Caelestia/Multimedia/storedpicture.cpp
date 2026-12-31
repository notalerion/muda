// SPDX-License-Identifier: GPL-3.0-or-later
// New: see storedpicture.hpp
#include "storedpicture.hpp"

#include <memory>
#include <private/qsgcompressedtexture_p.h>
#include <private/qtexturefilereader_p.h>
#include <qfile.h>
#include <qmutex.h>
#include <qqmlengine.h>
#include <qquickimageprovider.h>

namespace caelestia::shell::multimedia {

using Qt::StringLiterals::operator""_s;

namespace {

class StoredTexture : public QQuickTextureFactory {
public:
    StoredTexture(std::unique_ptr<QFile> file, QSize size)
        : m_file(std::move(file))
        , m_size(size) {}

    static QTextureFileData read(QFile& file) {
        return file.seek(0) ? QTextureFileReader(&file, file.fileName()).read() : QTextureFileData();
    }

    QSGTexture* createTexture(QQuickWindow* window) const override {
        const QMutexLocker lock(&m_reading);
        const auto data = read(*m_file);
        return data.isValid() ? QSGCompressedTextureFactory(data).createTexture(window) : nullptr;
    }

    QSize textureSize() const override { return m_size; }

    int textureByteCount() const override { return static_cast<int>(m_file->size()); }

private:
    mutable QMutex m_reading;
    std::unique_ptr<QFile> m_file;
    QSize m_size;
};

class StoredPictures : public QQuickImageProvider {
public:
    StoredPictures()
        : QQuickImageProvider(Texture) {}

    QQuickTextureFactory* requestTexture(const QString& id, QSize* size, const QSize& /*wanted*/) override {
        auto file = std::make_unique<QFile>(QUrl::fromPercentEncoding(id.toUtf8()));
        if (!file->open(QIODevice::ReadOnly))
            return nullptr;
        const auto data = StoredTexture::read(*file);
        if (!data.isValid())
            return nullptr;
        *size = data.size();
        return new StoredTexture(std::move(file), data.size());
    }
};

} // namespace

QUrl storedPicture(QQmlEngine* engine, const QUrl& file) {
    if (!engine || !file.isLocalFile())
        return file;
    const auto name = u"stored"_s;
    if (!engine->imageProvider(name))
        engine->addImageProvider(name, new StoredPictures);
    return QUrl(u"image://stored/"_s + QString::fromLatin1(QUrl::toPercentEncoding(file.toLocalFile())));
}

} // namespace caelestia::shell::multimedia
