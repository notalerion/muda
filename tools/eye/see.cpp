// What a person would read on the screen, asked from the running shell: every visible text with its place, and which of
// them are cut or lie over each other. Only the eye loads it (tools/eye/see), through Qt's own way for plugins
// (QT_QPA_GENERIC_PLUGINS=muda-see); nothing of it is in Muda.
// New: GammaRay and Qt's QML debugger look into items too, but need a client with a window and private headers of one Qt.
//
// A connection to $XDG_RUNTIME_DIR/see-PID gets one JSON: { texts: [{ window, text, x, y, w, h, files }], faults: [{ kind, text, over, x, y, files }], covered: [{ text, by, files }], parts: ["FILE < ITS MAKER < ..."], pictures: [SOURCE], moving: ["CLASS PROPERTY FILE < ..."], layers: [{ mb, w, h, files }] }
// parts: the files of all that is painted, pictures: what the painted items show (wallpaper, icons).
// moving: each animation that runs, seen or not: one of them keeps every window asking for frames.
// layers: each picture that an item keeps of itself or of another for an effect, by its size on the screen, hidden windows too.
// files: where the text was written, then who uses that piece, inside to outside.
#include <QGenericPlugin>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSet>
#include <algorithm>
#include <cmath>

namespace {
struct Seen {
    QRectF box; // of the letters, in the window
    QString text;
    QJsonArray files;
    bool words; // no sign of an icon font, not turned
};

struct Walk {
    QString window;
    QList<Seen> seen;
    QJsonArray faults, covered;
    QSet<QString> parts, pictures;

    static QJsonArray files(QQuickItem* item) {
        QJsonArray out;
        for (auto* i = item; i && out.size() < 8; i = i->parentItem())
            if (const auto* c = qmlContext(i)) {
                const auto f = c->baseUrl().toString();
                if (!f.isEmpty() && !out.contains(f))
                    out.append(f);
            }
        return out;
    }

    static QString makers(QQuickItem* item) {
        QStringList out;
        for (const auto* c = qmlContext(item); c; c = c->parentContext())
            if (const auto f = c->baseUrl().toString(); !f.isEmpty() && !out.contains(f))
                out.append(f);
        return out.join(" < ");
    }

    void fault(const char* kind, const Seen& s, const QString& over = {}) {
        faults.append(QJsonObject{ { "kind", kind }, { "text", s.text }, { "over", over }, { "files", s.files }, { "window", window },
            { "x", qRound(s.box.x()) }, { "y", qRound(s.box.y()) } });
    }

    void text(QQuickItem* item, const QRectF& clip, bool scrolls, bool turned) {
        const auto family = item->property("font").value<QFont>().family();
        Seen s{ {}, item->property("text").toString().simplified().left(80), files(item), !turned };
        static const QRegularExpression icons("symbol|icon|mdl2|awesome|nerd", QRegularExpression::CaseInsensitiveOption);
        if (family.contains(icons) || std::count_if(s.text.cbegin(), s.text.cend(), [](QChar c) { return c.isLetterOrNumber(); }) < 2)
            s.words = false;
        if (s.text.isEmpty())
            return;
        const qreal w = item->property("contentWidth").toReal(), h = item->property("contentHeight").toReal();
        // Text says where it puts its letters with numbers of Qt::Alignment; a field for typing begins at its left edge
        const int h_ = item->property("effectiveHorizontalAlignment").toInt(), v_ = item->property("verticalAlignment").toInt();
        const auto pad = [item](const char* side) { return item->property(side).toReal(); };
        const qreal l = pad("leftPadding"), t = pad("topPadding");
        const qreal freeW = item->width() - l - pad("rightPadding") - w, freeH = item->height() - t - pad("bottomPadding") - h;
        const qreal x = l + (h_ & Qt::AlignRight ? freeW : h_ & Qt::AlignHCenter ? freeW / 2 : 0);
        const qreal y = t + (v_ & Qt::AlignBottom ? freeH : v_ & Qt::AlignVCenter ? freeH / 2 : 0);
        // A line is higher than its letters
        s.box = item->mapRectToScene(QRectF(x, y + h * .15, w, h * .7));
        const auto shown = s.box & clip;
        if (shown.width() < 1 || shown.height() < 1)
            return; // parked outside or scrolled away
        const bool field = !item->inherits("QQuickText");
        if (s.words && !field) {
            if (item->property("truncated").toBool() && item->property("elide").toInt() == Qt::ElideNone)
                fault("cut without an ellipsis", s);
            else if (!scrolls && (s.box.width() - shown.width() > 3 || s.box.height() - shown.height() > 3))
                fault("cut at the edge", s);
            for (const auto& o : std::as_const(seen)) {
                const auto both = o.box & s.box;
                if (o.words && o.text != s.text && both.width() > 3 && both.height() > 3)
                    fault("lies over other text", s, o.text);
            }
        }
        s.box = shown;
        seen.append(s);
    }

    // In the order in which it is painted
    void item(QQuickItem* i, QRectF clip, qreal opacity, bool scrolls, bool turned) {
        opacity *= i->opacity();
        if (!i->isVisible() || opacity < .3)
            return;
        turned = turned || std::fmod(i->rotation(), 360) != 0;
        scrolls = scrolls || i->inherits("QQuickFlickable"); // the edge that cuts may be one further out
        if (i->clip())
            clip &= i->mapRectToScene(QRectF(0, 0, i->width(), i->height()));
        const auto place = i->mapRectToScene(QRectF(0, 0, i->width(), i->height())) & clip;
        if (place.width() > 1 && place.height() > 1 && !i->inherits("QQuickLoader")) {
            if (i->flags() & QQuickItem::ItemHasContents)
                parts.insert(makers(i));
            const auto source = i->property("source");
            if (source.canConvert<QString>() && !source.toString().isEmpty())
                pictures.insert(source.toString());
        }
        auto children = i->childItems();
        std::stable_sort(children.begin(), children.end(), [](auto* a, auto* b) { return a->z() < b->z(); });
        auto c = children.cbegin();
        for (; c != children.cend() && (*c)->z() < 0; ++c)
            item(*c, clip, opacity, scrolls, turned);
        if (i->inherits("QQuickText") || i->inherits("QQuickTextInput") || i->inherits("QQuickTextEdit")) {
            text(i, clip, scrolls, turned);
        } else if (i->flags() & QQuickItem::ItemHasContents) {
            // What it covers nobody reads any more: a menu over a page is no fault. A frame, an effect or the picture that a
            // layer makes of an item lies over the texts it shows itself, so these cover nothing
            static const char* const through[] = { "QQuickShaderEffect", "QQuickShaderEffectSource", "QQuickCanvasItem", "QQuickImageBase", "QQuickShape", "QQuickMultiEffect" };
            const bool clear = std::any_of(std::begin(through), std::end(through), [&](const char* t) { return i->inherits(t); });
            const bool plain = i->inherits("QQuickRectangle");
            if (!clear && (!plain || i->property("color").value<QColor>().alphaF() * opacity > .5)) {
                const auto box = i->mapRectToScene(QRectF(0, 0, i->width(), i->height())) & clip;
                seen.removeIf([&](const Seen& s) {
                    if (!box.contains(s.box.center()))
                        return false;
                    covered.append(QJsonObject{ { "text", s.text }, { "by", i->metaObject()->className() }, { "files", files(i) } });
                    return true;
                });
            }
        }
        for (; c != children.cend(); ++c)
            item(*c, clip, opacity, scrolls, turned);
    }
};

QJsonArray moving() {
    QSet<QObject*> all;
    for (auto* w : QGuiApplication::allWindows()) {
        if (const auto* engine = qmlEngine(w))
            for (auto* o : engine->findChildren<QObject*>())
                all.insert(o);
        auto* top = static_cast<QObject*>(w);
        while (top->parent())
            top = top->parent();
        for (auto* o : top->findChildren<QObject*>())
            all.insert(o);
    }
    QJsonArray out;
    for (auto* o : std::as_const(all)) {
        const bool frames = o->inherits("QQuickFrameAnimation");
        if (!(frames || o->inherits("QQuickAbstractAnimation")) || !o->property("running").toBool() || o->property("paused").toBool())
            continue;
        QStringList files;
        for (const auto* c = qmlContext(o); c; c = c->parentContext())
            if (const auto f = c->baseUrl().toString().section('/', -1); !f.isEmpty() && !files.contains(f))
                files.append(f);
        out.append(QStringLiteral("%1 %2 %3").arg(QString::fromLatin1(o->metaObject()->className()), o->property("property").toString(), files.join(" < ")));
    }
    return out;
}

void layersOf(QQuickItem* item, qreal scale, QJsonArray& out) {
    if (item->inherits("QQuickShaderEffectSource")) { // Qt makes one for each layer too
        const auto asked = item->property("textureSize").toSize();
        auto* source = item->property("sourceItem").value<QQuickItem*>();
        const QSizeF size = !source ? QSizeF() : asked.isEmpty() ? source->size() * scale : QSizeF(asked);
        if (!size.isEmpty())
            out.append(QJsonObject{ { "mb", size.width() * size.height() * 4 / 1048576 }, { "w", qRound(size.width()) }, { "h", qRound(size.height()) },
                { "files", Walk::files(source) } });
    }
    for (auto* child : item->childItems())
        layersOf(child, scale, out);
}

QJsonArray layers() {
    QJsonArray out;
    for (auto* w : QGuiApplication::allWindows())
        if (auto* q = qobject_cast<QQuickWindow*>(w))
            layersOf(q->contentItem(), q->effectiveDevicePixelRatio(), out);
    return out;
}

QByteArray look() {
    QJsonArray texts, faults, covered;
    QSet<QString> parts, pictures;
    for (auto* w : QGuiApplication::allWindows()) {
        auto* q = qobject_cast<QQuickWindow*>(w);
        if (!q || !q->isVisible() || !q->handle()) // isExposed() is false too while a still screen gets no frame: https://doc.qt.io/qt-6/qwindow.html#isExposed-prop
            continue;
        Walk walk;
        walk.window = q->title();
        walk.item(q->contentItem(), QRectF(0, 0, q->width(), q->height()), 1, false, false);
        for (const auto& s : std::as_const(walk.seen))
            texts.append(QJsonObject{ { "window", walk.window }, { "text", s.text }, { "files", s.files }, { "x", qRound(s.box.x()) },
                { "y", qRound(s.box.y()) }, { "w", qRound(s.box.width()) }, { "h", qRound(s.box.height()) } });
        for (const auto& f : std::as_const(walk.faults))
            faults.append(f);
        for (const auto& c : std::as_const(walk.covered))
            covered.append(c);
        parts += walk.parts;
        pictures += walk.pictures;
    }
    return QJsonDocument(QJsonObject{ { "texts", texts }, { "faults", faults }, { "covered", covered },
        { "parts", QJsonArray::fromStringList(parts.values()) }, { "pictures", QJsonArray::fromStringList(pictures.values()) }, { "moving", moving() }, { "layers", layers() } }).toJson(QJsonDocument::Compact);
}
} // namespace

class See : public QGenericPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QGenericPluginFactoryInterface_iid FILE "see.json")

public:
    QObject* create(const QString&, const QString&) override {
        auto* server = new QLocalServer;
        const auto path = qEnvironmentVariable("XDG_RUNTIME_DIR") + "/see-" + QString::number(QCoreApplication::applicationPid());
        QLocalServer::removeServer(path);
        server->listen(path);
        connect(server, &QLocalServer::newConnection, server, [server] {
            while (auto* s = server->nextPendingConnection()) {
                connect(s, &QLocalSocket::disconnected, s, &QObject::deleteLater);
                s->write(look());
                s->disconnectFromServer(); // after all is written
            }
        });
        return server;
    }
};

#include "see.moc"
