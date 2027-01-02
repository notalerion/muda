// SPDX-License-Identifier: GPL-3.0-or-later
// New: see storedpicture.hpp
#include "storedpicture.hpp"

#include <algorithm>
#include <array>
#include <cstring>
#include <private/qsgcompressedtexture_p.h>
#include <private/qtexturefilereader_p.h>
#include <qfile.h>
#include <qqmlengine.h>
#include <qquickimageprovider.h>

namespace caelestia::shell::multimedia {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr std::array<quint8, 12> k_ktxMagic = { 0xAB, 'K', 'T', 'X', ' ', '1', '1', 0xBB, '\r', '\n', 0x1A, '\n' };

bool probeKtxHeader(const QString& path, QSize* outSize, int* outBytes) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const qint64 fileSize = file.size();
    if (fileSize <= 68)
        return false;
    quint8 hdr[64];
    if (file.read(reinterpret_cast<char*>(hdr), sizeof(hdr)) != sizeof(hdr))
        return false;
    if (std::memcmp(hdr, k_ktxMagic.data(), k_ktxMagic.size()) != 0)
        return false;
    quint32 endian = 0, w = 0, h = 0;
    std::memcpy(&endian, hdr + 12, 4);
    std::memcpy(&w, hdr + 36, 4);
    std::memcpy(&h, hdr + 40, 4);
    if (endian != 0x04030201u || w == 0 || h == 0)
        return false;
    *outSize = QSize(static_cast<int>(w), static_cast<int>(h));
    *outBytes = static_cast<int>(std::min<qint64>(fileSize, 0x7fffffffLL));
    return true;
}

class StoredTexture : public QQuickTextureFactory {
public:
    StoredTexture(QString path, QSize size, int byteCount)
        : m_path(std::move(path))
        , m_size(size)
        , m_byteCount(byteCount) {}

    QSGTexture* createTexture(QQuickWindow* window) const override {
        QFile file(m_path);
        if (!file.open(QIODevice::ReadOnly))
            return nullptr;
        const auto data = QTextureFileReader(&file, m_path).read();
        return data.isValid() ? QSGCompressedTextureFactory(data).createTexture(window) : nullptr;
    }

    QSize textureSize() const override { return m_size; }

    int textureByteCount() const override { return m_byteCount; }

private:
    QString m_path;
    QSize m_size;
    int m_byteCount;
};

class StoredPictures : public QQuickImageProvider {
public:
    StoredPictures()
        : QQuickImageProvider(Texture) {}

    QQuickTextureFactory* requestTexture(const QString& id, QSize* size, const QSize&) override {
        const QString path = QUrl::fromPercentEncoding(id.toUtf8());
        QSize texSize;
        int byteCount = 0;
        if (!probeKtxHeader(path, &texSize, &byteCount)) {
            QFile fallback(path);
            if (!fallback.open(QIODevice::ReadOnly))
                return nullptr;
            const auto data = QTextureFileReader(&fallback, path).read();
            if (!data.isValid())
                return nullptr;
            texSize = data.size();
            byteCount = static_cast<int>(std::min<qint64>(fallback.size(), 0x7fffffffLL));
        }
        *size = texSize;
        return new StoredTexture(path, texSize, byteCount);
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
