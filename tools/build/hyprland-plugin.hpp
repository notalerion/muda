// SPDX-License-Identifier: GPL-3.0-or-later
// What Hyprland asks of every plugin, for the one file of each that has PLUGIN_INIT
#pragma once

#include <stdexcept>
#include <string>

#include <hyprland/src/plugins/PluginAPI.hpp>

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

inline void refuseUnless(bool fits, const std::string& plugin, const std::string& why) {
    if (!fits)
        throw std::runtime_error("[" + plugin + "] " + why);
}

inline void refuseForeignHyprland(const std::string& plugin) {
    refuseUnless(std::string{__hyprland_api_get_hash()} == __hyprland_api_get_client_hash(), plugin, "built for a different Hyprland version: rebuild the plugin (make)");
}
