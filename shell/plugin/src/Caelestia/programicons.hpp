// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at QJsonDocument and JSON.parse, which keep all 16000 pictures of an icon theme in memory for the few dozen asked for
#pragma once

#include <memory>
#include <qfile.h>
#include <qhash.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <vector>

namespace caelestia::shell {

// The list that `muda-core app-icons` writes, { "section": { "key": "value" }, "name": "value" }, read where it lies on the disk
class ProgramIcons : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    using QObject::QObject;

    Q_INVOKABLE bool load(const QString& path);
    Q_INVOKABLE [[nodiscard]] QString find(const QString& section, const QString& key) const;

    struct Entry {
        QByteArrayView key;
        QByteArrayView value;
    };
    using Sections = QHash<QByteArray, std::vector<Entry>>;

private:
    std::unique_ptr<QFile> m_file;
    Sections m_sections;
};

} // namespace caelestia::shell
