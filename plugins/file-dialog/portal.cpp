// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at xdg-desktop-portal-kde (needs Plasma), pikeru, xdg-desktop-portal-shana (no way back when a dialog dies)
// https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.impl.portal.FileChooser.html
//
// Takes the question of xdg-desktop-portal and hands it to a window of our own; when that fails, to the portal of gtk.
#include <gio/gio.h>

#include <csignal>
#include <filesystem>
#include <memory>
#include <string>
#include <sys/prctl.h>
#include <utility>

namespace {

constexpr auto ourName = "org.freedesktop.impl.portal.desktop.muda";
constexpr auto gtkName = "org.freedesktop.impl.portal.desktop.gtk";
constexpr auto portalPath = "/org/freedesktop/portal/desktop";
constexpr auto chooser = "org.freedesktop.impl.portal.FileChooser";
constexpr auto request = "org.freedesktop.impl.portal.Request";
constexpr guint windowShowsWithinMs = 2000;
constexpr guint endsAfterMs = 1000;
constexpr guint32 failed = 2;

constexpr auto interfaces = R"(<node>
<interface name="org.freedesktop.impl.portal.FileChooser">
<method name="OpenFile"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
<method name="SaveFile"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
<method name="SaveFiles"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="u" direction="out"/><arg type="a{sv}" direction="out"/></method>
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
guint ending = 0;

void endSoon();

struct Question {
    Ref<GDBusMethodInvocation> asked;
    std::string handle;
    Ref<GCancellable> over{g_cancellable_new()};
    Ref<GSubprocess> window;
    Ref<GDataInputStream> said;
    guint object = 0;
    guint deadline = 0;
    bool withGtk = false;

    ~Question()
    {
        if (deadline) g_source_remove(deadline);
        if (window) g_subprocess_force_exit(window.get());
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
    if (q->deadline) g_source_remove(std::exchange(q->deadline, 0));
    if (q->object) g_dbus_connection_unregister_object(bus, std::exchange(q->object, 0));
}

GVariant *nothingChosen() { return g_variant_new("(ua{sv})", failed, nullptr); }

void askGtk(const Shared &q);

void handOver(const Shared &q, const char *to)
{
    g_dbus_connection_call(bus, to, portalPath, chooser, g_dbus_method_invocation_get_method_name(q->asked.get()),
                           g_dbus_method_invocation_get_parameters(q->asked.get()), G_VARIANT_TYPE("(ua{sv})"), G_DBUS_CALL_FLAGS_NONE, G_MAXINT,
                           q->over.get(), [](GObject *, GAsyncResult *result, gpointer data) {
                               const Shared q = taken(data);
                               g_autoptr(GError) error = nullptr;
                               g_autoptr(GVariant) reply = g_dbus_connection_call_finish(bus, result, &error);
                               if (reply) return answer(q, reply);
                               if (g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED)) return;
                               g_warning("%s", error->message);
                               if (q->withGtk) answer(q, nothingChosen());
                               else askGtk(q);
                           }, held(q));
}

void askGtk(const Shared &q)
{
    if (!q->asked || q->withGtk) return;
    q->withGtk = true;
    g_cancellable_cancel(q->over.get());
    q->over.reset(g_cancellable_new());
    if (q->deadline) g_source_remove(std::exchange(q->deadline, 0));
    if (q->window) g_subprocess_force_exit(q->window.get());
    handOver(q, gtkName);
}

void onShown(GObject *stream, GAsyncResult *result, gpointer data)
{
    const Shared q = taken(data);
    g_autofree char *line = g_data_input_stream_read_line_finish(G_DATA_INPUT_STREAM(stream), result, nullptr, nullptr);
    if (g_strcmp0(line, "shown") == 0 && q->deadline) g_source_remove(std::exchange(q->deadline, 0));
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
    q->deadline = g_timeout_add_full(G_PRIORITY_DEFAULT, windowShowsWithinMs, [](gpointer data) -> gboolean {
        const Shared q = *static_cast<Shared *>(data);
        q->deadline = 0;
        g_warning("the window did not show in time");
        askGtk(q);
        return G_SOURCE_REMOVE;
    }, held(q), letGo);
    g_data_input_stream_read_line_async(q->said.get(), G_PRIORITY_DEFAULT, q->over.get(), onNamed, held(q));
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

void onQuestion(GDBusConnection *, const char *, const char *, const char *, const char *, GVariant *asked, GDBusMethodInvocation *call, gpointer)
{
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
    openWindow(q);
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
    if (!g_dbus_connection_register_object(bus, portalPath, g_dbus_node_info_lookup_interface(known, chooser), &answering, nullptr, nullptr, &error)) {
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
