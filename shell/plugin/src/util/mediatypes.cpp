#include "util/mediatypes.hpp"

#include <qimagereader.h>
#include <qmediaformat.h>
#include <qmimedatabase.h>
#include <qmimetype.h>
#include <qset.h>

namespace util::media {

using Qt::StringLiterals::operator""_s;

namespace {

struct VideoTypes {
    QSet<QString> mimeTypes;
    QStringList globs;
};

// supportedFileFormats() would load FFmpeg and keep the video decoders open: https://doc.qt.io/qt-6/qmediaformat.html
QList<QMimeType> knownMimeTypes() {
    QList<QMimeType> types;
    for (int format = 0; format <= QMediaFormat::LastFileFormat; ++format)
        types << QMediaFormat(static_cast<QMediaFormat::FileFormat>(format)).mimeType();
    return types;
}

const VideoTypes& videoTypes() {
    static const VideoTypes k_types = [] {
        VideoTypes types;
        for (const auto& mimeType : knownMimeTypes()) {
            if (!mimeType.name().startsWith(u"video/"))
                continue;

            types.mimeTypes << mimeType.name();
            types.globs << mimeType.globPatterns();
        }
        return types;
    }();
    return k_types;
}

} // namespace

bool isImage(const QString& path) {
    return QImageReader(path).canRead();
}

bool isVideo(const QString& path) {
    static const QMimeDatabase k_db;
    return videoTypes().mimeTypes.contains(k_db.mimeTypeForFile(path).name());
}

QStringList imageGlobs() {
    static const QStringList k_globs = [] {
        QStringList globs;
        const auto formats = QImageReader::supportedImageFormats();
        for (const auto& format : formats)
            globs << u"*."_s + QString::fromUtf8(format);
        return globs;
    }();
    return k_globs;
}

QStringList videoGlobs() {
    return videoTypes().globs;
}

} // namespace util::media
