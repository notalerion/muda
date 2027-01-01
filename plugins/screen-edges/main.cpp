// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Hyprland's options and Lua events (none tells of a pointer held at an edge) and at hyprland-input-capture-v1
// (refuses a barrier on a part of a side; a button let go during a capture never reaches the window)
#include "hyprland-plugin.hpp"

#include <algorithm>
#include <cmath>
#include <optional>
#include <ranges>
#include <vector>

#include <dlfcn.h>
#include <lua.hpp>

#include <hyprland/src/debug/log/Logger.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/state/MonitorState.hpp>

namespace {
    using ClosestValid = Vector2D (*)(Pointer::CPointerManager*, const Vector2D&);

    constexpr double ROUNDING_OF_SCALES = 1.0;
    constexpr auto   CLOSEST_VALID      = "_ZN7Pointer15CPointerManager12closestValidERKN9Hyprutils4Math8Vector2DE";

    HANDLE           g_handle       = nullptr;
    CFunctionHook*   g_closestValid = nullptr;

    CBox turned(const CBox& box) {
        return {box.y, box.x, box.h, box.w};
    }

    Vector2D turned(const Vector2D& point) {
        return {point.y, point.x};
    }

    Vector2D nearestIn(const CBox& box, const Vector2D& point) {
        return {std::clamp(point.x, box.x, box.x + box.w - 1), std::clamp(point.y, box.y, box.y + box.h - 1)};
    }

    std::optional<Vector2D> overTheSide(const CBox& here, const std::vector<CBox>& screens, const Vector2D& wanted) {
        const bool RIGHT = wanted.x >= here.x + here.w;
        if (!RIGHT && wanted.x >= here.x)
            return std::nullopt;

        const double            EDGE = RIGHT ? here.x + here.w : here.x;
        std::optional<Vector2D> best;
        for (const auto& screen : screens) {
            const double ITS_EDGE = RIGHT ? screen.x : screen.x + screen.w;
            const bool   TOUCHES  = std::abs(ITS_EDGE - EDGE) <= ROUNDING_OF_SCALES && screen.y < here.y + here.h && here.y < screen.y + screen.h;
            const auto   AT       = nearestIn(screen, wanted);
            if (TOUCHES && (!best || std::abs(AT.y - wanted.y) < std::abs(best->y - wanted.y)))
                best = AT;
        }
        return best;
    }

    std::optional<Vector2D> placeBeyond(const CBox& here, const std::vector<CBox>& screens, const Vector2D& wanted, const Vector2D& delta) {
        if (std::ranges::any_of(screens, [&](const CBox& screen) { return screen.containsPoint(wanted); }))
            return std::nullopt;
        if (std::abs(delta.x) > std::abs(delta.y))
            return overTheSide(here, screens, wanted);

        const auto UPRIGHT = screens | std::views::transform([](const CBox& screen) { return turned(screen); }) | std::ranges::to<std::vector>();
        return overTheSide(turned(here), UPRIGHT, turned(wanted)).transform([](const Vector2D& point) { return turned(point); });
    }

    bool isHeld(const PHLMONITOR& monitor) {
        return g_pInputManager->isConstrained() || g_pInputManager->isLocked() || g_pInputManager->hasHeldButtons() || Fullscreen::controller()->hasFullscreen(monitor);
    }

    std::optional<Vector2D> placeFor(const Vector2D& from, const Vector2D& wanted) {
        const auto& MONITORS = State::monitorState()->monitors();
        const auto  HERE     = State::monitorState()->query().vec(from).run();
        if (MONITORS.size() < 2 || !HERE || !HERE->logicalBox().containsPoint(from))
            return std::nullopt;
        const auto SCREENS = MONITORS | std::views::transform([](const PHLMONITOR& monitor) { return monitor->logicalBox(); }) | std::ranges::to<std::vector>();
        const auto PLACE   = placeBeyond(HERE->logicalBox(), SCREENS, wanted, wanted - from);
        return PLACE && !isHeld(HERE) ? PLACE : std::nullopt;
    }

    Vector2D closestValid(Pointer::CPointerManager* pointer, const Vector2D& wanted) {
        const auto PLACE = placeFor(pointer->untransformedPosition(), wanted).value_or(wanted);
        return reinterpret_cast<ClosestValid>(g_closestValid->m_original)(pointer, PLACE);
    }

    void stop() {
        if (g_closestValid)
            HyprlandAPI::removeFunctionHook(g_handle, g_closestValid);
        g_closestValid = nullptr;
    }

    void start() {
        void* address = dlsym(RTLD_DEFAULT, CLOSEST_VALID);
        g_closestValid = address ? HyprlandAPI::createFunctionHook(g_handle, address, reinterpret_cast<void*>(&closestValid)) : nullptr;
        if (g_closestValid && g_closestValid->hook())
            return;
        Log::logger->log(Log::ERR, "[screen-edges] the way of the pointer cannot be followed");
        stop();
    }

    int cross(lua_State* L) {
        const bool WANTED = lua_toboolean(L, 1);
        if (WANTED && !g_closestValid)
            start();
        else if (!WANTED)
            stop();
        lua_pushboolean(L, g_closestValid != nullptr);
        return 1;
    }
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;
    refuseForeignHyprland("screen-edges");
    refuseUnless(HyprlandAPI::addLuaFunction(handle, "screen_edges", "cross", cross), "screen-edges", "Hyprland takes no Lua function");
    return {"screen-edges", "Takes the pointer over an edge where two screens do not meet", "Muda", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    stop();
}
