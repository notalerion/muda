// muda: who draws the frame of a window, asked of the client and told to it
// New: hyprbars asks nobody and puts its bar over the one a client draws
#include "fluent.hpp"

#include <hyprland/src/plugins/PluginSystem.hpp>

// The decoration mode a client asked for, and the resource of a toplevel, have no public getter
#define private public
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#undef private

#include <hyprland/src/protocols/core/Compositor.hpp>

#include <array>

// The list of toplevels is only of living ones. That of decorations is of all clients, and while one of
// them ends it can name toplevels that are gone: its keys may only be compared, never followed.
static SP<CXDGToplevelResource> toplevelOf(const PHLWINDOW& window) {
    if (!PROTO::xdgShell)
        return nullptr;
    const auto& all = PROTO::xdgShell->m_toplevels;
    const auto  IT  = std::ranges::find_if(all, [&](const auto& t) { return t && t->m_window == window; });
    return IT == all.end() ? nullptr : *IT;
}

static CXDGDecoration* decorationOf(const SP<CXDGToplevelResource>& toplevel) {
    if (!PROTO::xdgDecoration || !toplevel || !toplevel->good())
        return nullptr;
    const auto& all = PROTO::xdgDecoration->m_decorations;
    const auto  IT  = all.find(toplevel->m_resource->resource());
    return IT == all.end() ? nullptr : IT->second.get();
}

// Hyprland answers "server side" to everybody, so what counts is what the client asked for.
// A Wayland client that speaks neither protocol has to draw its own frame.
bool CHyprBar::clientDrawsFrame() {
    const auto  PWINDOW = m_pWindow.lock();
    const auto& backend = PWINDOW->backend();
    if (backend.isX11())
        return backend.traits().suggestsNoBorder;

    if (PROTO::xdgDecoration && PROTO::xdgShell) {
        const auto TOPLEVEL = toplevelOf(PWINDOW);
        if (!TOPLEVEL)
            return m_hidden; // going away
        if (const auto* DECO = decorationOf(TOPLEVEL))
            return DECO->mostRecentlyRequested == ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;
    }
    if (PROTO::serverDecorationKDE) {
        for (const auto& deco : PROTO::serverDecorationKDE->m_decos) {
            if (deco->m_surf && deco->m_surf == backend.surface())
                return deco->m_mostRecentlyRequested == ORG_KDE_KWIN_SERVER_DECORATION_MODE_CLIENT;
        }
    }
    return true;
}

static constexpr int XDG_WITH_CAPABILITIES = 5;

static bool canMinimize() {
    return g_pPluginSystem && std::ranges::any_of(g_pPluginSystem->getAllPlugins(), [](const auto* p) { return p && p->m_name == "minimize-request"; });
}

// Hyprland leaves out minimize, and a client then shows no button for it:
// https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/protocols/XDGShell.cpp#L170
static void tellButtons(const SP<CXDGToplevelResource>& toplevel, bool minimize) {
    if (toplevel->m_resource->version() < XDG_WITH_CAPABILITIES)
        return;
    std::array<uint32_t, 3> able = {XDG_TOPLEVEL_WM_CAPABILITIES_FULLSCREEN, XDG_TOPLEVEL_WM_CAPABILITIES_MAXIMIZE, XDG_TOPLEVEL_WM_CAPABILITIES_MINIMIZE};
    wl_array                list = {.size = (minimize ? 3 : 2) * sizeof(uint32_t), .alloc = 0, .data = able.data()};
    toplevel->m_resource->sendWmCapabilities(&list);
}

// Hyprland never says "client side" itself, and a client that obeys (Zed) hides its buttons:
// https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/protocols/XDGDecoration.cpp
static constexpr int MOST_ANSWERS = 4;

bool CHyprBar::tellDecoration(const SP<CXDGToplevelResource>& toplevel, bool allowed) {
    auto* deco = decorationOf(toplevel);
    if (!deco || !deco->good() || deco->m_resource->client() != toplevel->m_resource->client())
        return false;

    const bool OWN  = allowed && deco->mostRecentlyRequested == ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE;
    const auto MODE = OWN ? ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE : ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE;
    if (deco->mostRecentlySent == MODE || (OWN && ++m_toldOwnFrame > MOST_ANSWERS))
        return false;

    deco->m_resource->sendConfigure(MODE);
    deco->mostRecentlySent = MODE;
    return true;
}

void CHyprBar::tellWhoDrawsFrame() {
    const auto PWINDOW = m_pWindow.lock();
    if (!validMapped(PWINDOW) || PWINDOW->backend().isX11())
        return;
    const auto TOPLEVEL = toplevelOf(PWINDOW);
    if (!TOPLEVEL || !TOPLEVEL->good())
        return;

    const bool ALLOWED = g_pGlobalState->config.ownFrames->value();
    if (!ALLOWED)
        m_toldOwnFrame = 0;

    const bool MINIMIZE = ALLOWED && m_hidden && canMinimize();
    const bool BUTTONS  = MINIMIZE != m_toldMinimize;
    if (BUTTONS) {
        tellButtons(TOPLEVEL, MINIMIZE);
        m_toldMinimize = MINIMIZE;
    }
    if (!tellDecoration(TOPLEVEL, ALLOWED && m_hidden) && !BUTTONS)
        return;

    // The client takes it over with the next configure of its surface
    if (const auto SURFACE = TOPLEVEL->m_owner.lock())
        SURFACE->scheduleConfigure();
}
