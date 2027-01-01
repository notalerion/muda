// muda: what we add to the settings and the Lua functions of hyprbars
// New: hyprbars has neither, see fluent.hpp
#include "fluent.hpp"

#include <hyprland/src/config/lua/ConfigManager.hpp>
#include <hyprland/src/config/lua/bindings/LuaBindingsInternal.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

using namespace Config::Lua::Bindings;

static WP<CHyprBar> barOf(const PHLWINDOW& window) {
    const auto& all = g_pGlobalState->bars;
    const auto  IT  = std::ranges::find_if(all, [&](const auto& bar) { return bar && window && bar->getOwner() == window; });
    return IT == all.end() ? WP<CHyprBar>{} : *IT;
}

static int setIcon(lua_State* L) {
    const auto WINDOW = Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.hyprbars.set_icon");
    if (!WINDOW)
        return Internal::configError(L, "hl.plugin.hyprbars.set_icon: expected a window");
    if (const auto BAR = barOf(WINDOW))
        BAR->setIcon(luaL_optstring(L, 2, ""));
    return 0;
}

// A window that draws minimize, maximize and close itself, 46 wide and this high in its corner, but
// is not told of the pointer (kitty): the plugin lights them. 0 or nil ends it.
static int setOwnButtons(lua_State* L) {
    if (const auto BAR = barOf(Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.hyprbars.set_own_buttons")))
        BAR->setOwnButtons(luaL_optnumber(L, 2, 0));
    return 0;
}

// For code that has to know where the frame of a window starts
static int hasBar(lua_State* L) {
    const auto BAR = barOf(Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.hyprbars.has_bar"));
    lua_pushboolean(L, BAR && BAR->visible());
    return 1;
}

// For a window that draws its own title row but cannot ask to be moved (kitty): the pointer
// takes hold of it, as with xdg_toplevel.move. Ends with the button, so only while one is held.
static int startMove(lua_State* L) {
    const auto WINDOW = Internal::windowFromLuaSelectorOrObject(L, 1, "hl.plugin.hyprbars.start_move");
    const auto BAR    = barOf(WINDOW);
    if (!WINDOW || !validMapped(WINDOW))
        return 0;
    if (lua_toboolean(L, 2)) {
        if (BAR) {
            lua_pushboolean(L, BAR->awaitMove(true));
        } else if (g_pInputManager->hasHeldButtons()) {
            WINDOW->layoutTarget()->warpPositionSize();
            g_layoutManager->beginDragTarget(WINDOW->layoutTarget(), MBIND_MOVE);
            lua_pushboolean(L, g_layoutManager->dragController()->target() == WINDOW->layoutTarget());
        } else {
            lua_pushboolean(L, false);
        }
        return 1;
    }
    if (!g_pInputManager->hasHeldButtons() || g_layoutManager->dragController()->target())
        return 0;
    if (BAR && g_pGlobalState->config.edges->value())
        BAR->awaitMove();
    else
        g_layoutManager->beginDragTarget(WINDOW->layoutTarget(), MBIND_MOVE);
    return 0;
}

// The bar keeps its presses from Hyprland, so binds never see them. This tells Lua when the
// mouse takes hold of a bar, or of the edge above it, and when it lets go. nil removes it.
static int setDragHook(lua_State* L) {
    const auto MGR = Config::Lua::mgr();
    if (lua_isnoneornil(L, 1))
        g_pGlobalState->dragHook = {};
    else if (lua_isfunction(L, 1) && MGR)
        g_pGlobalState->dragHook = Config::Lua::CLuaRef(MGR->luaStateLifetime(), L, 1);
    else
        return Internal::configError(L, "hl.plugin.hyprbars.set_drag_hook: expected a function or nil");
    return 0;
}

template <typename Value, typename Standard>
static void option(SP<Value>& at, const char* name, const char* about, Standard standard) {
    at = makeShared<Value>(name, about, standard);
    HyprlandAPI::addConfigValueV2(PHANDLE, at);
}

static void addOptions() {
    auto& cfg = g_pGlobalState->config;
    option(cfg.fluent, "plugin:hyprbars:fluent", "Draw flat caption buttons, icon and title", false);
    option(cfg.onRightClick, "plugin:hyprbars:on_right_click", "Command to run on right click of the bar, with fluent", "");
    option(cfg.edges, "plugin:hyprbars:edges", "fluent: each edge of a loose window resizes in its own direction only, the bar counts to the frame", false);
    option(cfg.ownFrames, "plugin:hyprbars:own_frames", "A client that asks to draw its own frame is told that it does", false);
    option(cfg.moveCursor, "plugin:hyprbars:move_cursor", "Pointer while a window is moved. Empty: Hyprland's own", "");
    option(cfg.dotGlyphs, "plugin:hyprbars:dot_glyphs", "fluent: the signs of the buttons are a matrix of dots, not lines", false);
    option(cfg.buttonWidth, "plugin:hyprbars:button_width", "fluent: width of each button", 46);
    option(cfg.buttonMargin, "plugin:hyprbars:button_margin", "fluent: room between the last button and the edge", 0);
    option(cfg.buttonPlate, "plugin:hyprbars:button_plate", "fluent: size of the disc under the pointer. 0: the whole button", 0);
    option(cfg.iconSize, "plugin:hyprbars:icon_size", "fluent: size of the icon of the program. 0: none", 16);
    option(cfg.contentPadding, "plugin:hyprbars:content_padding", "fluent: room before the icon or the title", 8);
    option(cfg.titleDrop, "plugin:hyprbars:title_drop", "fluent: how much lower than the middle the title is", 0);
    option(cfg.barColorInactive, "plugin:hyprbars:bar_color_inactive", "fluent: bar colour without focus. 0x00000000 means the same", 0x00000000);
    option(cfg.textColorInactive, "plugin:hyprbars:col.text_inactive", "fluent: title and glyph colour without focus", 0xff797979);
    option(cfg.buttonHoverColor, "plugin:hyprbars:col.button_hover", "fluent: plate under the pointer", 0x0fffffff);
    option(cfg.closeHoverColor, "plugin:hyprbars:col.close_hover", "fluent: plate of the close button under the pointer", 0xffc42b1c);
    option(cfg.shadowColor, "plugin:hyprbars:col.shadow", "fluent: shadow of the focused window", 0x2a000000);
    option(cfg.shadowColorInactive, "plugin:hyprbars:col.shadow_inactive", "fluent: shadow of the other windows", 0x1a000000);
}

void Fluent::start() {
    addOptions();
    HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "set_icon", setIcon);
    HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "set_own_buttons", setOwnButtons);
    HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "has_bar", hasBar);
    HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "set_drag_hook", setDragHook);
    HyprlandAPI::addLuaFunction(PHANDLE, "hyprbars", "start_move", startMove);

    static auto onPointer = Pointer::Cursor::overrideController->m_events.overrideChanged.listen([](const std::string& shape) {
        const auto WANTED = g_pGlobalState->config.moveCursor->value();
        if (shape == "grabbing" && !WANTED.empty() && WANTED != shape && g_layoutManager->dragController()->target())
            Pointer::Cursor::overrideController->setOverride(WANTED, Pointer::Cursor::CURSOR_OVERRIDE_SPECIAL_ACTION);
    });
}

void Fluent::stop() {
    g_pGlobalState->dragHook = {};
    for (const auto* drawn : {"CCornerPassElement", "COwnButtonPassElement", "CFluentShadowPassElement"})
        g_pHyprRenderer->context().m_pass.removeAllOfType(drawn);
    Pictures::forget();
}
