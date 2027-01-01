// SPDX-License-Identifier: GPL-3.0-or-later
// New: see programicons.hpp
#include "programicons.hpp"

#include <algorithm>
#include <optional>
#include <qjsonarray.h>
#include <qjsondocument.h>

namespace caelestia::shell {

namespace {

using Entry = ProgramIcons::Entry;
using Sections = ProgramIcons::Sections;

class Reader {
public:
    explicit Reader(QByteArrayView text)
        : m_text(text) {}

    std::optional<Sections> list() {
        Sections sections;
        const bool whole = members([&](QByteArrayView name) {
            if (peek() != '{')
                return entry(name, sections[""]);
            auto& section = sections[name.toByteArray()];
            return members([&](QByteArrayView key) {
                return entry(key, section);
            });
        });
        if (!whole || peek() != '\0')
            return std::nullopt;
        for (auto& section : sections) {
            std::ranges::sort(section, {}, &Entry::key);
            section.shrink_to_fit();
        }
        return sections;
    }

private:
    char peek() {
        while (m_at < m_text.size() && QByteArrayView(" \t\r\n").contains(m_text[m_at]))
            ++m_at;
        return m_at < m_text.size() ? m_text[m_at] : '\0';
    }

    bool take(char wanted) {
        if (peek() != wanted)
            return false;
        ++m_at;
        return true;
    }

    std::optional<QByteArrayView> rawString() {
        if (!take('"'))
            return std::nullopt;
        const auto start = m_at;
        for (; m_at < m_text.size(); ++m_at) {
            if (m_text[m_at] == '\\')
                ++m_at;
            else if (m_text[m_at] == '"')
                return m_text.sliced(start, m_at++ - start);
        }
        return std::nullopt;
    }

    bool entry(QByteArrayView key, std::vector<Entry>& into) {
        const auto value = rawString();
        if (value)
            into.push_back({ key, *value });
        return value.has_value();
    }

    template <typename Member> bool members(Member member) {
        if (!take('{'))
            return false;
        if (take('}'))
            return true;
        do {
            const auto name = rawString();
            if (!name || !take(':') || !member(*name))
                return false;
        } while (take(','));
        return take('}');
    }

    QByteArrayView m_text;
    qsizetype m_at = 0;
};

QByteArray written(const QString& key) {
    return key.toUtf8().replace('\\', "\\\\").replace('"', "\\\"");
}

QString read(QByteArrayView value) {
    if (!value.contains('\\'))
        return QString::fromUtf8(value);
    return QJsonDocument::fromJson("[\"" + value.toByteArray() + "\"]").array().at(0).toString();
}

} // namespace

bool ProgramIcons::load(const QString& path) {
    auto file = std::make_unique<QFile>(path);
    if (!file->open(QIODevice::ReadOnly) || file->size() == 0)
        return false;
    const auto* const text = file->map(0, file->size());
    if (!text)
        return false;
    auto sections = Reader(QByteArrayView(text, file->size())).list();
    if (!sections || !sections->contains("icons") || !sections->contains("apps") || !sections->contains("ids"))
        return false;
    m_sections = std::move(*sections);
    m_file = std::move(file);
    return true;
}

QString ProgramIcons::find(const QString& section, const QString& key) const {
    const auto entries = m_sections.constFind(section.toUtf8());
    if (entries == m_sections.cend())
        return {};
    const auto wanted = written(key);
    const auto found = std::ranges::lower_bound(*entries, QByteArrayView(wanted), {}, &Entry::key);
    return found != entries->cend() && found->key == wanted ? read(found->value) : QString();
}

} // namespace caelestia::shell
