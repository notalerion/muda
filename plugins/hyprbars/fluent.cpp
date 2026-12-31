// muda: caption buttons, app icon and focus colours like Windows 11.
// Everything here is only used while plugin:hyprbars:fluent is on.
// New: hyprbars itself draws round buttons with a letter, and none of the plugins of hyprwm draws flat ones.
#include "barDeco.hpp"
#include "globals.hpp"

#include <linux/input-event-codes.h>
#include <hyprland/src/config/supplementary/executor/Executor.hpp>
#include <hyprland/src/config/lua/ConfigManager.hpp>
#include <hyprland/src/config/lua/LuaCaller.hpp>
#include <hyprland/src/config/lua/objects/LuaWindow.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/plugins/PluginSystem.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>

// The decoration mode a client asked for, and the resource of a toplevel, have no public getter
#define private public
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/ServerDecorationKDE.hpp>
#include <hyprland/src/protocols/XDGDecoration.hpp>
#undef private

#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

#include <array>
#include <cairo/cairo.h>
#include <hyprgraphics/image/Image.hpp>

using namespace Render::GL;

static constexpr double BUTTON_WIDTH = 46, GLYPH = 10, ICON = 16, ICON_X = 8, TITLE_GAP = 6;
static constexpr int    OWN_MAXIMIZE_FROM_RIGHT = 1;
// dots: the glyphs are 5x5 dots on round plates
static constexpr double DOT_BUTTON_WIDTH = 24, DOT_PLATE = 18, DOT_PITCH = 2, DOT_MARGIN = 14;

static bool dots() {
    return g_pGlobalState->config.dots->value();
}

static double buttonWidth() {
    return dots() ? DOT_BUTTON_WIDTH : BUTTON_WIDTH;
}

// Free room between the last button and the edge: the round corner
static double buttonMargin() {
    return dots() ? DOT_MARGIN - (DOT_BUTTON_WIDTH - DOT_PLATE) : 0;
}

static CHyprColor       color(const SP<Config::Values::CColorValue>& value) {
    return CHyprColor{sc<uint64_t>(value->value())};
}

static SP<Render::ITexture> toTexture(cairo_surface_t* surface) {
    cairo_surface_flush(surface);
    auto tex = g_pHyprRenderer->createTexture(surface);
    cairo_surface_destroy(surface);
    return tex;
}

// 10 px glyphs with 1 px lines, drawn at the real scale so they stay sharp
static SP<Render::ITexture> glyph(const std::string& kind, const CHyprColor& col, float scale) {
    const auto KEY = std::format("{}/{:08x}/{}", kind, col.getAsHex(), scale);
    if (const auto IT = g_pGlobalState->textures.find(KEY); IT != g_pGlobalState->textures.end())
        return IT->second;

    const int    PX   = std::round(GLYPH * scale);
    const double LINE = std::max(1.0, std::floor(scale + 0.25)), HALF = LINE / 2;
    auto*        surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, PX, PX);
    auto*        cr      = cairo_create(surface);
    cairo_set_source_rgba(cr, col.r, col.g, col.b, col.a);
    cairo_set_line_width(cr, LINE);

    const auto ROUNDRECT = [&](double x, double y, double w, double h, double r) {
        cairo_new_sub_path(cr);
        cairo_arc(cr, x + w - r, y + r, r, -M_PI_2, 0);
        cairo_arc(cr, x + w - r, y + h - r, r, 0, M_PI_2);
        cairo_arc(cr, x + r, y + h - r, r, M_PI_2, M_PI);
        cairo_arc(cr, x + r, y + r, r, M_PI, 3 * M_PI_2);
        cairo_close_path(cr);
        cairo_stroke(cr);
    };

    if (kind == "minimize") {
        cairo_rectangle(cr, 0, std::floor(PX / 2.0), PX, LINE);
        cairo_fill(cr);
    } else if (kind == "maximize")
        ROUNDRECT(HALF, HALF, PX - LINE, PX - LINE, scale);
    else if (kind == "restore") {
        const double STEP = std::round(2 * scale), SIDE = PX - STEP;
        ROUNDRECT(HALF, STEP + HALF, SIDE - LINE, SIDE - LINE, scale);
        // the window behind: only its top and right edges show
        const double R = 2.5 * scale;
        cairo_move_to(cr, STEP, HALF);
        cairo_arc(cr, PX - HALF - R, HALF + R, R, -M_PI_2, 0);
        cairo_line_to(cr, PX - HALF, PX - STEP);
        cairo_stroke(cr);
    } else { // close
        cairo_move_to(cr, 0, 0);
        cairo_line_to(cr, PX, PX);
        cairo_move_to(cr, PX, 0);
        cairo_line_to(cr, 0, PX);
        cairo_stroke(cr);
    }
    cairo_destroy(cr);
    return g_pGlobalState->textures[KEY] = toTexture(surface);
}

// The same three as a dot matrix, for the nothing style: window-close, window-minimize,
// view-fullscreen and its reverse of the dotware set (modules/icons/CREDITS.md, GPL-3.0), at 5x5 dots
static SP<Render::ITexture> dotGlyph(const std::string& kind, const CHyprColor& col, float scale) {
    const auto KEY = std::format("dots/{}/{:08x}/{}", kind, col.getAsHex(), scale);
    if (const auto IT = g_pGlobalState->textures.find(KEY); IT != g_pGlobalState->textures.end())
        return IT->second;

    static const std::map<std::string, std::array<const char*, 5>> SHAPES = {
        {"close", {"#...#", ".#.#.", "..#..", ".#.#.", "#...#"}},
        {"maximize", {"##.##", "#...#", ".....", "#...#", "##.##"}},
        {"restore", {".#.#.", "##.##", ".....", "##.##", ".#.#."}},
        {"minimize", {".....", ".....", "#####", ".....", "....."}},
    };
    const auto SHAPE = SHAPES.find(kind);
    if (SHAPE == SHAPES.end())
        return nullptr;

    const int PITCH = std::max(2.0, std::round(DOT_PITCH * scale)), DOT = std::max(1, sc<int>(std::floor(PITCH * 0.6)));
    const int PX      = 4 * PITCH + DOT;
    auto*     surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, PX, PX);
    auto*     cr      = cairo_create(surface);
    cairo_set_source_rgba(cr, col.r, col.g, col.b, col.a);
    for (int y = 0; y < 5; ++y) {
        for (int x = 0; x < 5; ++x) {
            if (SHAPE->second[y][x] == '#')
                cairo_rectangle(cr, x * PITCH, y * PITCH, DOT, DOT);
        }
    }
    cairo_fill(cr);
    cairo_destroy(cr);
    return g_pGlobalState->textures[KEY] = toTexture(surface);
}

static SP<Render::ITexture> cornerPlate(const CHyprColor& col, int w, int h, double r) {
    const auto KEY = std::format("plate/{:08x}/{}/{}/{}", col.getAsHex(), w, h, r);
    if (const auto IT = g_pGlobalState->textures.find(KEY); IT != g_pGlobalState->textures.end())
        return IT->second;

    auto* surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
    auto* cr      = cairo_create(surface);
    cairo_set_source_rgba(cr, col.r, col.g, col.b, col.a);
    cairo_move_to(cr, 0, 0);
    cairo_arc(cr, w - r, r, r, -M_PI_2, 0);
    cairo_line_to(cr, w, h);
    cairo_line_to(cr, 0, h);
    cairo_fill(cr);
    cairo_destroy(cr);
    return g_pGlobalState->textures[KEY] = toTexture(surface);
}

static SP<Render::ITexture> icon(const std::string& path, float scale) {
    const auto KEY = std::format("{}/{}", path, scale);
    if (const auto IT = g_pGlobalState->textures.find(KEY); IT != g_pGlobalState->textures.end())
        return IT->second;

    // A file that cannot be read is remembered too: no second try on every frame
    auto&                 slot = g_pGlobalState->textures[KEY];
    const int             PX   = std::round(ICON * scale);
    Hyprgraphics::CImage  image(path, Vector2D{sc<double>(PX), sc<double>(PX)});
    if (!image.success() || !image.cairoSurface())
        return slot;

    const auto SIZE = image.cairoSurface()->size();
    if (SIZE.x < 1 || SIZE.y < 1)
        return slot;
    const double FIT     = PX / std::max(SIZE.x, SIZE.y);
    auto*        surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, PX, PX);
    auto*        cr      = cairo_create(surface);
    cairo_translate(cr, (PX - SIZE.x * FIT) / 2, (PX - SIZE.y * FIT) / 2);
    cairo_scale(cr, FIT, FIT);
    cairo_set_source_surface(cr, image.cairoSurface()->cairo(), 0, 0);
    cairo_pattern_set_filter(cairo_get_source(cr), CAIRO_FILTER_BEST);
    cairo_paint(cr);
    cairo_destroy(cr);
    return slot = toTexture(surface);
}

// %w in a command is the address of the window whose bar was used
std::string CHyprBar::forThisWindow(std::string cmd) {
    if (const auto POS = cmd.find("%w"); POS != std::string::npos)
        cmd.replace(POS, 2, std::format("0x{:x}", rc<uintptr_t>(m_pWindow.lock().get())));
    return cmd;
}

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

// Dialogs only get a close button
size_t CHyprBar::fluentButtonCount() {
    if (!validMapped(m_pWindow))
        return 0;
    const auto COUNT = g_pGlobalState->buttons.size();
    const auto FIT   = sc<size_t>(std::max(0.0, assignedBoxGlobal().w - buttonMargin()) / buttonWidth());
    return std::min({COUNT, FIT, m_pWindow->backend().traits().modal ? size_t{1} : COUNT});
}

int CHyprBar::fluentButtonAt(const Vector2D& coords) {
    const auto BOX = assignedBoxGlobal();
    if (coords.x < 0 || coords.y < 0 || coords.x >= BOX.w || coords.y >= BOX.h)
        return -1;
    // the margin belongs to the last button: the corner of a maximized window must hit it
    const auto INDEX = sc<size_t>(std::max(0.0, BOX.w - coords.x - buttonMargin()) / buttonWidth());
    return INDEX < fluentButtonCount() ? sc<int>(INDEX) : -1;
}

void CHyprBar::fluentHover() {
    int hovered = -1;
    if (!m_hidden)
        hovered = fluentButtonAt(cursorRelativeToBar());
    else if (!dots()) {
        const auto POS = g_pInputManager->getMouseCoordsInternal() - frameBox().pos();
        const auto W   = frameBox().w;
        if (POS.y >= 0 && POS.y < m_ownButtonsHeight && POS.x < W && POS.x >= std::max(0.0, W - 3 * BUTTON_WIDTH))
            hovered = sc<int>((W - POS.x - 0.01) / BUTTON_WIDTH);
    }
    // the full check is only worth it over a button: another window may cover it
    if (hovered >= 0 && (m_bDraggingThis || g_layoutManager->dragController()->target() || !inputIsValid(m_hidden)))
        hovered = -1;
    if (hovered == m_iFluentHovered)
        return;
    m_iFluentHovered = hovered;
    damageButtons();
    const bool MAXIMIZE = hovered >= 0 && (m_hidden ? hovered == OWN_MAXIMIZE_FROM_RIGHT : g_pGlobalState->buttons[hovered].icon == "maximize");
    tellMaximize(MAXIMIZE && !g_pInputManager->hasHeldButtons() ? "over" : "left");
}

void CHyprBar::damageButtons() {
    if (!m_hidden)
        return damageEntire();
    const auto BOX = frameBox();
    g_pHyprRenderer->damageBox(CBox{BOX.x + BOX.w - 3 * BUTTON_WIDTH, BOX.y, 3 * BUTTON_WIDTH, m_ownButtonsHeight});
}

// The window moves once the pointer does
void CHyprBar::awaitMove() {
    m_bTouchEv     = false;
    m_touchId      = 0;
    m_pressedAt    = g_pInputManager->getMouseCoordsInternal();
    m_bDragPending = true;
}

void CHyprBar::setOwnButtons(double height) {
    m_ownButtonsHeight = std::clamp(height, 0.0, 100.0);
    m_iFluentHovered   = -1;
    m_ownPressed       = -1;
    if (validMapped(m_pWindow))
        damageButtons();
}

// The window with its bar, without the border
CBox CHyprBar::frameBox() {
    using Desktop::View::IGeometric;
    const auto   PWINDOW = m_pWindow.lock();
    const auto   POS     = PWINDOW->position(IGeometric::GEOMETRIC_CURRENT);
    const auto   SIZE    = PWINDOW->size(IGeometric::GEOMETRIC_CURRENT);
    const double BAR     = m_hidden ? 0 : g_pGlobalState->config.barHeight->value();
    return {POS.x, POS.y - BAR, SIZE.x, SIZE.y + BAR};
}

// Not an edge: the title row of a client that shows a hand there (kitty)
static constexpr uint8_t OWN_ROW = 1 << 7;

// Which edges a press would pull. Hyprland takes the nearest corner and knows nothing of the bar.
uint8_t CHyprBar::edgeUnderPointer() {
    static const auto EXTENDGRAB = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");
    static constexpr double CORNER = 16;

    const auto PWINDOW = m_pWindow.lock();
    if (!g_pGlobalState->config.enabled->value() || m_bClosing || !validMapped(PWINDOW) || !PWINDOW->isFloating())
        return 0;

    const auto   BOX  = frameBox();
    const auto   POS  = g_pInputManager->getMouseCoordsInternal();
    const double GRAB = PWINDOW->presentation().borderSize() + *EXTENDGRAB;
    if (!g_pGlobalState->config.edges->value())
        return 0;
    const bool   ROW  = m_hidden && !dots() && m_ownButtonsHeight > 0 && BOX.containsPoint(POS) && POS.y < BOX.y + m_ownButtonsHeight;
    if (ROW)
        return !PWINDOW->hasPopupAt(POS) && inputIsValid(true) ? OWN_ROW : 0;
    if (BOX.containsPoint(POS) || !BOX.copy().expand(GRAB).containsPoint(POS))
        return 0;
    if (!PWINDOW->m_workspace || !PWINDOW->m_workspace->visible() || Fullscreen::controller()->isFullscreen(PWINDOW) || PWINDOW->backend().traits().overrideRedirect ||
        PWINDOW->hasPopupAt(POS))
        return 0;
    const auto MIN = PWINDOW->layoutTarget()->minSize(), MAX = PWINDOW->layoutTarget()->maxSize();
    if (MIN && MAX && *MIN == *MAX)
        return 0;
    if (!inputIsValid(true))
        return 0;

    uint8_t edge = 0;
    if (POS.y < BOX.y + CORNER)
        edge |= Layout::CORNER_TOP;
    else if (POS.y >= BOX.y + BOX.h - CORNER)
        edge |= Layout::CORNER_BOTTOM;
    if (POS.x < BOX.x + CORNER)
        edge |= Layout::CORNER_LEFT;
    else if (POS.x >= BOX.x + BOX.w - CORNER)
        edge |= Layout::CORNER_RIGHT;
    return edge;
}

static const char* pointerOf(uint8_t edge) {
    if (edge == OWN_ROW)
        return "left_ptr";
    const bool VERTICAL = edge & (Layout::CORNER_TOP | Layout::CORNER_BOTTOM), HORIZONTAL = edge & (Layout::CORNER_LEFT | Layout::CORNER_RIGHT);
    if (VERTICAL && HORIZONTAL)
        return edge == Layout::CORNER_TOPLEFT || edge == Layout::CORNER_BOTTOMRIGHT ? "nwse-resize" : "nesw-resize";
    return VERTICAL ? "ns-resize" : "ew-resize";
}

void CHyprBar::leaveEdge() {
    m_edge = 0;
    if (!g_pGlobalState || g_pGlobalState->edgeOwner != this)
        return;
    g_pGlobalState->edgeOwner = nullptr;
    Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_WINDOW_EDGE);
}

void CHyprBar::fluentEdge() {
    if (g_layoutManager->dragController()->target())
        return;
    if (m_edge == OWN_ROW && g_pInputManager->hasHeldButtons())
        return;
    auto       edge  = g_pInputManager->hasHeldButtons() ? uint8_t{0} : edgeUnderPointer();
    const auto OWNER = g_pGlobalState->edgeOwner;
    if (edge && OWNER && OWNER != this && Desktop::focusState()->window() != m_pWindow)
        edge = 0; // two frames side by side: the one in use, else the first
    if (edge == m_edge)
        return;
    if (!edge)
        return leaveEdge();
    m_edge = edge;
    if (OWNER && OWNER != this)
        OWNER->m_edge = 0;
    g_pGlobalState->edgeOwner = this;
    Pointer::Cursor::overrideController->setOverride(pointerOf(edge), Pointer::Cursor::CURSOR_OVERRIDE_WINDOW_EDGE);
}

bool CHyprBar::startEdgeResize(Event::SCallbackInfo& info) {
    if (info.cancelled || g_pGlobalState->edgeOwner != this || !m_edge || g_layoutManager->dragController()->target())
        return false;
    const auto EDGE = edgeUnderPointer();
    if (!EDGE)
        leaveEdge();
    if (!EDGE || EDGE == OWN_ROW)
        return false;
    const auto PWINDOW = m_pWindow.lock();
    if (Desktop::focusState()->window() != PWINDOW)
        Desktop::focusState()->fullWindowFocus(PWINDOW, Desktop::FOCUS_REASON_CLICK);
    Desktop::windowState()->raise(PWINDOW);
    g_layoutManager->beginDragTarget(PWINDOW->layoutTarget(), MBIND_RESIZE, sc<Layout::eRectCorner>(EDGE));
    Pointer::Cursor::overrideController->setOverride(pointerOf(EDGE), Pointer::Cursor::CURSOR_OVERRIDE_SPECIAL_ACTION);

    // Hyprland sees neither the press nor the release: handleUpEvent ends it
    info.cancelled   = true;
    m_bCancelledDown = true;
    m_bDraggingThis  = true;
    m_bDragPending   = false;
    m_bTouchEv       = false;
    callDragHook("press");
    return true;
}

void CHyprBar::fluentRelease() {
    const int PRESSED = m_iFluentPressed;
    m_iFluentPressed  = -1;
    if (!validMapped(m_pWindow))
        return;
    damageEntire();
    if (inputIsValid() && fluentButtonAt(cursorRelativeToBar()) == PRESSED)
        Config::Supplementary::executor()->spawn(forThisWindow(g_pGlobalState->buttons[PRESSED].cmd));
}

// Only for the mouse, and one release for each press
void CHyprBar::callDragHook(const char* what) {
    const bool PRESS = what[0] == 'p';
    if (m_bTouchEv || PRESS == m_bHookPressed)
        return;
    m_bHookPressed = PRESS;
    tellLua(what);
}

void CHyprBar::tellMaximize(const char* what) {
    const bool OVER = what[0] == 'o';
    if (OVER == m_bOnMaximize)
        return;
    m_bOnMaximize = OVER;
    tellLua(what);
}

void CHyprBar::tellLua(const char* what) {
    const auto MGR = Config::Lua::mgr();
    if (!MGR || !g_pGlobalState->dragHook.state())
        return;
    (void)MGR->caller().call(g_pGlobalState->dragHook, Config::Lua::CLuaCaller::LUA_TIMEOUT_EVENT_CALLBACK_MS, "hyprbars drag hook", [&](lua_State* L) {
        lua_pushstring(L, what);
        Config::Lua::Objects::CLuaWindow::push(L, m_pWindow);
        return 2;
    });
}

// Only the left button drags and presses. The right one opens the window's menu, on release.
void CHyprBar::fluentOtherButton(Event::SCallbackInfo& info, const IPointer::SButtonEvent& e) {
    const auto OVERBAR = [this] {
        const auto BOX = assignedBoxGlobal();
        const auto POS = cursorRelativeToBar();
        return inputIsValid() && VECINRECT(POS, 0, 0, BOX.w, g_pGlobalState->config.barHeight->value() - 1) && !m_pWindow->hasPopupAt(POS + BOX.pos());
    };

    if (e.state == WL_POINTER_BUTTON_STATE_PRESSED) {
        if (!OVERBAR())
            return;
        m_fluentOtherPressed = e.button;
        info.cancelled       = true;
        const auto PWINDOW   = m_pWindow.lock();
        if (Desktop::focusState()->window() != PWINDOW)
            Desktop::focusState()->fullWindowFocus(PWINDOW, Desktop::FOCUS_REASON_CLICK);
        return;
    }

    if (m_fluentOtherPressed != e.button)
        return;
    m_fluentOtherPressed = 0;
    info.cancelled       = true;
    const auto COMMAND   = g_pGlobalState->config.onRightClick->value();
    if (e.button == BTN_RIGHT && !COMMAND.empty() && validMapped(m_pWindow) && OVERBAR())
        Config::Supplementary::executor()->spawn(forThisWindow(COMMAND));
}

CHyprColor CHyprBar::fluentBarColor() {
    const auto INACTIVE = color(g_pGlobalState->config.barColorInactive);
    return Desktop::focusState()->window() == m_pWindow || INACTIVE.a == 0 ? color(g_pGlobalState->config.barColor) : INACTIVE;
}

void CHyprBar::renderFluent(Render::CRenderContext& ctx, const CBox& bar, float scale, float a) {
    const auto  PWINDOW = m_pWindow.lock();
    const auto& cfg     = g_pGlobalState->config;
    const bool  FOCUSED = Desktop::focusState()->window() == PWINDOW;
    const auto  TEXT    = FOCUSED ? m_bForcedTitleColor.value_or(color(cfg.textColor)) : color(cfg.textColorInactive);
    const auto  COUNT   = fluentButtonCount();
    const auto  WIDTH   = buttonWidth() * scale;
    const auto  MARGIN  = buttonMargin() * scale;
    // Windows centres in the caption with its border, and rounds up
    const auto  BORDER  = std::round(PWINDOW->presentation().borderSize() * scale);
    const auto  CENTRED = [&](double height) { return bar.y + std::floor((bar.h + BORDER - height) / 2) - BORDER; };

    const bool  SHOWN   = !cfg.buttonsOnHover->value() || m_bBarHovered;

    for (size_t i = 0; SHOWN && i < COUNT; ++i) {
        const auto& button  = g_pGlobalState->buttons[i];
        const bool  HOVERED = m_iFluentHovered == sc<int>(i);
        const bool  CLOSE   = button.icon == "close";
        const bool  PRESSED = HOVERED && m_iFluentPressed == sc<int>(i);
        const auto  RIGHT   = std::round(bar.x + bar.w - MARGIN - WIDTH * i);
        const auto  LEFT    = std::round(bar.x + bar.w - MARGIN - WIDTH * (i + 1));

        if (HOVERED) {
            auto col = CLOSE ? color(cfg.closeHoverColor) : color(cfg.buttonHoverColor);
            const bool DARKER = CLOSE && PRESSED && cfg.edges->value();
            if (DARKER)
                col = CHyprColor(col.r * 0.9, col.g * 0.9, col.b * 0.9, col.a);
            col.a *= a * (PRESSED && !DARKER ? (CLOSE ? 0.9F : 0.67F) : 1.F);
            CBox       plate = {LEFT, bar.y, RIGHT - LEFT, bar.h};
            const auto DISC  = std::round(DOT_PLATE * scale);
            if (dots())
                plate = {std::round((LEFT + RIGHT - DISC) / 2), CENTRED(DISC), DISC, DISC};
            // the last button follows the round corner of the window
            const auto R = i == 0 && !dots() ? PWINDOW->presentation().rounding() * scale : 0;
            if (const auto TEX = R > 0 ? cornerPlate(col, plate.w, std::round(plate.h), R) : nullptr; TEX)
                g_pHyprOpenGL->renderTexture(ctx, TEX, plate.round(), {});
            else
                g_pHyprOpenGL->renderRect(ctx, plate, col, {.round = dots() ? sc<int>(DISC / 2) : 0, .roundingPower = 2.F});
        }

        const bool MAXIMIZED = button.icon == "maximize" && Fullscreen::controller()->isFullscreen(PWINDOW);
        const auto GLYPHCOL  = HOVERED ? (CLOSE ? CHyprColor(1, 1, 1, 1) : color(cfg.textColor)) : TEXT;
        const auto TEX       = (dots() ? dotGlyph : glyph)(MAXIMIZED ? "restore" : button.icon, GLYPHCOL, scale);
        if (!TEX)
            continue;
        CBox pos = {(LEFT + RIGHT - TEX->m_size.x) / 2, CENTRED(TEX->m_size.y), TEX->m_size.x, TEX->m_size.y};
        if (button.icon == "minimize" && !dots())
            pos.x += std::round(scale); // as in Windows
        g_pHyprOpenGL->renderTexture(ctx, TEX, pos.round(), {.a = PRESSED ? a * 0.7F : a});
    }

    double x = (dots() ? DOT_MARGIN : ICON_X) * scale;
    if (!m_szIcon.empty() && !dots()) {
        if (const auto TEX = icon(m_szIcon, scale); TEX) {
            CBox pos = {bar.x + x, CENTRED(TEX->m_size.y), TEX->m_size.x, TEX->m_size.y};
            g_pHyprOpenGL->renderTexture(ctx, TEX, pos.round(), {.a = a});
            x += (ICON + TITLE_GAP) * scale;
        }
    }

    const auto TITLE = m_forcedTitle.value_or(PWINDOW->metadata().title());
    const int  ROOM  = bar.w - x - WIDTH * COUNT - MARGIN - ICON_X * scale;
    if (!cfg.barTitleEnabled->value() || TITLE.empty() || ROOM < 1)
        return;
    // While the width moves, the text is made once, for the width it is going to, and cut at the
    // room there is now. A text that fits stays right for every smaller room it still fits in.
    using Desktop::View::IGeometric;
    const auto   GROWS  = PWINDOW->size(IGeometric::GEOMETRIC_GOAL).x - PWINDOW->size(IGeometric::GEOMETRIC_CURRENT).x;
    const bool   MOVES  = GROWS != 0;
    const int    NEEDED = std::max(1, ROOM + sc<int>(std::ceil(GROWS * scale)));
    const auto   KEY    = std::format("{}/{:08x}/{}", TITLE, TEXT.getAsHex(), scale);
    if (KEY != m_szFluentTitleKey || !m_pTextTex || NEEDED > m_iFluentTitleRoom || (!MOVES && m_pTextTex->m_size.x > ROOM)) {
        m_szFluentTitleKey = KEY;
        m_iFluentTitleRoom = NEEDED + (MOVES ? sc<int>(std::ceil(4 * scale)) : 0); // the steps of a movement are rounded
        m_pTextTex         = g_pHyprRenderer->renderText(TITLE, TEXT, std::round(cfg.barTextSize->value() * scale), false, cfg.barTextFont->value(), m_iFluentTitleRoom,
                                                         cfg.barTextWeight->value().m_value);
    }
    if (!m_pTextTex)
        return;
    CBox pos = {bar.x + x, CENTRED(m_pTextTex->m_size.y) + (dots() ? std::round(scale) : 0), m_pTextTex->m_size.x, m_pTextTex->m_size.y};
    pos.round();
    CRegion clip; // empty: all of it
    if (pos.w > ROOM)
        clip.add(CBox{pos.x, pos.y, sc<double>(ROOM), pos.h});
    g_pHyprOpenGL->renderTexture(ctx, m_pTextTex, pos, {.a = a, .clipRegion = clip});
}

// Hyprland rounds all four corners of the content, also the two under the bar, where the
// bar's colour would show. This decoration draws those two corners again, square.
class CCornerPassElement : public IPassElement {
  public:
    SP<CWLSurfaceResource> surface;
    CBox                   box; // of the content, monitor-local, logical
    double                 size = 0;

    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
        const auto SCALE = ctx.m_data.pMonitor->m_scale;
        const auto TEX   = surface->m_current.texture;
        if (!TEX || !TEX->ok())
            return {};
        const auto BOX  = box.copy().scale(SCALE).round();
        const auto SIDE = std::ceil(size * SCALE);
        CRegion    corners;
        corners.add(CBox{BOX.x, BOX.y, SIDE, SIDE});
        corners.add(CBox{BOX.x + BOX.w - SIDE, BOX.y, SIDE, SIDE});
        g_pHyprOpenGL->renderTexture(ctx, TEX, BOX, {.surface = surface, .clipRegion = corners});
        return {};
    }
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    std::optional<CBox> boundingBox(Render::CRenderContext&) override {
        return CBox{box.x, box.y, box.w, size};
    }
    const char* passName() override {
        return "CCornerPassElement";
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

class COwnButtonPassElement : public IPassElement {
  public:
    WP<CHyprBar>                  bar;
    Vector2D                      topRight; // monitor-local, logical
    float                         a = 1;

    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
        if (bar)
            bar->renderOwnButton(ctx, topRight, ctx.m_data.pMonitor->m_scale, a);
        return {};
    }
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    std::optional<CBox> boundingBox(Render::CRenderContext&) override {
        return CBox{topRight.x - 3 * BUTTON_WIDTH, topRight.y, 3 * BUTTON_WIDTH, 100};
    }
    const char* passName() override {
        return "COwnButtonPassElement";
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

// The light over a button the client has drawn; the red one hides the sign, so it is drawn again
void CHyprBar::renderOwnButton(Render::CRenderContext& ctx, const Vector2D& topRight, float scale, float a) {
    const auto PWINDOW = m_pWindow.lock();
    if (!PWINDOW || m_iFluentHovered < 0 || (m_ownPressed >= 0 && m_ownPressed != m_iFluentHovered))
        return;
    const auto& cfg     = g_pGlobalState->config;
    const bool  CLOSE   = m_iFluentHovered == 0;
    const bool  PRESSED = m_ownPressed == m_iFluentHovered;
    const auto RIGHT = std::round((topRight.x - BUTTON_WIDTH * m_iFluentHovered) * scale), LEFT = std::round((topRight.x - BUTTON_WIDTH * (m_iFluentHovered + 1)) * scale);
    const CBox PLATE = CBox{LEFT, topRight.y * scale, RIGHT - LEFT, m_ownButtonsHeight * scale}.round();
    auto       col   = CLOSE ? color(cfg.closeHoverColor) : color(cfg.buttonHoverColor);
    if (PRESSED && CLOSE)
        col = CHyprColor(col.r * 0.9, col.g * 0.9, col.b * 0.9, col.a);
    col.a *= PRESSED && !CLOSE ? a * 0.67F : a;
    const auto R = CLOSE ? PWINDOW->presentation().rounding() * scale : 0;
    if (const auto TEX = R > 0 ? cornerPlate(col, PLATE.w, PLATE.h, R) : nullptr; TEX)
        g_pHyprOpenGL->renderTexture(ctx, TEX, PLATE, {});
    else
        g_pHyprOpenGL->renderRect(ctx, PLATE, col, {});
    if (!CLOSE)
        return;
    if (const auto TEX = glyph("close", CHyprColor(1, 1, 1, 1), scale); TEX)
        g_pHyprOpenGL->renderTexture(ctx, TEX, CBox{PLATE.x + (PLATE.w - TEX->m_size.x) / 2, PLATE.y + (PLATE.h - TEX->m_size.y) / 2, TEX->m_size.x, TEX->m_size.y}.round(),
                                     {.a = PRESSED ? a * 0.7F : a});
}

CCornerDeco::CCornerDeco(PHLWINDOW window, SP<CHyprBar> bar) : IHyprWindowDecoration(window), m_window(window), m_bar(bar) {
    ;
}

SDecorationPositioningInfo CCornerDeco::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.policy = DECORATION_POSITION_ABSOLUTE;
    return info;
}

void CCornerDeco::draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) {
    const auto PWINDOW = m_window.lock();
    if (m_bar && m_bar->m_hidden && m_bar->m_ownButtonsHeight > 0 && m_bar->m_iFluentHovered >= 0 && validMapped(PWINDOW) && g_pGlobalState->config.enabled->value() &&
        g_pGlobalState->config.fluent->value() && !dots()) {
        const auto BOX      = m_bar->frameBox();
        auto       element  = makeUnique<COwnButtonPassElement>();
        element->bar        = m_bar;
        element->topRight   = Vector2D{BOX.x + BOX.w, BOX.y} + presentation.workspaceOffset + presentation.floatingOffset - monitor->m_position;
        element->a          = a;
        Render::IHyprRenderer::addPassElement(ctx, std::move(element));
        return;
    }
    if (!g_pGlobalState->config.fluent->value() || !m_bar || !m_bar->visible() || !validMapped(PWINDOW) || a < 1.F)
        return;

    const auto R       = PWINDOW->presentation().rounding();
    const auto SURFACE = PWINDOW->backend().surface();
    const auto SIZE    = PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    if (R <= 0 || !SURFACE || SURFACE->m_current.size != SIZE)
        return;
    // drawing twice only gives the same colour where the content is opaque
    const CRegion TOP{CBox{0, 0, SIZE.x, R}};
    if (!TOP.copy().subtract(SURFACE->m_current.opaque).empty())
        return;

    auto element     = makeUnique<CCornerPassElement>();
    element->surface = SURFACE;
    element->size    = R;
    element->box     = CBox{PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT) + presentation.workspaceOffset + presentation.floatingOffset - monitor->m_position, SIZE};
    Render::IHyprRenderer::addPassElement(ctx, std::move(element));
}

// The shadow of a focused window is not one falloff: a close one, and a deep one that only
// shows below. Values fitted to captures, see docs/reviews/windows-fidelity.md in muda.
struct SShadowLayer {
    double range, y, inset;
};
static constexpr SShadowLayer SHADOW_NEAR = {40, 8, 0}, SHADOW_DEEP = {44, 60, 44}, SHADOW_UNFOCUSED = {22, 3, 0};
// How far they reach from the frame, the same with and without focus: what a change of focus
// leaves behind is then always painted over. One pixel more for rounding.
static constexpr double SHADOW_SIDE = 41, SHADOW_TOP = 33, SHADOW_BOTTOM = 61;
static_assert([] {
    for (const auto& l : {SHADOW_NEAR, SHADOW_DEEP, SHADOW_UNFOCUSED}) {
        const double GROW = l.range - l.inset;
        if (GROW >= SHADOW_SIDE || GROW - l.y >= SHADOW_TOP || GROW + l.y >= SHADOW_BOTTOM)
            return false;
    }
    return true;
}());

class CFluentShadowPassElement : public IPassElement {
  public:
    PHLWINDOWREF                      window;
    CBox                              box; // monitor-local, logical
    double                            round = 0;
    float                             a     = 1;
    Render::SWindowRenderPresentation presentation;

    std::vector<UP<IPassElement>>     draw(Render::CRenderContext& ctx) override {
        const auto PWINDOW = window.lock();
        if (!PWINDOW)
            return {};
        const auto SCALE   = ctx.m_data.pMonitor->m_scale;
        const bool FOCUSED = Desktop::focusState()->window() == PWINDOW;
        const auto COL     = color(FOCUSED ? g_pGlobalState->config.shadowColor : g_pGlobalState->config.shadowColorInactive);

        if (COL.a <= 0) // shadows switched off
            return {};

        ctx.m_data.currentWindow = window; // cuts the window out of its shadow
        const auto LAYER         = [&](const SShadowLayer& l) {
            const auto GROW = l.range - l.inset;
            const auto BOX  = CBox{box.x - GROW, box.y - GROW + l.y, box.w + 2 * GROW, box.h + 2 * GROW}.scale(SCALE).round();
            if (BOX.w > 2 * l.range * SCALE && BOX.h > 2 * l.range * SCALE)
                g_pHyprOpenGL->renderRoundedShadow(ctx, BOX, std::round(round * SCALE), PWINDOW->presentation().roundingPower(), std::round(l.range * SCALE),
                                                   Config::CGradientValueData{COL}, a, presentation);
        };
        if (FOCUSED) {
            LAYER(SHADOW_DEEP);
            LAYER(SHADOW_NEAR);
        } else
            LAYER(SHADOW_UNFOCUSED);
        ctx.m_data.currentWindow.reset();
        return {};
    }
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    std::optional<CBox> boundingBox(Render::CRenderContext&) override {
        return box.copy().addExtents({{SHADOW_SIDE, SHADOW_TOP}, {SHADOW_SIDE, SHADOW_BOTTOM}});
    }
    const char* passName() override {
        return "CFluentShadowPassElement";
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

CFluentShadowDeco::CFluentShadowDeco(PHLWINDOW window) : IHyprWindowDecoration(window), m_window(window) {
    ;
}

static bool drawsShadow() {
    return g_pGlobalState->config.fluent->value() && g_pGlobalState->config.enabled->value();
}

SDecorationPositioningInfo CFluentShadowDeco::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.policy = DECORATION_POSITION_ABSOLUTE;
    info.edges  = DECORATION_EDGE_BOTTOM | DECORATION_EDGE_LEFT | DECORATION_EDGE_RIGHT | DECORATION_EDGE_TOP;
    if (const auto WINDOW = m_window.lock(); WINDOW && drawsShadow()) { // around the border, and above the bar
        const double BORDER = WINDOW->presentation().borderSize();
        info.desiredExtents = {{SHADOW_SIDE + BORDER, SHADOW_TOP + BORDER + g_pGlobalState->config.barHeight->value()}, {SHADOW_SIDE + BORDER, SHADOW_BOTTOM + BORDER}};
    }
    return info;
}

void CFluentShadowDeco::damageEntire() {
    if (!validMapped(m_window) || !drawsShadow())
        return;
    const auto PWINDOW = m_window.lock();
    CBox       box     = {PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT), PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT)};
    g_pHyprRenderer->damageBox(box.addExtents(getPositioningInfo().desiredExtents));
}

void CFluentShadowDeco::draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) {
    const auto PWINDOW = m_window.lock();
    if (!drawsShadow() || !validMapped(PWINDOW) || !PWINDOW->m_ruleApplicator->decorate().valueOrDefault() || PWINDOW->m_ruleApplicator->noShadow().valueOrDefault())
        return;
    const auto TRAITS = PWINDOW->backend().traits();
    if (TRAITS.overrideRedirect || TRAITS.suggestsNoBorder)
        return;

    const auto R          = PWINDOW->presentation().rounding();
    auto       element    = makeUnique<CFluentShadowPassElement>();
    element->window       = PWINDOW;
    element->box          = g_pDecorationPositioner->getBoxWithIncludedDecos(PWINDOW).translate(presentation.workspaceOffset + presentation.floatingOffset - monitor->m_position);
    element->round        = R > 0 ? R + PWINDOW->presentation().borderSize() : 0;
    element->a            = a;
    element->presentation = presentation;
    Render::IHyprRenderer::addPassElement(ctx, std::move(element));
}
