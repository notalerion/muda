#include "appidentity.hpp"

#include <qregularexpression.h>
#include <qurl.h>

#include <algorithm>

namespace caelestia::shell::models {

using Qt::StringLiterals::operator""_s;

namespace {

int subsequenceScore(QStringView pattern, QStringView candidate) {
    if (pattern.isEmpty()) {
        return 1;
    }
    if (pattern.size() > candidate.size()) {
        return -1;
    }

    // Fast precheck: every char of pattern (Already lowercased) must appear in order
    qsizetype pi = 0;
    qsizetype firstMatch = -1;
    qsizetype prevMatch = -1;
    int score = 0;

    for (qsizetype ci = 0; ci < candidate.size() && pi < pattern.size(); ++ci) {
        const QChar c = candidate[ci].toLower();
        if (c == pattern[pi]) {
            if (firstMatch < 0) {
                firstMatch = ci;
            }
            // Bonus for word boundary match
            const bool boundary = (ci == 0) || !candidate[ci - 1].isLetterOrNumber()
                || (candidate[ci].isUpper() && candidate[ci - 1].isLower());
            // Bonus for consecutive match
            const bool consecutive = (prevMatch >= 0 && ci == prevMatch + 1);
            score += 16;
            if (boundary) {
                score += 12;
            }
            if (consecutive) {
                score += 14;
            }
            if (candidate[ci] == pattern[pi]) {
                score += 1;
            }
            prevMatch = ci;
            ++pi;
        }
    }

    if (pi < pattern.size()) {
        return -1;
    }

    // Reward tight span and early start (mirrors fzf scoring ranking)
    const qsizetype span = prevMatch - firstMatch + 1;
    score -= static_cast<int>(span - pattern.size()) * 2;
    score -= static_cast<int>(firstMatch);
    return std::max(score, 1);
}

int multiTokenScore(const QStringList& tokens, const QString& text) {
    int total = 0;
    for (const QString& tok : tokens) {
        const int s = subsequenceScore(tok, text);
        if (s < 0) {
            return -1;
        }
        total += s;
    }
    return total;
}

} // namespace

AppIdentity::AppIdentity(QObject* parent)
    : QObject(parent) {
    m_ownSettings = QVariantMap{
        { u"id"_s, u"muda-settings"_s },
        { u"name"_s, u"Settings"_s },
        { u"genericName"_s, u"Ajustes Configuración Definições Configurações Control panel"_s },
        { u"comment"_s, QString() },
        { u"icon"_s, u"preferences-system"_s },
        { u"categories"_s, QStringList{ u"Settings"_s } },
    };
}

QObjectList AppIdentity::desktopEntries() const {
    return m_desktopEntries;
}

void AppIdentity::setDesktopEntries(const QObjectList& entries) {
    if (m_desktopEntries == entries) {
        return;
    }

    m_desktopEntries = entries;
    m_desktopMetas.clear();
    m_metaByExactId.clear();
    m_metaByNormId.clear();
    m_metaByStem.clear();
    m_metaByWmClass.clear();

    m_desktopMetas.reserve(entries.size());
    for (QObject* obj : entries) {
        if (!obj) {
            continue;
        }
        DesktopMeta meta;
        meta.object = obj;
        meta.id = obj->property("id").toString();
        meta.normId = normalizeKey(meta.id);
        meta.stem = shortStem(meta.id);
        meta.name = obj->property("name").toString();
        meta.icon = obj->property("icon").toString();
        meta.comment = obj->property("comment").toString();
        meta.genericName = obj->property("genericName").toString();
        meta.execString = obj->property("execString").toString();
        meta.startupClass = obj->property("startupClass").toString();
        meta.keywords = obj->property("keywords").toStringList().join(u' ');
        meta.categories = obj->property("categories").toStringList();
        meta.runInTerminal = obj->property("runInTerminal").toBool();

        const qsizetype idx = m_desktopMetas.size();
        m_desktopMetas.push_back(meta);

        if (!meta.id.isEmpty() && !m_metaByExactId.contains(meta.id)) {
            m_metaByExactId.insert(meta.id, idx);
        }
        if (!meta.normId.isEmpty() && !m_metaByNormId.contains(meta.normId)) {
            m_metaByNormId.insert(meta.normId, idx);
        }
        if (!meta.stem.isEmpty() && !m_metaByStem.contains(meta.stem)) {
            m_metaByStem.insert(meta.stem, idx);
        }
        if (!meta.startupClass.isEmpty()) {
            const QString normWc = normalizeKey(meta.startupClass);
            if (!normWc.isEmpty() && !m_metaByWmClass.contains(normWc)) {
                m_metaByWmClass.insert(normWc, idx);
            }
        }
    }

    emit desktopEntriesChanged();
    bumpRevision();
}

int AppIdentity::revision() const {
    return m_revision;
}

void AppIdentity::setRoles(const QVariantMap& roles) {
    m_roles.clear();
    m_byDesktopId.clear();
    m_byWmClass.clear();
    m_byRole.clear();

    for (auto it = roles.cbegin(); it != roles.cend(); ++it) {
        const QString& roleKey = it.key();
        const QVariantMap src = it.value().toMap();
        RoleSpec spec;
        spec.name = src.value(u"name"_s).toString();
        spec.icon = src.value(u"icon"_s).toString();
        spec.desktopIds = src.value(u"desktopIds"_s).toStringList();
        spec.wmClasses = src.value(u"wmClasses"_s).toStringList();
        spec.preserveOriginal = src.value(u"preserveOriginal"_s).toBool();

        m_roles.insert(roleKey, spec);
        const QString normRole = normalizeKey(roleKey);
        if (!normRole.isEmpty()) {
            m_byRole.insert(normRole, roleKey);
        }
        for (const QString& did : std::as_const(spec.desktopIds)) {
            const QString k = normalizeKey(did);
            if (!k.isEmpty()) {
                m_byDesktopId.insert(k, roleKey);
            }
        }
        for (const QString& wc : std::as_const(spec.wmClasses)) {
            const QString k = normalizeKey(wc);
            if (!k.isEmpty()) {
                m_byWmClass.insert(k, roleKey);
            }
        }
    }

    bumpRevision();
}

void AppIdentity::setIconIndex(const QString& style, const QVariantMap& index, bool ready) {
    m_style = style;
    m_indexStyle = index.value(u"style"_s).toString();
    m_iconReady = ready;
    m_genericIcon = index.value(u"generic"_s).toString();

    auto fillHash = [](QHash<QString, QString>& dst, const QVariantMap& src) {
        dst.clear();
        dst.reserve(src.size());
        for (auto it = src.cbegin(); it != src.cend(); ++it) {
            dst.insert(it.key(), it.value().toString());
        }
    };

    fillHash(m_iconClasses, index.value(u"classes"_s).toMap());
    fillHash(m_icons, index.value(u"icons"_s).toMap());
    fillHash(m_iconApps, index.value(u"apps"_s).toMap());
    fillHash(m_iconIds, index.value(u"ids"_s).toMap());

    bumpRevision();
}

void AppIdentity::setOwnSettings(const QVariantMap& ownSettings) {
    m_ownSettings = ownSettings;
    bumpRevision();
}

QString AppIdentity::normalizeKey(const QString& id) {
    QString low = id.trimmed().toLower();
    if (low.endsWith(u".desktop"_s)) {
        low.chop(8);
    }
    return low;
}

QString AppIdentity::shortStem(const QString& id) {
    const QString n = normalizeKey(id);
    const qsizetype dot = n.lastIndexOf(u'.');
    return dot >= 0 ? n.sliced(dot + 1) : n;
}

QStringList AppIdentity::spellings(const QString& name) {
    static const QRegularExpression extRe(u"\\.(desktop|png|svgz?|xpm|ico|exe|appimage)$"_s);
    static const QRegularExpression verRe(u"[-_ ]v?\\d+(\\.\\d+)*$"_s);

    const QString low = name.trimmed().toLower();
    if (low.isEmpty()) {
        return {};
    }
    QString bare = low;
    bare.remove(extRe);
    const qsizetype slash = bare.lastIndexOf(u'/');
    const QString base = slash >= 0 ? bare.sliced(slash + 1) : bare;
    QString dashed = base;
    dashed.replace(u' ', u'-');
    const qsizetype dot = base.lastIndexOf(u'.');
    const QString afterDot = dot >= 0 ? base.sliced(dot + 1) : base;
    QString plain = base;
    plain.remove(verRe);

    QStringList out;
    out.reserve(6);
    for (const QString& cand : { low, bare, base, dashed, afterDot, plain }) {
        if (!cand.isEmpty() && !out.contains(cand)) {
            out.push_back(cand);
        }
    }
    return out;
}

QString AppIdentity::encodeFileUrl(const QString& path) const {
    if (path.isEmpty()) {
        return {};
    }
    if (const auto it = m_encodedUrlCache.constFind(path); it != m_encodedUrlCache.cend()) {
        return it.value();
    }
    const QStringList parts = path.split(u'/');
    QStringList encoded;
    encoded.reserve(parts.size());
    for (const QString& part : parts) {
        encoded.push_back(QString::fromUtf8(QUrl::toPercentEncoding(part)));
    }
    const QString url = u"file://"_s + encoded.join(u'/');
    if (m_encodedUrlCache.size() >= 1024) {
        m_encodedUrlCache.clear();
    }
    m_encodedUrlCache.insert(path, url);
    return url;
}

const AppIdentity::DesktopMeta* AppIdentity::lookupDesktopEntry(const QString& raw) const {
    if (raw.isEmpty()) {
        return nullptr;
    }
    if (const auto it = m_metaByExactId.constFind(raw); it != m_metaByExactId.cend()) {
        return &m_desktopMetas[it.value()];
    }
    const QString norm = normalizeKey(raw);
    if (const auto it = m_metaByNormId.constFind(norm); it != m_metaByNormId.cend()) {
        return &m_desktopMetas[it.value()];
    }
    if (const auto it = m_metaByWmClass.constFind(norm); it != m_metaByWmClass.cend()) {
        return &m_desktopMetas[it.value()];
    }
    if (const auto it = m_metaByStem.constFind(shortStem(norm)); it != m_metaByStem.cend()) {
        return &m_desktopMetas[it.value()];
    }
    const QString mappedId = idOf(raw);
    if (!mappedId.isEmpty()) {
        if (const auto it = m_metaByExactId.constFind(mappedId); it != m_metaByExactId.cend()) {
            return &m_desktopMetas[it.value()];
        }
        const QString mappedNorm = normalizeKey(mappedId);
        if (const auto it = m_metaByNormId.constFind(mappedNorm); it != m_metaByNormId.cend()) {
            return &m_desktopMetas[it.value()];
        }
    }
    return nullptr;
}

QString AppIdentity::idOf(const QString& windowClass) const {
    for (const QString& key : spellings(windowClass)) {
        if (const auto it = m_iconIds.constFind(key); it != m_iconIds.cend() && !it.value().isEmpty()) {
            return it.value();
        }
    }
    return {};
}

QString AppIdentity::classIcon(const QString& name) const {
    if (m_indexStyle != m_style || m_iconClasses.isEmpty() || name.contains(u'/') || name.contains(u':')) {
        return {};
    }
    for (const QString& key : spellings(name)) {
        if (const auto it = m_iconClasses.constFind(key); it != m_iconClasses.cend() && !it.value().isEmpty()) {
            return encodeFileUrl(it.value());
        }
    }
    return {};
}

QString AppIdentity::resolveIcon(const QString& name) const {
    const QString raw = name.trimmed();
    if (raw.isEmpty()) {
        return {};
    }
    if (raw.startsWith(u"http:"_s, Qt::CaseInsensitive) || raw.startsWith(u"https:"_s, Qt::CaseInsensitive)) {
        return {};
    }
    QString lookup = raw;
    if (raw.startsWith(u"image://icon/"_s)) {
        lookup = raw.sliced(13);
        const qsizetype q = lookup.indexOf(u'?');
        if (q >= 0) {
            lookup = lookup.first(q);
        }
        lookup = QUrl::fromPercentEncoding(lookup.toUtf8());
    } else if (raw.startsWith(u"image:"_s) || raw.startsWith(u"file:"_s) || raw.startsWith(u"qrc:"_s)
        || raw.startsWith(u"qs:"_s) || raw.startsWith(u"data:"_s)) {
        return raw;
    } else if (raw.startsWith(u'/')) {
        return encodeFileUrl(raw);
    }

    for (const QString& key : spellings(lookup)) {
        if (const auto it = m_icons.constFind(key); it != m_icons.cend() && !it.value().isEmpty()) {
            return encodeFileUrl(it.value());
        }
    }
    return {};
}

QString AppIdentity::resolveAppIcon(const QString& name) const {
    const QString raw = name.trimmed();
    if (raw.isEmpty()) {
        return {};
    }
    if (raw.startsWith(u'/') || raw.contains(u":/"_s)) {
        return resolveIcon(raw);
    }
    for (const QString& key : spellings(raw)) {
        if (const auto it = m_iconApps.constFind(key); it != m_iconApps.cend() && !it.value().isEmpty()) {
            return encodeFileUrl(it.value());
        }
    }
    if (!m_iconReady) {
        if (const DesktopMeta* meta = lookupDesktopEntry(raw); meta && !meta->icon.isEmpty() && meta->icon != raw) {
            const QString hit = resolveIcon(meta->icon);
            if (!hit.isEmpty()) {
                return hit;
            }
        }
    }
    static const QRegularExpression steamRe(u"^steam_app_(\\d+)$"_s, QRegularExpression::CaseInsensitiveOption);
    if (const auto m = steamRe.match(raw); m.hasMatch()) {
        const QString hit = resolveIcon(u"steam_icon_"_s + m.captured(1));
        return !hit.isEmpty() ? hit : resolveIcon(u"steam"_s);
    }
    const QString found = resolveIcon(raw);
    if (!found.isEmpty()) {
        return found;
    }
    static const QRegularExpression webRe(
        u"^(chrome|brave|vivaldi|msedge|chromium|crx)[-_]"_s, QRegularExpression::CaseInsensitiveOption);
    if (const auto m = webRe.match(raw); m.hasMatch()) {
        const QString b = m.captured(1).toLower();
        if (b == u"chrome"_s || b == u"crx"_s) {
            return resolveIcon(u"google-chrome"_s);
        }
        if (b == u"brave"_s) {
            return resolveIcon(u"brave-browser"_s);
        }
        if (b == u"vivaldi"_s) {
            return resolveIcon(u"vivaldi-stable"_s);
        }
        if (b == u"msedge"_s) {
            return resolveIcon(u"microsoft-edge"_s);
        }
        if (b == u"chromium"_s) {
            return resolveIcon(u"chromium"_s);
        }
    }
    return {};
}

QString AppIdentity::primaryDesktopId(const QString& roleKey, const RoleSpec& spec) const {
    if (spec.desktopIds.isEmpty()) {
        return {};
    }
    for (const QString& rawDid : spec.desktopIds) {
        const QString did = rawDid.trimmed();
        if (did.isEmpty()) {
            continue;
        }
        const QString normDid = normalizeKey(did);
        if (roleKey == u"settings"_s && normDid == u"muda-settings"_s) {
            return normDid;
        }
        if (m_metaByExactId.contains(did) || m_metaByNormId.contains(normDid)) {
            return normDid;
        }
    }
    return normalizeKey(spec.desktopIds.first());
}

bool AppIdentity::isPrimaryMatch(
    const QString& roleKey, const RoleSpec& spec, const QString& norm, const QString& entryNorm) const {
    const QString winner = primaryDesktopId(roleKey, spec);
    if (winner.isEmpty()) {
        return true;
    }
    if (norm == normalizeKey(roleKey)) {
        return true;
    }
    const QString winStem = shortStem(winner);
    if (norm == winner || entryNorm == winner || norm == winStem || entryNorm == winStem) {
        return true;
    }
    for (const QString& rawDid : spec.desktopIds) {
        const QString d = normalizeKey(rawDid);
        if (d.isEmpty() || d == winner) {
            continue;
        }
        if (norm == d || entryNorm == d || norm == shortStem(d)) {
            return false;
        }
    }
    return true;
}

QVariantMap AppIdentity::identity(const QString& appId) const {
    const QString raw = appId.trimmed();
    if (const auto it = m_identityCache.constFind(raw); it != m_identityCache.cend()) {
        return it.value();
    }

    const DesktopMeta* meta = lookupDesktopEntry(raw);
    const QString norm = normalizeKey(raw);
    const bool isOwn = (!meta && norm == u"muda-settings"_s);
    const QString origName = meta ? meta->name : (isOwn ? m_ownSettings.value(u"name"_s).toString() : raw);
    const QString origIcon = meta ? meta->icon : (isOwn ? m_ownSettings.value(u"icon"_s).toString() : QString());
    const QString entryNorm = meta ? meta->normId : QString();

    QString roleKey;
    if (!norm.isEmpty() && m_byDesktopId.contains(norm)) {
        roleKey = m_byDesktopId.value(norm);
    } else if (!entryNorm.isEmpty() && m_byDesktopId.contains(entryNorm)) {
        roleKey = m_byDesktopId.value(entryNorm);
    } else if (!norm.isEmpty() && m_byWmClass.contains(norm)) {
        roleKey = m_byWmClass.value(norm);
    } else if (!norm.isEmpty() && m_byRole.contains(norm)) {
        roleKey = m_byRole.value(norm);
    }

    if (!roleKey.isEmpty() && m_roles.contains(roleKey)) {
        const RoleSpec& spec = m_roles[roleKey];
        if (!spec.preserveOriginal && isPrimaryMatch(roleKey, spec, norm, entryNorm)) {
            const bool hasName = !spec.name.trimmed().isEmpty();
            const bool hasIcon = !spec.icon.trimmed().isEmpty();
            const QString nextName = hasName ? spec.name : origName;
            const QString nextIcon = hasIcon ? spec.icon : origIcon;
            QString iconPath = classIcon(raw);
            if (iconPath.isEmpty()) {
                iconPath = resolveIcon(nextIcon);
            }
            QVariantMap res{
                { u"role"_s, roleKey },
                { u"name"_s, nextName },
                { u"origName"_s, origName },
                { u"icon"_s, nextIcon },
                { u"iconPath"_s, iconPath },
                { u"overridden"_s, hasName || hasIcon },
            };
            if (m_identityCache.size() >= 512) {
                m_identityCache.clear();
            }
            m_identityCache.insert(raw, res);
            return res;
        }
    }

    QString iconPath = classIcon(raw);
    if (iconPath.isEmpty()) {
        iconPath = resolveIcon(origIcon);
    }
    QVariantMap res{
        { u"role"_s, QString() },
        { u"name"_s, origName },
        { u"origName"_s, origName },
        { u"icon"_s, origIcon },
        { u"iconPath"_s, iconPath },
        { u"overridden"_s, false },
    };
    if (m_identityCache.size() >= 512) {
        m_identityCache.clear();
    }
    m_identityCache.insert(raw, res);
    return res;
}

QString AppIdentity::formatTitle(const QString& appId, const QString& rawTitle) const {
    const QString title = rawTitle.trimmed();
    const QVariantMap ident = identity(appId);
    const QString identName = ident.value(u"name"_s).toString();
    if (title.isEmpty()) {
        return identName;
    }
    const QString roleKey = ident.value(u"role"_s).toString();
    const bool overridden = ident.value(u"overridden"_s).toBool();
    if (!overridden || identName.isEmpty() || roleKey.isEmpty() || !m_roles.contains(roleKey)) {
        return title;
    }
    const RoleSpec& spec = m_roles[roleKey];
    if (spec.name.trimmed().isEmpty()) {
        return title;
    }

    QStringList candidates;
    auto addCand = [&candidates](const QString& s) {
        const QString t = s.trimmed();
        if (t.size() >= 3 && !candidates.contains(t)) {
            candidates.push_back(t);
        }
    };
    addCand(ident.value(u"origName"_s).toString());
    addCand(shortStem(appId));
    for (const QString& wc : spec.wmClasses) {
        const QString clean = wc.trimmed();
        const qsizetype dot = clean.lastIndexOf(u'.');
        addCand(dot >= 0 ? clean.sliced(dot + 1) : clean);
    }
    for (const QString& did : spec.desktopIds) {
        addCand(shortStem(did));
    }

    const QString lowerTitle = title.toLower();
    const QStringList seps{ u" \u2014 "_s, u" \u2013 "_s, u" - "_s };
    for (const QString& cand : candidates) {
        const QString lc = cand.toLower();
        if (lowerTitle == lc) {
            return identName;
        }
        for (const QString& sep : seps) {
            const QString suffix = sep + lc;
            if (lowerTitle.endsWith(suffix)) {
                return title.first(title.size() - lc.size()) + identName;
            }
        }
    }
    return title;
}

QVariantMap AppIdentity::formatEntry(QObject* entry) const {
    if (!entry) {
        return {};
    }
    static const QRegularExpression catSplitRe(u"[ ,;]+"_s);

    const QString id = entry->property("id").toString();
    const QVariantMap ident = identity(id);
    const QVariant catVar = entry->property("categories");
    QStringList cats;
    if (catVar.typeId() == QMetaType::QStringList) {
        for (const QString& c : catVar.toStringList()) {
            if (!c.isEmpty()) {
                cats.push_back(c);
            }
        }
    } else {
        cats = catVar.toString().split(catSplitRe, Qt::SkipEmptyParts);
    }

    return QVariantMap{
        { u"id"_s, id },
        { u"name"_s, ident.value(u"name"_s).toString() },
        { u"rawName"_s, entry->property("name").toString() },
        { u"comment"_s, entry->property("comment").toString() },
        { u"icon"_s, ident.value(u"icon"_s).toString() },
        { u"iconPath"_s, ident.value(u"iconPath"_s).toString() },
        { u"role"_s, ident.value(u"role"_s).toString() },
        { u"overridden"_s, ident.value(u"overridden"_s).toBool() },
        { u"genericName"_s, entry->property("genericName").toString() },
        { u"categories"_s, cats },
        { u"frequency"_s, entry->property("frequency").toUInt() },
    };
}

QVariantMap AppIdentity::formatOwnSettings() const {
    const QString id = m_ownSettings.value(u"id"_s).toString();
    const QVariantMap ident = identity(id);
    return QVariantMap{
        { u"id"_s, id },
        { u"name"_s, ident.value(u"name"_s).toString() },
        { u"rawName"_s, m_ownSettings.value(u"name"_s).toString() },
        { u"comment"_s, m_ownSettings.value(u"comment"_s).toString() },
        { u"icon"_s, ident.value(u"icon"_s).toString() },
        { u"iconPath"_s, ident.value(u"iconPath"_s).toString() },
        { u"role"_s, ident.value(u"role"_s).toString() },
        { u"overridden"_s, ident.value(u"overridden"_s).toBool() },
        { u"genericName"_s, m_ownSettings.value(u"genericName"_s).toString() },
        { u"categories"_s, m_ownSettings.value(u"categories"_s).toStringList() },
        { u"frequency"_s, 0U },
    };
}

QVariantList AppIdentity::formatEntries(const QObjectList& appEntries) const {
    if (m_cachedEntriesRev == m_revision && m_cachedAppList == appEntries) {
        return m_cachedEntries;
    }

    QVariantList all;
    all.reserve(appEntries.size() + 1);
    m_cachedEntryIndexById.clear();
    m_cachedEntryIndexById.reserve(appEntries.size() + 1);

    bool hasOwnSettings = false;
    for (QObject* e : appEntries) {
        if (!e) {
            continue;
        }
        const QVariantMap formatted = formatEntry(e);
        const QString id = formatted.value(u"id"_s).toString();
        if (normalizeKey(id) == u"muda-settings"_s) {
            hasOwnSettings = true;
        }
        m_cachedEntryIndexById.insert(id, static_cast<int>(all.size()));
        all.push_back(formatted);
    }

    if (!hasOwnSettings) {
        const QVariantMap own = formatOwnSettings();
        m_cachedEntryIndexById.insert(own.value(u"id"_s).toString(), static_cast<int>(all.size()));
        all.push_back(own);
    }

    m_cachedAppList = appEntries;
    m_cachedEntriesRev = m_revision;
    m_cachedEntries = all;
    return m_cachedEntries;
}

QStringList AppIdentity::searchIds(
    const QString& query, const QObjectList& appEntries, const QString& specialPrefix) const {
    const QString q = query.trimmed();
    if (q.isEmpty()) {
        QStringList ids;
        ids.reserve(appEntries.size());
        for (QObject* e : appEntries) {
            if (e) {
                ids.push_back(e->property("id").toString());
            }
        }
        return ids;
    }

    QString effQuery = q;
    char fieldMode = 'n';
    bool terminalOnly = false;
    if (!specialPrefix.isEmpty() && q.size() > specialPrefix.size() + 2 && q.startsWith(specialPrefix)
        && q[specialPrefix.size() + 1] == u' ') {
        const QChar code = q[specialPrefix.size()];
        if (code == u'i' || code == u'c' || code == u'd' || code == u'e' || code == u'w' || code == u'g'
            || code == u'k' || code == u't') {
            fieldMode = static_cast<char>(code.unicode());
            if (code == u't') {
                terminalOnly = true;
            }
            effQuery = q.sliced(specialPrefix.size() + 2).trimmed();
        }
    }

    static const QRegularExpression wsRe(u"\\s+"_s);
    const QStringList tokens = effQuery.toLower().split(wsRe, Qt::SkipEmptyParts);

    struct ScoredHit {
        QString id;
        int score;
        qsizetype trimLen;
    };
    QList<ScoredHit> hits;
    hits.reserve(appEntries.size());

    for (QObject* e : appEntries) {
        if (!e) {
            continue;
        }
        if (terminalOnly) {
            QObject* rawEntry = e->property("entry").value<QObject*>();
            QObject* target = rawEntry ? rawEntry : e;
            if (!target->property("runInTerminal").toBool()) {
                continue;
            }
        }

        const QString name = e->property("name").toString();
        QString primary;
        switch (fieldMode) {
        case 'i': primary = e->property("id").toString() + u' ' + name; break;
        case 'c': primary = e->property("categories").toString() + u' ' + name; break;
        case 'd': primary = e->property("comment").toString() + u' ' + name; break;
        case 'e': primary = e->property("execString").toString() + u' ' + name; break;
        case 'w': primary = e->property("startupClass").toString() + u' ' + name; break;
        case 'g': primary = e->property("genericName").toString() + u' ' + name; break;
        case 'k': primary = e->property("keywords").toString() + u' ' + name; break;
        default: primary = name; break;
        }

        const int score = tokens.isEmpty() ? 1 : multiTokenScore(tokens, primary);
        if (score > 0) {
            hits.push_back(ScoredHit{
                e->property("id").toString(),
                score,
                primary.trimmed().size(),
            });
        }
    }

    std::ranges::stable_sort(hits, [](const ScoredHit& a, const ScoredHit& b) {
        if (a.score != b.score) {
            return a.score > b.score;
        }
        return a.trimLen < b.trimLen;
    });

    QStringList out;
    out.reserve(hits.size());
    for (const ScoredHit& h : hits) {
        out.push_back(h.id);
    }
    return out;
}

QVariantList AppIdentity::search(
    const QString& query, const QObjectList& appEntries, const QString& specialPrefix) const {
    const QVariantList entries = formatEntries(appEntries);
    const QString q = query.trimmed();
    if (q.isEmpty()) {
        return entries;
    }

    const QString ql = q.toLower();
    QSet<QString> seen;
    QVariantList out;

    for (const QVariant& v : entries) {
        const QVariantMap item = v.toMap();
        if (!item.value(u"overridden"_s).toBool()) {
            continue;
        }
        const QString id = item.value(u"id"_s).toString();
        const QString name = item.value(u"name"_s).toString().toLower();
        const QString role = item.value(u"role"_s).toString().toLower();
        const QString stem = shortStem(id);
        if (name.contains(ql) || role.contains(ql) || stem.contains(ql)) {
            seen.insert(id);
            out.push_back(item);
        }
    }

    if (ql.size() > 1) {
        for (const QVariant& v : entries) {
            const QVariantMap item = v.toMap();
            const QString id = item.value(u"id"_s).toString();
            if (normalizeKey(id) == u"muda-settings"_s) {
                if (!seen.contains(id)) {
                    const QString hay = (item.value(u"name"_s).toString() + u' '
                                            + m_ownSettings.value(u"genericName"_s).toString())
                                            .toLower();
                    const QStringList words = hay.split(u' ', Qt::SkipEmptyParts);
                    const bool hit = std::ranges::any_of(words, [&ql](const QString& w) {
                        return w.startsWith(ql);
                    });
                    if (hit) {
                        seen.insert(id);
                        out.prepend(item);
                    }
                }
                break;
            }
        }
    }

    QString effQuery = q;
    char fieldMode = 'n'; // name
    bool terminalOnly = false;
    if (!specialPrefix.isEmpty() && q.size() > specialPrefix.size() + 2 && q.startsWith(specialPrefix)
        && q[specialPrefix.size() + 1] == u' ') {
        const QChar code = q[specialPrefix.size()];
        if (code == u'i' || code == u'c' || code == u'd' || code == u'e' || code == u'w' || code == u'g'
            || code == u'k' || code == u't') {
            fieldMode = static_cast<char>(code.unicode());
            if (code == u't') {
                terminalOnly = true;
            }
            effQuery = q.sliced(specialPrefix.size() + 2).trimmed();
        }
    }

    static const QRegularExpression wsRe(u"\\s+"_s);
    const QStringList tokens = effQuery.toLower().split(wsRe, Qt::SkipEmptyParts);

    struct ScoredHit {
        QString id;
        int score;
        qsizetype trimLen;
        QObject* rawObj;
    };
    QList<ScoredHit> hits;
    hits.reserve(appEntries.size());

    for (QObject* e : appEntries) {
        if (!e) {
            continue;
        }
        QObject* rawEntry = e->property("entry").value<QObject*>();
        QObject* target = rawEntry ? rawEntry : e;
        if (terminalOnly && !target->property("runInTerminal").toBool()) {
            continue;
        }

        const QString name = e->property("name").toString();
        QString primary;
        switch (fieldMode) {
        case 'i': primary = e->property("id").toString() + u' ' + name; break;
        case 'c': primary = e->property("categories").toString() + u' ' + name; break;
        case 'd': primary = e->property("comment").toString() + u' ' + name; break;
        case 'e': primary = e->property("execString").toString() + u' ' + name; break;
        case 'w': primary = e->property("startupClass").toString() + u' ' + name; break;
        case 'g': primary = e->property("genericName").toString() + u' ' + name; break;
        case 'k': primary = e->property("keywords").toString() + u' ' + name; break;
        default: primary = name; break;
        }

        const int score = tokens.isEmpty() ? 1 : multiTokenScore(tokens, primary);
        if (score > 0) {
            hits.push_back(ScoredHit{
                e->property("id").toString(),
                score,
                primary.trimmed().size(),
                target,
            });
        }
    }

    std::ranges::stable_sort(hits, [](const ScoredHit& a, const ScoredHit& b) {
        if (a.score != b.score) {
            return a.score > b.score;
        }
        return a.trimLen < b.trimLen;
    });

    for (const ScoredHit& h : hits) {
        if (seen.contains(h.id)) {
            continue;
        }
        seen.insert(h.id);
        if (const auto it = m_cachedEntryIndexById.constFind(h.id); it != m_cachedEntryIndexById.cend()) {
            out.push_back(entries[it.value()]);
        } else {
            out.push_back(formatEntry(h.rawObj));
        }
    }

    return out;
}

QString AppIdentity::desktopId(const QString& windowClass) const {
    const DesktopMeta* meta = lookupDesktopEntry(windowClass);
    return meta ? meta->id : QString();
}

QString AppIdentity::iconFor(const QString& appId) const {
    const QString raw = appId.trimmed();
    if (raw.startsWith(u'/') || raw.startsWith(u"file:"_s) || raw.startsWith(u"image:"_s)
        || raw.startsWith(u"qrc:"_s) || raw.startsWith(u"qs:"_s) || raw.startsWith(u"data:"_s)) {
        return resolveIcon(raw);
    }
    const QString identPath = identity(raw).value(u"iconPath"_s).toString();
    if (!identPath.isEmpty()) {
        return identPath;
    }
    const QString appPath = resolveAppIcon(raw);
    if (!appPath.isEmpty()) {
        return appPath;
    }
    return encodeFileUrl(m_genericIcon);
}

void AppIdentity::bumpRevision() {
    m_identityCache.clear();
    m_encodedUrlCache.clear();
    m_cachedEntriesRev = -1;
    ++m_revision;
    emit revisionChanged();
}

} // namespace caelestia::shell::models
