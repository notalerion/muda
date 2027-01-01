// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at xdg-desktop-portal-kde (needs Plasma), pikeru, xdg-desktop-portal-shana (no way back when a dialog dies)
// https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.impl.portal.FileChooser.html
//
// Takes the question of xdg-desktop-portal and hands it to a window of our own; when that fails, to the portal of gtk.
// Files: muda-file-dialog. "Open with" and "May this program ...?": the shell, shell/profiles/services/asks.qml.
#include <gio/gio.h>
#include <gio/gunixsocketaddress.h>

#include <algorithm>
#include <csignal>
#include <filesystem>
#include <map>
#include <memory>
#include <string>
#include <string_view>
#include <sys/prctl.h>
#include <utility>

namespace {

constexpr auto ourName = "org.freedesktop.impl.portal.desktop.muda";
constexpr auto gtkName = "org.freedesktop.impl.portal.desktop.gtk";
constexpr auto portalPath = "/org/freedesktop/portal/desktop";
constexpr auto chooser = "org.freedesktop.impl.portal.FileChooser";
constexpr auto appChooser = "org.freedesktop.impl.portal.AppChooser";
constexpr auto permission = "org.freedesktop.impl.portal.Access";
constexpr auto store = "org.freedesktop.impl.portal.PermissionStore";
constexpr auto storePath = "/org/freedesktop/impl/portal/PermissionStore";
constexpr auto request = "org.freedesktop.impl.portal.Request";
constexpr guint windowShowsWithinMs = 2000;
constexpr guint endsAfterMs = 1000;
constexpr guint32 cancelled = 1;
constexpr guint32 failed = 2;
constexpr glong longestText = 1000;

constexpr auto interfaces = R"(<node>
<interface name="org.freedesktop.impl.portal.FileChooser">
<method name="OpenFile"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
<method name="SaveFile"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
<method name="SaveFiles"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
</interface>
<interface name="org.freedesktop.impl.portal.AppChooser">
<method name="ChooseApplication"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
<method name="UpdateChoices"><arg type="o" direction="in"/><arg type="as" direction="in"/></method>
</interface>
<interface name="org.freedesktop.impl.portal.Access">
<method name="AccessDialog"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
</interface>
<interface name="org.freedesktop.impl.portal.Request"><method name="Close"/></interface>
</node>)";

struct Unref {
    void operator()(gpointer object) const { g_object_unref(object); }
};
template<typename T> using Ref = std::unique_ptr<T, Unref>;

struct Question;
using Shared = std::shared_ptr<Question>;

GDBusConnection *bus = nullptr;
GDBusNodeInfo *known = nullptr;
GMainLoop *loop = nullptr;
int questions = 0;
std::map<std::string, std::weak_ptr<Question>> asking;
guint ending = 0;

void endSoon();

struct Question {
    Ref<GDBusMethodInvocation> asked;
    std::string handle;
    Ref<GCancellable> over{g_cancellable_new()};
    Ref<GSubprocess> window;
    Ref<GSocketConnection> shell;
    Ref<GDataInputStream> said;
    guint object = 0;
    guint deadline = 0;
    bool withGtk = false;

    void stopWaiting()
    {
        if (deadline) g_source_remove(std::exchange(deadline, 0));
    }

    void hangUp()
    {
        if (shell) g_socket_shutdown(g_socket_connection_get_socket(shell.get()), true, true, nullptr);
    }

    ~Question()
    {
        stopWaiting();
        if (window) g_subprocess_force_exit(window.get());
        hangUp();
        asking.erase(handle);
        --questions;
        endSoon();
    }
};

void endSoon()
{
    if (ending) g_source_remove(ending);
    ending = questions > 0 ? 0 : g_timeout_add(endsAfterMs, [](gpointer) -> gboolean {
        ending = 0;
        g_main_loop_quit(loop);
        return G_SOURCE_REMOVE;
    }, nullptr);
}

gpointer held(const Shared &question) { return new Shared(question); }

Shared taken(gpointer data)
{
    const std::unique_ptr<Shared> own(static_cast<Shared *>(data));
    return *own;
}

void letGo(gpointer data) { delete static_cast<Shared *>(data); }

void answer(const Shared &q, GVariant *reply)
{
    if (!q->asked) return;
    g_dbus_method_invocation_return_value(q->asked.release(), reply);
    g_cancellable_cancel(q->over.get());
    q->stopWaiting();
    if (q->object) g_dbus_connection_unregister_object(bus, std::exchange(q->object, 0));
}

GVariant *nothingChosen(guint32 why = failed) { return g_variant_new("(ua{sv})", why, nullptr); }

// xdg-desktop-portal keeps a No for ever, but not an error: https://github.com/flatpak/xdg-desktop-portal/blob/1.22.2/src/camera.c
void nobodyCouldAsk(const Shared &q)
{
    if (!q->asked) return;
    g_dbus_method_invocation_return_error_literal(q->asked.release(), G_DBUS_ERROR, G_DBUS_ERROR_FAILED, "The question could not be shown");
    g_cancellable_cancel(q->over.get());
    if (q->object) g_dbus_connection_unregister_object(bus, std::exchange(q->object, 0));
}

void askGtk(const Shared &q);

void handOver(const Shared &q, const char *to)
{
    g_dbus_connection_call(bus, to, portalPath, g_dbus_method_invocation_get_interface_name(q->asked.get()), g_dbus_method_invocation_get_method_name(q->asked.get()),
                           g_dbus_method_invocation_get_parameters(q->asked.get()), G_VARIANT_TYPE("(ua{sv})"), G_DBUS_CALL_FLAGS_NONE, G_MAXINT,
                           q->over.get(), [](GObject *, GAsyncResult *result, gpointer data) {
                               const Shared q = taken(data);
                               g_autoptr(GError) error = nullptr;
                               g_autoptr(GVariant) reply = g_dbus_connection_call_finish(bus, result, &error);
                               if (reply) return answer(q, reply);
                               if (g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED)) return;
                               g_warning("%s", error->message);
                               if (q->withGtk) nobodyCouldAsk(q);
                               else askGtk(q);
                           }, held(q));
}

void askGtk(const Shared &q)
{
    if (!q->asked || q->withGtk) return;
    q->withGtk = true;
    g_cancellable_cancel(q->over.get());
    q->over.reset(g_cancellable_new());
    q->stopWaiting();
    if (q->window) g_subprocess_force_exit(q->window.get());
    q->hangUp();
    handOver(q, gtkName);
}

void onShown(GObject *stream, GAsyncResult *result, gpointer data)
{
    const Shared q = taken(data);
    g_autofree char *line = g_data_input_stream_read_line_finish(G_DATA_INPUT_STREAM(stream), result, nullptr, nullptr);
    if (g_strcmp0(line, "shown") == 0) q->stopWaiting();
}

void onNamed(GObject *stream, GAsyncResult *result, gpointer data)
{
    const Shared q = taken(data);
    g_autofree char *line = g_data_input_stream_read_line_finish(G_DATA_INPUT_STREAM(stream), result, nullptr, nullptr);
    if (!line || !g_dbus_is_unique_name(line)) return askGtk(q);
    if (q->withGtk || !q->asked) return;
    handOver(q, line);
    g_data_input_stream_read_line_async(q->said.get(), G_PRIORITY_DEFAULT, q->over.get(), onShown, held(q));
}

void waitForWindow(const Shared &q)
{
    q->deadline = g_timeout_add_full(G_PRIORITY_DEFAULT, windowShowsWithinMs, [](gpointer data) -> gboolean {
        const Shared q = *static_cast<Shared *>(data);
        q->deadline = 0;
        g_warning("the window did not show in time");
        askGtk(q);
        return G_SOURCE_REMOVE;
    }, held(q), letGo);
}

void openWindow(const Shared &q)
{
    static const std::filesystem::path here = std::filesystem::read_symlink("/proc/self/exe").parent_path();
    const std::string program = here / "muda-file-dialog";
    g_autofree char *look = g_build_filename(g_get_user_config_dir(), "muda", "files", "launch", nullptr);
    const Ref<GSubprocessLauncher> start(g_subprocess_launcher_new(G_SUBPROCESS_FLAGS_STDOUT_PIPE));
    g_subprocess_launcher_set_child_setup(start.get(), [](gpointer) { prctl(PR_SET_PDEATHSIG, SIGKILL); }, nullptr, nullptr);
    g_subprocess_launcher_setenv(start.get(), "MUDA_FILES_PROGRAM", program.c_str(), true);
    const bool dressed = g_file_test(look, G_FILE_TEST_IS_EXECUTABLE);
    const char *const command[] = {dressed ? look : program.c_str(), "--for-portal", nullptr};
    g_autoptr(GError) error = nullptr;
    q->window.reset(g_subprocess_launcher_spawnv(start.get(), command, &error));
    if (!q->window) {
        g_warning("%s", error->message);
        return askGtk(q);
    }
    q->said.reset(g_data_input_stream_new(g_subprocess_get_stdout_pipe(q->window.get())));
    waitForWindow(q);
    g_data_input_stream_read_line_async(q->said.get(), G_PRIORITY_DEFAULT, q->over.get(), onNamed, held(q));
}

std::string field(const char *name, const char *text)
{
    std::string out = std::string(",\"") + name + "\":\"";
    g_autofree char *cut = g_utf8_substring(text, 0, std::min(g_utf8_strlen(text, -1), longestText));
    for (const char c : std::string_view(cut)) {
        if (c == '"' || c == '\\') out += '\\';
        out += static_cast<unsigned char>(c) < 0x20 ? ' ' : c;
    }
    return out + '"';
}

std::string option(GVariant *options, const char *name)
{
    const char *text = "";
    g_variant_lookup(options, name, "&s", &text);
    return text;
}

std::string questionFor(GVariant *asked, bool mayIt)
{
    const char *app = nullptr;
    g_variant_get_child(asked, 1, "&s", &app);
    if (mayIt) {
        const char *title = nullptr, *reason = nullptr, *note = nullptr;
        g_variant_get_child(asked, 3, "&s", &title);
        g_variant_get_child(asked, 4, "&s", &reason);
        g_variant_get_child(asked, 5, "&s", &note);
        return "{\"kind\":\"allow\"" + field("app", app) + field("title", title) + field("reason", reason) + field("note", note) + "}\n";
    }
    g_autoptr(GVariant) options = g_variant_get_child_value(asked, 4);
    g_autofree char *scheme = g_uri_parse_scheme(option(options, "uri").c_str());
    return "{\"kind\":\"open\"" + field("app", app) + field("last", option(options, "last_choice").c_str()) + field("type", option(options, "content_type").c_str())
        + field("file", option(options, "filename").c_str()) + field("scheme", scheme ? scheme : "") + "}\n";
}

bool tellShell(const Shared &q, const std::string &line)
{
    GOutputStream *out = g_io_stream_get_output_stream(G_IO_STREAM(q->shell.get()));
    const gssize sent = g_pollable_output_stream_write_nonblocking(G_POLLABLE_OUTPUT_STREAM(out), line.data(), line.size(), nullptr, nullptr);
    return sent == static_cast<gssize>(line.size());
}

void answerApp(const Shared &q, const std::string &app)
{
    if (!q->asked) return;
    g_autoptr(GVariant) options = g_variant_get_child_value(g_dbus_method_invocation_get_parameters(q->asked.get()), 4);
    const std::string token = option(options, "activation_token");
    GVariantBuilder results;
    g_variant_builder_init(&results, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&results, "{sv}", "choice", g_variant_new_string(app.c_str()));
    if (!token.empty()) g_variant_builder_add(&results, "{sv}", "activation_token", g_variant_new_string(token.c_str()));
    answer(q, g_variant_new("(ua{sv})", 0u, &results));
}

struct Always {
    Shared q;
    std::string app;
};

// xdg-desktop-portal asks until the same program was taken three times, https://github.com/flatpak/xdg-desktop-portal/blob/1.22.2/src/open-uri.c#L57
void askNoMore(const Shared &q, const std::string &app)
{
    GVariant *asked = g_dbus_method_invocation_get_parameters(q->asked.get());
    const char *asker = nullptr;
    g_variant_get_child(asked, 1, "&s", &asker);
    g_autoptr(GVariant) options = g_variant_get_child_value(asked, 4);
    const char *const kept[] = {app.c_str(), "3", "3", nullptr};
    g_dbus_connection_call(bus, store, storePath, store, "SetPermission",
                           g_variant_new("(sbss^as)", "desktop-used-apps", true, option(options, "content_type").c_str(), asker, kept), nullptr,
                           G_DBUS_CALL_FLAGS_NONE, 2000, nullptr, [](GObject *, GAsyncResult *result, gpointer data) {
                               const std::unique_ptr<Always> always(static_cast<Always *>(data));
                               g_autoptr(GError) error = nullptr;
                               g_autoptr(GVariant) reply = g_dbus_connection_call_finish(bus, result, &error);
                               if (!reply) g_warning("%s", error->message);
                               answerApp(always->q, always->app);
                           }, new Always{q, app});
}

bool startsWith(std::string_view line, std::string_view word) { return line.substr(0, word.size()) == word; }

void onAnswer(GObject *stream, GAsyncResult *result, gpointer data)
{
    const Shared q = taken(data);
    g_autofree char *said = g_data_input_stream_read_line_finish(G_DATA_INPUT_STREAM(stream), result, nullptr, nullptr);
    if (q->withGtk || !q->asked) return;
    if (!said) return askGtk(q);
    const std::string_view line = said;
    const bool mayIt = g_strcmp0(g_dbus_method_invocation_get_interface_name(q->asked.get()), permission) == 0;
    q->stopWaiting();
    if (line == "shown")
        return g_data_input_stream_read_line_async(q->said.get(), G_PRIORITY_DEFAULT, q->over.get(), onAnswer, held(q));
    if (mayIt && line == "yes") return answer(q, g_variant_new("(ua{sv})", 0u, nullptr));
    if (!mayIt && startsWith(line, "yes ") && line.size() > 4) return answerApp(q, said + 4);
    if (!mayIt && startsWith(line, "always ") && line.size() > 7) return askNoMore(q, said + 7);
    answer(q, nothingChosen(cancelled));
}

void askShell(const Shared &q, bool mayIt)
{
    g_autofree char *path = g_build_filename(g_get_user_runtime_dir(), "muda-asks.sock", nullptr);
    const Ref<GSocketAddress> address(g_unix_socket_address_new(path));
    const Ref<GSocketClient> client(g_socket_client_new());
    g_socket_client_set_enable_proxy(client.get(), false);
    g_autoptr(GError) error = nullptr;
    q->shell.reset(g_socket_client_connect(client.get(), G_SOCKET_CONNECTABLE(address.get()), nullptr, &error));
    if (!q->shell) {
        g_warning("%s", error->message);
        return askGtk(q);
    }
    if (!tellShell(q, questionFor(g_dbus_method_invocation_get_parameters(q->asked.get()), mayIt))) return askGtk(q);
    q->said.reset(g_data_input_stream_new(g_io_stream_get_input_stream(G_IO_STREAM(q->shell.get()))));
    waitForWindow(q);
    g_data_input_stream_read_line_async(q->said.get(), G_PRIORITY_DEFAULT, q->over.get(), onAnswer, held(q));
}

void onChanged(const char *sender, GVariant *changed, GDBusMethodInvocation *call)
{
    const char *handle = nullptr;
    g_variant_get_child(changed, 0, "&o", &handle);
    const auto found = asking.find(handle);
    const Shared q = found == asking.end() ? nullptr : found->second.lock();
    if (q && q->asked && g_strcmp0(sender, g_dbus_method_invocation_get_sender(q->asked.get())) == 0) {
        if (q->withGtk)
            g_dbus_connection_call(bus, gtkName, portalPath, appChooser, "UpdateChoices", changed, nullptr, G_DBUS_CALL_FLAGS_NO_AUTO_START, -1, nullptr, nullptr, nullptr);
        else
            tellShell(q, "{\"kind\":\"changed\"}\n");
    }
    g_dbus_method_invocation_return_value(call, nullptr);
}

void onClose(GDBusConnection *, const char *sender, const char *, const char *, const char *, GVariant *, GDBusMethodInvocation *call, gpointer data)
{
    const Shared q = *static_cast<Shared *>(data);
    if (!q->asked || g_strcmp0(sender, g_dbus_method_invocation_get_sender(q->asked.get())) != 0)
        return g_dbus_method_invocation_return_error_literal(call, G_DBUS_ERROR, G_DBUS_ERROR_ACCESS_DENIED, "Only who asked may close");
    if (q->withGtk)
        g_dbus_connection_call(bus, gtkName, q->handle.c_str(), request, "Close", nullptr, nullptr, G_DBUS_CALL_FLAGS_NO_AUTO_START, -1, nullptr, nullptr, nullptr);
    else if (q->window)
        g_subprocess_force_exit(q->window.get());
    g_dbus_method_invocation_return_value(call, nullptr);
    answer(q, nothingChosen());
}

bool offersChoices(GVariant *permissionAsked)
{
    g_autoptr(GVariant) options = g_variant_get_child_value(permissionAsked, 6);
    g_autoptr(GVariant) choices = g_variant_lookup_value(options, "choices", nullptr);
    return choices != nullptr;
}

void onQuestion(GDBusConnection *, const char *sender, const char *, const char *interface, const char *method, GVariant *asked, GDBusMethodInvocation *call, gpointer)
{
    if (g_strcmp0(method, "UpdateChoices") == 0) return onChanged(sender, asked, call);
    static const GDBusInterfaceVTable closing{onClose, nullptr, nullptr, {}};
    ++questions;
    endSoon();
    const auto q = std::make_shared<Question>();
    q->asked.reset(call);
    const char *handle = nullptr;
    g_variant_get_child(asked, 0, "&o", &handle);
    q->handle = handle;
    g_autoptr(GError) error = nullptr;
    q->object = g_dbus_connection_register_object(bus, handle, g_dbus_node_info_lookup_interface(known, request), &closing, held(q), letGo, &error);
    if (!q->object) {
        g_warning("%s", error->message);
        return answer(q, nothingChosen());
    }
    asking[q->handle] = q;
    if (g_strcmp0(interface, chooser) == 0) return openWindow(q);
    const bool mayIt = g_strcmp0(interface, permission) == 0;
    if (mayIt && offersChoices(asked)) return askGtk(q);
    askShell(q, mayIt);
}

} // namespace

int main()
{
    g_autoptr(GError) error = nullptr;
    bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
    if (!bus) {
        g_critical("%s", error->message);
        return 1;
    }
    known = g_dbus_node_info_new_for_xml(interfaces, nullptr);
    loop = g_main_loop_new(nullptr, false);
    static const GDBusInterfaceVTable answering{onQuestion, nullptr, nullptr, {}};
    for (const char *const each : {chooser, appChooser, permission}) {
        if (g_dbus_connection_register_object(bus, portalPath, g_dbus_node_info_lookup_interface(known, each), &answering, nullptr, nullptr, &error)) continue;
        g_critical("%s", error->message);
        return 1;
    }
    const guint name = g_bus_own_name_on_connection(bus, ourName, G_BUS_NAME_OWNER_FLAGS_NONE, nullptr, [](GDBusConnection *, const char *, gpointer) {
        if (questions == 0) g_main_loop_quit(loop);
    }, nullptr, nullptr);
    endSoon();
    g_main_loop_run(loop);
    g_bus_unown_name(name);
    const auto takeQuestionsAlreadyDelivered = [] { while (g_main_context_iteration(nullptr, false)) {} };
    takeQuestionsAlreadyDelivered();
    if (questions > 0) g_main_loop_run(loop);
    g_dbus_connection_flush_sync(bus, nullptr, nullptr);
}
