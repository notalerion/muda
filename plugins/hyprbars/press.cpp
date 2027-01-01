// muda: what the pointer does on the bar and on the edges of the frame
// New: hyprbars itself draws round buttons with a letter, and none of the plugins of hyprwm draws flat ones.
#include "fluent.hpp"

#include <hyprland/src/config/supplementary/executor/Executor.hpp>
#include <hyprland/src/config/lua/ConfigManager.hpp>
#include <hyprland/src/config/lua/LuaCaller.hpp>
#include <hyprland/src/config/lua/objects/LuaWindow.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>
#include <linux/input-event-codes.h>

static constexpr int OWN_BUTTONS = 3, OWN_MAXIMIZE_FROM_RIGHT = 1;

// %w in a command is the address of the window whose bar was used
std::string CHyprBar::forThisWindow(std::string cmd) {
    if (const auto POS = cmd.find("%w"); POS != std::string::npos)
        cmd.replace(POS, 2, std::format("0x{:x}", rc<uintptr_t>(m_pWindow.lock().get())));
    return cmd;
}

// Dialogs only get a close button
size_t CHyprBar::fluentButtonCount() {
    if (!validMapped(m_pWindow))
        return 0;
    const auto LOOK  = barLook();
    const auto COUNT = g_pGlobalState->buttons.size();
    const auto FIT   = sc<size_t>(std::max(0.0, assignedBoxGlobal().w - LOOK.buttonMargin) / LOOK.buttonWidth);
    return std::min({COUNT, FIT, m_pWindow->backend().traits().modal ? size_t{1} : COUNT});
}

int CHyprBar::fluentButtonAt(const Vector2D& coords) {
    const auto BOX = assignedBoxGlobal();
    if (coords.x < 0 || coords.y < 0 || coords.x >= BOX.w || coords.y >= BOX.h)
        return -1;
    // the margin belongs to the last button: the corner of a maximized window must hit it
    const auto LOOK  = barLook();
    const auto INDEX = sc<size_t>(std::max(0.0, BOX.w - coords.x - LOOK.buttonMargin) / LOOK.buttonWidth);
    return INDEX < fluentButtonCount() ? sc<int>(INDEX) : -1;
}

void CHyprBar::fluentHover() {
    int hovered = -1;
    if (!m_hidden)
        hovered = fluentButtonAt(cursorRelativeToBar());
    else if (g_pGlobalState->config.edges->value()) {
        const auto BOX = frameBox(), OWN = ownButtonsBox();
        const auto POS = g_pInputManager->getMouseCoordsInternal();
        if (POS.x >= BOX.x && OWN.containsPoint(POS))
            hovered = std::min(OWN_BUTTONS - 1, sc<int>((OWN.x + OWN.w - POS.x) / (OWN.w / OWN_BUTTONS)));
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
        damageEntire();
    else if (validMapped(m_pWindow))
        g_pHyprRenderer->damageBox(ownButtonsBox());
}

// The buttons a client draws itself, in its upper right corner
CBox CHyprBar::ownButtonsBox() {
    const auto   BOX   = frameBox();
    const double WIDTH = OWN_BUTTONS * barLook().buttonWidth;
    return {BOX.x + BOX.w - WIDTH, BOX.y, WIDTH, m_ownButtonsHeight};
}

bool CHyprBar::awaitMove(bool now) {
    if (now) {
        const auto PWINDOW = m_pWindow.lock();
        if (!validMapped(PWINDOW) || (!g_pInputManager->hasHeldButtons() && !m_bCancelledDown))
            return false;
        m_bDragPending = false;
        m_bTouchEv     = false;
        m_touchId      = 0;
        if (m_bCancelledDown)
            m_bDraggingThis = true;
        PWINDOW->layoutTarget()->warpPositionSize();
        g_layoutManager->beginDragTarget(PWINDOW->layoutTarget(), MBIND_MOVE);
        return g_layoutManager->dragController()->target() == PWINDOW->layoutTarget();
    }
    m_bTouchEv     = false;
    m_touchId      = 0;
    m_pressedAt    = g_pInputManager->getMouseCoordsInternal();
    m_bDragPending = true;
    return true;
}

void CHyprBar::setOwnButtons(double height) {
    m_ownButtonsHeight = std::clamp(height, 0.0, 100.0);
    m_iFluentHovered   = -1;
    m_ownPressed       = -1;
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
    const bool   ROW  = m_hidden && m_ownButtonsHeight > 0 && BOX.containsPoint(POS) && POS.y < BOX.y + m_ownButtonsHeight;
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
