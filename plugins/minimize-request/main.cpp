// SPDX-License-Identifier: GPL-3.0-or-later
//
// minimize-request: turn application minimize requests into Hyprland's
// window.minimize event.
//
// Hyprland 0.57 receives minimize requests (xdg_toplevel.set_minimized on
// Wayland; _NET_WM_STATE_HIDDEN / WM_CHANGE_STATE on X11) through the window
// backend's stateRequest signal, but CWindow::onUpdateState discards them.
// This plugin listens to that signal on every window and, when minimized = true
// arrives, emits the same events a bar using wlr-foreign-toplevel emits
// (ForeignToplevelWlr.cpp): the socket2 "minimized" event and window.minimize.
// Actual handling lives in Lua config (hypr/hyprland/minimize.lua).
//
// Uses public signals only; no function hooks or private memory access.

#define WLR_USE_UNSTABLE

#include "flight.hpp"

#include <lua.hpp>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowBackend.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>

#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <format>
#include <memory>
#include <stdexcept>
#include <vector>

namespace {
    using Clock = std::chrono::steady_clock;

    // Collapse repeated minimize requests from the same window within the debounce window.
    constexpr auto DEBOUNCE = std::chrono::milliseconds(500);

    struct SEntry {
        PHLWINDOWREF        window;
        CHyprSignalListener listener;
    };

    HANDLE              g_handle = nullptr;
    std::vector<SEntry> g_entries;
    CHyprSignalListener g_onOpen;

    void onStateRequest(const PHLWINDOWREF& ref, Clock::time_point& last, const Desktop::View::SBackendStateRequest& request) {
        if (!request.minimized.has_value() || !request.minimized.value())
            return; // Only handle minimize; Hyprland handles the remaining state requests.

        const PHLWINDOW window = ref.lock();
        if (!window || !window->mapped())
            return;

        // Fullscreen X11 games often request minimization when focus leaves them.
        if (Fullscreen::controller() && Fullscreen::controller()->isFullscreen(window, Fullscreen::FSMODE_FULLSCREEN))
            return;

        const auto NOW = Clock::now();
        if (NOW - last < DEBOUNCE)
            return;
        last = NOW;

        if (IPC::Socket2::sock())
            IPC::Socket2::sock()->postEvent({.event = "minimized", .data = std::format("{:x},1", reinterpret_cast<uintptr_t>(window.get()))});
        if (Event::bus())
            Event::bus()->m_events.window.minimize.emit(window, true);
    }

    void track(const PHLWINDOW& window) {
        std::erase_if(g_entries, [](const SEntry& e) { return e.window.expired(); });

        if (!window)
            return;
        if (std::ranges::any_of(g_entries, [&](const SEntry& e) { return e.window.lock() == window; }))
            return;

        PHLWINDOWREF ref  = window;
        auto         last = std::make_shared<Clock::time_point>();

        auto         listener = window->backend().m_events.stateRequest.listen([ref, last](const Desktop::View::SBackendStateRequest& request) {
            try {
                onStateRequest(ref, *last, request);
            } catch (...) {
                // Never let an exception escape into the compositor.
            }
        });

        g_entries.push_back(SEntry{.window = ref, .listener = listener});
    }
}

namespace {
    PHLWINDOW windowAt(const char* address) {
        const auto WANTED = std::strtoull(address, nullptr, 16);
        for (const auto& window : Desktop::windowState()->windows()) {
            if (reinterpret_cast<uintptr_t>(window.get()) == WANTED)
                return window;
        }
        return nullptr;
    }

    template <bool (*FLY)(const PHLWINDOW&, const CBox&)>
    int fly(lua_State* L) {
        const char* address = luaL_checkstring(L, 1);
        const double x = luaL_checknumber(L, 2), y = luaL_checknumber(L, 3), w = luaL_checknumber(L, 4), h = luaL_checknumber(L, 5);
        bool        flies = false;
        try {
            const auto WINDOW = windowAt(address);
            flies             = WINDOW && WINDOW->mapped() && w > 0 && h > 0 && FLY(WINDOW, CBox{x, y, w, h});
        } catch (...) {
            flies = false;
        }
        lua_pushboolean(L, flies);
        return 1;
    }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;

    // Abort if built against headers from a different Hyprland build.
    const std::string HASH        = __hyprland_api_get_hash();
    const std::string CLIENT_HASH = __hyprland_api_get_client_hash();
    if (HASH != CLIENT_HASH)
        throw std::runtime_error("[minimize-request] built for a different Hyprland version: rebuild the plugin (make)");

    if (!Event::bus() || !Desktop::windowState())
        throw std::runtime_error("[minimize-request] Hyprland is not initialized yet");

    g_onOpen = Event::bus()->m_events.window.open.listen([](const PHLWINDOW& window) {
        try {
            track(window);
        } catch (...) {}
    });

    HyprlandAPI::addLuaFunction(handle, "minimize_request", "leave", fly<Flight::leave>);
    HyprlandAPI::addLuaFunction(handle, "minimize_request", "come", fly<Flight::come>);

    // Hot-load support: attach to windows that already exist.
    for (const auto& window : Desktop::windowState()->windows())
        track(window);

    return {"minimize-request", "Emit window.minimize when applications request minimization", "muda", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    Flight::endAll();
    g_onOpen.reset();
    g_entries.clear();
}
