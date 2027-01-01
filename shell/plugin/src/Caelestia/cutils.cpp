#include "cutils.hpp"

#include <cstdio>

#include <qfileinfo.h>
#include <qloggingcategory.h>
#include <qmetaobject.h>
#include <qprocess.h>
#include <qqmlengine.h>
#include <qregularexpression.h>
#include <qtemporaryfile.h>
#include <qtextcursor.h>
#include <qtextdocument.h>
#include <qtextlayout.h>
#include <qtextobject.h>

#include <caelestia/utils/components.hpp>

#include "util/metaenum.hpp"

namespace {

Q_LOGGING_CATEGORY(lcCUtils, "caelestia.cutils", QtInfoMsg)

} // namespace

namespace caelestia::shell {

using Qt::StringLiterals::operator""_s;
using Qt::StringLiterals::operator""_sv;

void CUtils::dependency(const QVariant& value) {
    Q_UNUSED(value);
}

void CUtils::tidy() {
    if (auto* const engine = qmlEngine(this)) {
        engine->collectGarbage();
        engine->trimComponentCache();
    }
}

bool CUtils::matchesGlob(const QString& text, const QString& pattern, bool caseSensitive) {
    const auto re = QRegularExpression::fromWildcard(pattern, caseSensitive ? Qt::CaseSensitive : Qt::CaseInsensitive);
    return re.match(text).hasMatch();
}

QString CUtils::elideMarkdown(const QString& markdown, const QFont& font, qreal width) {
    QTextDocument source;
    source.setMarkdown(markdown);

    QTextDocument line;
    line.setDefaultFont(font);
    line.setDocumentMargin(0);

    QTextCursor cursor(&line);
    for (auto block = source.begin(); block.isValid(); block = block.next()) {
        if (!line.isEmpty())
            cursor.insertText(u" "_s, {});

        for (auto it = block.begin(); !it.atEnd(); ++it) {
            const auto fragment = it.fragment();
            auto format = fragment.charFormat();
            if (format.isImageFormat())
                continue;

            format.clearProperty(QTextFormat::FontSizeAdjustment);
            cursor.insertText(fragment.text().replace(QChar::LineSeparator, u' '), format);
        }
    }

    if (line.isEmpty() || line.idealWidth() <= width)
        return line.toHtml();

    auto option = line.defaultTextOption();
    option.setWrapMode(QTextOption::WrapAnywhere);
    line.setDefaultTextOption(option);
    line.setTextWidth(qMax(0.0, width));
    // Forces a layout
    line.size();

    cursor.setPosition(line.firstBlock().layout()->lineAt(0).textLength());
    cursor.movePosition(QTextCursor::End, QTextCursor::KeepAnchor);
    cursor.removeSelectedText();
    line.setTextWidth(-1);

    while (!cursor.atStart()) {
        cursor.insertText(u"\u2026"_s, cursor.charFormat());
        if (line.idealWidth() <= width)
            return line.toHtml();

        // Remove the ellipsis and the character before it
        cursor.movePosition(QTextCursor::PreviousCharacter, QTextCursor::KeepAnchor, 2);
        cursor.removeSelectedText();
    }

    return {};
}

bool CUtils::copyFile(const QUrl& source, const QUrl& target, bool overwrite) {
    if (!source.isLocalFile()) {
        qCWarning(lcCUtils) << "copyFile: source" << source << "is not a local file";
        return false;
    }
    if (!target.isLocalFile()) {
        qCWarning(lcCUtils) << "copyFile: target" << target << "is not a local file";
        return false;
    }

    const QString to = target.toLocalFile();
    const QString same = QFileInfo(source.toLocalFile()).canonicalFilePath();
    if (!same.isEmpty() && same == QFileInfo(to).canonicalFilePath())
        return true;
    if (!overwrite)
        return QFile::copy(source.toLocalFile(), to);

    QFile from(source.toLocalFile());
    QTemporaryFile beside(to + QStringLiteral(".XXXXXX"));
    if (!from.open(QIODevice::ReadOnly) || !beside.open()) {
        qCWarning(lcCUtils) << "copyFile:" << from.errorString() << beside.errorString();
        return false;
    }
    while (!from.atEnd()) {
        const QByteArray part = from.read(1 << 20);
        if (part.isEmpty() || beside.write(part) != part.size()) {
            qCWarning(lcCUtils) << "copyFile:" << from.errorString() << beside.errorString();
            return false;
        }
    }
    if (!beside.flush() || !beside.setPermissions(from.permissions()) ||
        std::rename(QFile::encodeName(beside.fileName()).constData(), QFile::encodeName(to).constData()) != 0) {
        qCWarning(lcCUtils) << "copyFile: could not put the copy in place of" << to;
        return false;
    }
    beside.setAutoRemove(false);
    return true;
}

bool CUtils::deleteFile(const QUrl& path) {
    if (!path.isLocalFile()) {
        qCWarning(lcCUtils) << "deleteFile: path" << path << "is not a local file";
        return false;
    }

    return QFile::remove(path.toLocalFile());
}

QString CUtils::toLocalFile(const QUrl& url) {
    if (!url.isLocalFile()) {
        qCWarning(lcCUtils) << "toLocalFile: given url is not a local file" << url;
        return {};
    }

    return url.toLocalFile();
}

qreal CUtils::clamp(qreal value, qreal min, qreal max) {
    return qBound(min, value, max);
}

QString CUtils::enumToString(QObject* target, const QString& property, const QVariant& value) {
    if (!target) {
        qCWarning(lcCUtils) << "enumToString: a target is required";
        return {};
    }

    const auto* meta = target->metaObject();
    const auto index = meta->indexOfProperty(property.toUtf8().constData());
    if (index < 0) {
        qCWarning(lcCUtils) << "enumToString:" << target << "has no property" << property;
        return {};
    }

    const auto prop = meta->property(index);
    const auto metaEnum = prop.isEnumType() ? prop.enumerator() : util::metaEnumFor(prop.metaType());
    if (!metaEnum.isValid() || metaEnum.is64Bit()) {
        qCWarning(lcCUtils) << "enumToString: property" << property << "of" << target << "is not a supported enum";
        return {};
    }

    const auto val = value.isValid() ? value : prop.read(target);
    const auto* key = util::enumKeyFor(metaEnum, val);
    if (!key) {
        qCWarning(lcCUtils, "enumToString: no enumerator of %s::%s has the value %lld", metaEnum.scope(),
            metaEnum.name(), val.toLongLong());
        return {};
    }

    return QString::fromUtf8(key);
}

#ifndef CAELESTIA_VERSION
#define CAELESTIA_VERSION ""
#endif

QString CUtils::version() {
    return QStringLiteral(CAELESTIA_VERSION);
}

QString CUtils::cliVersion() {
    return caelestia::utils::installedComponents().value(u"caelestia-cli"_sv).version;
}

QString CUtils::libVersion() {
    return caelestia::utils::installedComponents().value(u"caelestia-lib"_sv).version;
}

QString CUtils::quickshellVersion() {
    if (!m_quickshellVersionRequested) {
        m_quickshellVersionRequested = true;
        fetchQuickshellVersion();
    }

    return m_quickshellVersion;
}

void CUtils::fetchQuickshellVersion() {
    auto* const proc = new QProcess(this);
    proc->setStandardErrorFile(QProcess::nullDevice());

    QObject::connect(proc, &QProcess::errorOccurred, this, [proc](QProcess::ProcessError error) {
        qCWarning(lcCUtils) << "Failed to get quickshell version:" << proc->errorString();
        if (error == QProcess::FailedToStart)
            proc->deleteLater();
    });
    QObject::connect(proc, &QProcess::finished, this, [this, proc] {
        // e.g. "Quickshell 0.3.0 (revision ...)"
        m_quickshellVersion = QString::fromUtf8(proc->readAllStandardOutput()).section(u' ', 1, 1).trimmed();
        emit quickshellVersionChanged();
        proc->deleteLater();
    });

    proc->start(u"quickshell"_s, { u"--version"_s });
}

QString CUtils::qtVersion() {
    return QStringLiteral(QT_VERSION_STR);
}

} // namespace caelestia::shell
