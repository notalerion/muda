// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://invent.kde.org/plasma/xdg-desktop-portal-kde, src/filechooser.cpp (LGPL-2.0-or-later), without what needs Plasma
//
// One window for one question of muda-file-portal, which reads two lines here: our name on the bus, and "shown".
#include <KFileFilter>
#include <KFileUtils>
#include <KFileWidget>
#include <KLocalizedString>
#include <KSharedConfig>
#include <KUrlComboBox>
#include <KWindowSystem>

#include <QApplication>
#include <QCheckBox>
#include <QComboBox>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDialog>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFormLayout>
#include <QLineEdit>
#include <QPushButton>
#include <QRegularExpression>
#include <QVBoxLayout>
#include <QWindow>

#include <wayland-client.h>

#include <cstdio>
#include <functional>

struct Pattern {
    uint type = 0;
    QString text;
};
struct Filter {
    QString label;
    QList<Pattern> patterns;
};
struct Option {
    QString id, label;
};
struct Choice {
    QString id, label;
    QList<Option> options;
    QString chosen;
};
struct Chosen {
    QString id, value;
};
Q_DECLARE_METATYPE(Pattern)
Q_DECLARE_METATYPE(Filter)
Q_DECLARE_METATYPE(Option)
Q_DECLARE_METATYPE(Choice)
Q_DECLARE_METATYPE(Chosen)

template<typename... Fields> QDBusArgument &packed(QDBusArgument &to, const Fields &...fields)
{
    to.beginStructure();
    (to << ... << fields);
    to.endStructure();
    return to;
}
template<typename... Fields> const QDBusArgument &unpacked(const QDBusArgument &from, Fields &...fields)
{
    from.beginStructure();
    (from >> ... >> fields);
    from.endStructure();
    return from;
}
QDBusArgument &operator<<(QDBusArgument &to, const Pattern &p) { return packed(to, p.type, p.text); }
const QDBusArgument &operator>>(const QDBusArgument &from, Pattern &p) { return unpacked(from, p.type, p.text); }
QDBusArgument &operator<<(QDBusArgument &to, const Filter &f) { return packed(to, f.label, f.patterns); }
const QDBusArgument &operator>>(const QDBusArgument &from, Filter &f) { return unpacked(from, f.label, f.patterns); }
QDBusArgument &operator<<(QDBusArgument &to, const Option &o) { return packed(to, o.id, o.label); }
const QDBusArgument &operator>>(const QDBusArgument &from, Option &o) { return unpacked(from, o.id, o.label); }
QDBusArgument &operator<<(QDBusArgument &to, const Choice &c) { return packed(to, c.id, c.label, c.options, c.chosen); }
const QDBusArgument &operator>>(const QDBusArgument &from, Choice &c) { return unpacked(from, c.id, c.label, c.options, c.chosen); }
QDBusArgument &operator<<(QDBusArgument &to, const Chosen &c) { return packed(to, c.id, c.value); }
const QDBusArgument &operator>>(const QDBusArgument &from, Chosen &c) { return unpacked(from, c.id, c.value); }

namespace {

enum class Kind { Open, Save, SaveSeveral };
enum Response : uint { Success = 0, Cancelled = 1 };

void waitUntilTheCompositorTookIt()
{
    auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
    if (!wayland) return;
    wl_event_queue *own = wl_display_create_queue(wayland->display());
    wl_display_roundtrip_queue(wayland->display(), own);
    wl_event_queue_destroy(own);
}

QString fromBytes(const QByteArray &nullTerminated) { return QFile::decodeName(nullTerminated.constData()); }

QString lastPart(const QString &name)
{
    const QString last = name.section(QLatin1Char('/'), -1);
    return last == QLatin1String(".") || last == QLatin1String("..") ? QString() : last;
}

QString neverHidden(const QString &name)
{
    static const QRegularExpression dots(QStringLiteral("^\\.+"));
    return QString(name).remove(dots);
}

bool hasEnding(const QString &name)
{
    static const QRegularExpression ending(QStringLiteral("[^/.]\\.\\d*[A-Za-z][A-Za-z0-9]*\"?$"));
    return ending.match(name).hasMatch();
}

QString existingFolder(const QVariantMap &options)
{
    const QString folder = fromBytes(options.value(QStringLiteral("current_folder")).toByteArray());
    return QDir::isAbsolutePath(folder) && QFileInfo(folder).isDir() ? folder : QString();
}

QUrl startOf(const QVariantMap &options, const QString &program)
{
    if (const QString folder = existingFolder(options); !folder.isEmpty()) return QUrl::fromLocalFile(folder);
    static const QRegularExpression unusual(QStringLiteral("[^A-Za-z0-9._-]"));
    const QString remembered = QString(program).remove(unusual);
    return QUrl(QStringLiteral("kfiledialog:///") + (remembered.isEmpty() ? QStringLiteral("programs") : remembered));
}

QString withMnemonic(QString gtkLabel)
{
    static const QRegularExpression underline(QStringLiteral("_(.)"));
    return gtkLabel.replace(QLatin1Char('&'), QLatin1String("&&")).replace(underline, QStringLiteral("&\\1")).replace(QLatin1String("&_"), QLatin1String("_"));
}

QString withoutBothCases(const QString &glob)
{
    static const QRegularExpression both(QStringLiteral("\\[(\\w)(\\w)\\]"));
    QString out;
    qsizetype at = 0;
    for (const auto &pair : both.globalMatch(glob)) {
        out += QStringView(glob).mid(at, pair.capturedStart() - at);
        out += pair.captured(1).toLower() == pair.captured(2).toLower() ? pair.captured(1).toLower() : pair.captured(0);
        at = pair.capturedEnd();
    }
    return out + QStringView(glob).mid(at);
}

KFileFilter forKde(const Filter &filter)
{
    QStringList globs, types;
    for (const Pattern &p : filter.patterns) (p.type == 0 ? globs : types) << (p.type == 0 ? withoutBothCases(p.text) : p.text);
    return KFileFilter(filter.label.isEmpty() ? (globs + types).join(QLatin1Char(' ')) : filter.label, globs, types);
}

class Choices : public QWidget
{
public:
    explicit Choices(const QList<Choice> &choices)
    {
        auto *rows = new QFormLayout(this);
        rows->setContentsMargins({});
        for (const Choice &choice : choices) {
            if (choice.options.isEmpty()) {
                auto *box = new QCheckBox(choice.label, this);
                box->setChecked(choice.chosen == QLatin1String("true"));
                rows->addRow(box);
                m_read << [id = choice.id, box] { return Chosen{id, box->isChecked() ? QStringLiteral("true") : QStringLiteral("false")}; };
                continue;
            }
            auto *list = new QComboBox(this);
            for (const Option &option : choice.options) list->addItem(option.label, option.id);
            list->setCurrentIndex(qMax(0, list->findData(choice.chosen)));
            rows->addRow(choice.label, list);
            m_read << [id = choice.id, list] { return Chosen{id, list->currentData().toString()}; };
        }
    }
    QList<Chosen> chosen() const
    {
        QList<Chosen> out;
        for (const auto &read : m_read) out << read();
        return out;
    }

private:
    QList<std::function<Chosen()>> m_read;
};

class Window : public QDialog
{
public:
    Window(Kind kind, const QString &program, const QString &title, const QVariantMap &options)
        : m_kind(kind)
        , m_files(new KFileWidget(startOf(options, program), this))
    {
        auto *around = new QVBoxLayout(this);
        around->setContentsMargins({});
        around->addWidget(m_files);
        setWindowTitle(title);
        m_files->setSupportedSchemes({QStringLiteral("file")});
        m_files->setOperationMode(kind == Kind::Save ? KFileWidget::Saving : KFileWidget::Opening);
        m_files->setMode(modeFor(options));
        m_files->setConfirmOverwrite(kind == Kind::Save);
        if (kind == Kind::Save) addEndingOnlyWhereNoneIs();
        takeFilters(options);
        if (const auto choices = qdbus_cast<QList<Choice>>(options.value(QStringLiteral("choices"))); !choices.isEmpty())
            m_files->setCustomWidget(QString(), m_choices = new Choices(choices));
        if (kind == Kind::Save) propose(options);
        for (const QByteArray &name : qdbus_cast<QList<QByteArray>>(options.value(QStringLiteral("files")))) {
            const QString seen = neverHidden(lastPart(fromBytes(name)));
            m_names << (seen.isEmpty() ? QStringLiteral("file") : seen);
        }

        QPushButton *ok = m_files->okButton(), *cancel = m_files->cancelButton();
        if (const QString label = options.value(QStringLiteral("accept_label")).toString(); !label.isEmpty()) ok->setText(withMnemonic(label));
        ok->show();
        cancel->show();
        connect(ok, &QPushButton::clicked, m_files, &KFileWidget::slotOk);
        connect(cancel, &QPushButton::clicked, this, &QDialog::reject);
        connect(m_files, &KFileWidget::accepted, m_files, &KFileWidget::accept);
        connect(m_files, &KFileWidget::accepted, this, &QDialog::accept);
        connect(this, &QDialog::rejected, m_files, &KFileWidget::slotCancel);

        resize(m_files->dialogSizeHint());
        winId();
        windowHandle()->installEventFilter(this);
    }

    void belongTo(const QString &parent, bool modal)
    {
        const auto handle = parent.section(QLatin1Char(':'), 1);
        if (parent.startsWith(QLatin1String("wayland:"))) KWindowSystem::setMainWindow(windowHandle(), handle);
        else if (parent.startsWith(QLatin1String("x11:"))) KWindowSystem::setMainWindow(windowHandle(), handle.toULongLong(nullptr, 16));
        setWindowModality(modal ? Qt::WindowModal : Qt::NonModal);
    }

    void done(int result) override
    {
        hideTheListOfNamesOverIt();
        QDialog::done(result);
    }

    QVariantMap results() const
    {
        QStringList files = m_files->selectedFiles();
        if (files.isEmpty()) files = {m_files->selectedFile()};
        files.removeAll(QString());
        if (files.isEmpty()) return {};
        QStringList addresses;
        for (const QString &file : m_kind == Kind::SaveSeveral ? freeNamesIn(files.first()) : files) addresses << QUrl::fromLocalFile(file).toString(QUrl::FullyEncoded);
        QVariantMap out{{QStringLiteral("uris"), addresses}};
        if (m_kind == Kind::Open) out.insert(QStringLiteral("writable"), true);
        if (m_choices) out.insert(QStringLiteral("choices"), QVariant::fromValue(m_choices->chosen()));
        if (const qsizetype at = m_shown.indexOf(m_files->currentFilter()); at >= 0) out.insert(QStringLiteral("current_filter"), QVariant::fromValue(m_filters.at(at)));
        return out;
    }

protected:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        const bool stopped = QDialog::eventFilter(watched, event);
        if (event->type() == QEvent::Expose && windowHandle()->isExposed() && !m_told) {
            m_told = true;
            std::puts("shown");
            std::fflush(stdout);
        }
        return stopped;
    }

private:
    KFile::Modes modeFor(const QVariantMap &options) const
    {
        if (m_kind == Kind::Save) return KFile::File;
        const bool folder = m_kind == Kind::SaveSeveral || options.value(QStringLiteral("directory")).toBool();
        const bool several = m_kind == Kind::Open && options.value(QStringLiteral("multiple")).toBool();
        return KFile::ExistingOnly | (folder ? KFile::Directory : several ? KFile::Files : KFile::File);
    }

    void hideTheListOfNamesOverIt()
    {
        for (QWidget *over : findChildren<QWidget *>())
            if (over->isWindow()) over->hide();
    }

    // KFileWidget adds the first ending of the filter to every other one while its box is ticked, and offers no way to say when:
    // https://invent.kde.org/frameworks/kio/-/blob/v6.33.0/src/filewidgets/kfilewidget.cpp#L2683
    void addEndingOnlyWhereNoneIs()
    {
        auto *box = m_files->findChild<QCheckBox *>();
        if (!box) return;
        auto *unseen = new QWidget(this);
        unseen->hide();
        box->setParent(unseen);
        QLineEdit *name = m_files->locationEdit()->lineEdit();
        const auto decide = [box, name] { box->setChecked(!hasEnding(name->text())); };
        connect(name, &QLineEdit::textChanged, box, decide);
        connect(box, &QCheckBox::toggled, box, decide);
        decide();
    }

    void takeFilters(const QVariantMap &options)
    {
        const QVariant current = options.value(QStringLiteral("current_filter"));
        m_filters = qdbus_cast<QList<Filter>>(options.value(QStringLiteral("filters")));
        const KFileFilter first = current.isValid() ? forKde(qdbus_cast<Filter>(current)) : KFileFilter();
        if (current.isValid() && m_filters.isEmpty()) m_filters << qdbus_cast<Filter>(current);
        for (const Filter &filter : std::as_const(m_filters)) m_shown << forKde(filter);
        if (!m_shown.isEmpty()) m_files->setFilters(m_shown, m_shown.contains(first) ? first : m_shown.first());
    }

    void propose(const QVariantMap &options)
    {
        const QString now = fromBytes(options.value(QStringLiteral("current_file")).toByteArray());
        const QString name = lastPart(options.value(QStringLiteral("current_name")).toString());
        if (!name.isEmpty()) m_files->setSelectedUrl(QUrl::fromLocalFile(QDir(m_files->baseUrl().toLocalFile()).filePath(name)));
        else if (QDir::isAbsolutePath(now)) m_files->setSelectedUrl(QUrl::fromLocalFile(now));
    }

    QStringList freeNamesIn(const QString &folder) const
    {
        QStringList out;
        for (const QString &name : m_names) {
            QString file = QDir(folder).filePath(name);
            while (QFileInfo::exists(file) || QFileInfo(file).isSymLink() || out.contains(file))
                file = QDir(folder).filePath(KFileUtils::makeSuggestedName(QFileInfo(file).fileName()));
            out << file;
        }
        return out;
    }

    const Kind m_kind;
    KFileWidget *const m_files;
    Choices *m_choices = nullptr;
    QList<Filter> m_filters;
    QList<KFileFilter> m_shown;
    QStringList m_names;
    bool m_told = false;
};

} // namespace

class Chooser : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
public Q_SLOTS:
    uint OpenFile(const QDBusObjectPath &, const QString &program, const QString &parent, const QString &title, const QVariantMap &options, QVariantMap &)
    {
        return ask(Kind::Open, program, parent, title, options);
    }
    uint SaveFile(const QDBusObjectPath &, const QString &program, const QString &parent, const QString &title, const QVariantMap &options, QVariantMap &)
    {
        return ask(Kind::Save, program, parent, title, options);
    }
    uint SaveFiles(const QDBusObjectPath &, const QString &program, const QString &parent, const QString &title, const QVariantMap &options, QVariantMap &)
    {
        return ask(Kind::SaveSeveral, program, parent, title, options);
    }

private:
    uint ask(Kind kind, const QString &program, const QString &parent, const QString &title, const QVariantMap &options)
    {
        if (m_asked) {
            sendErrorReply(QDBusError::LimitsExceeded);
            return 0;
        }
        m_asked = true;
        setDelayedReply(true);
        auto *window = new Window(kind, program, title, options);
        window->belongTo(parent, options.value(QStringLiteral("modal"), true).toBool());
        connect(window, &QDialog::finished, this, [window, question = message(), bus = connection()](int result) {
            waitUntilTheCompositorTookIt();
            const QVariantMap results = result == QDialog::Accepted ? window->results() : QVariantMap();
            KSharedConfig::openConfig()->syncNow();
            KSharedConfig::openStateConfig()->syncNow();
            bus.send(question.createReply({uint(results.isEmpty() ? Cancelled : Success), results}));
            const auto waitUntilSent = [&bus] { bus.interface()->isServiceRegistered(QStringLiteral("org.freedesktop.DBus")); };
            waitUntilSent();
            QCoreApplication::exit();
        });
        window->show();
        return 0;
    }

    bool m_asked = false;
};

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("muda-file-dialog"));
    QGuiApplication::setDesktopFileName(QStringLiteral("muda-file-dialog"));
    QApplication::setQuitOnLastWindowClosed(false);
    const auto letKdeTranslateItsLibraries = [] { KLocalizedString::setApplicationDomain("kio6"); };
    letKdeTranslateItsLibraries();
    qDBusRegisterMetaType<Pattern>();
    qDBusRegisterMetaType<QList<Pattern>>();
    qDBusRegisterMetaType<Filter>();
    qDBusRegisterMetaType<QList<Filter>>();
    qDBusRegisterMetaType<Option>();
    qDBusRegisterMetaType<QList<Option>>();
    qDBusRegisterMetaType<Choice>();
    qDBusRegisterMetaType<QList<Choice>>();
    qDBusRegisterMetaType<Chosen>();
    qDBusRegisterMetaType<QList<Chosen>>();

    Chooser chooser;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerObject(QStringLiteral("/org/freedesktop/portal/desktop"), &chooser, QDBusConnection::ExportAllSlots)) return 1;
    std::puts(qPrintable(bus.baseService()));
    std::fflush(stdout);
    return app.exec();
}

#include "dialog.moc"
