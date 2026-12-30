// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/schemes.js (GPL-3.0)
.pragma library

const all = [
    { id: "mocha", name: "mocha", group: "catppuccin", light: false,
      ramp: ["#181825", "#1e1e2e", "#313244", "#45475a", "#585b70", "#7f849c", "#cdd6f4"], accent: "#cba6f7" },
    { id: "macchiato", name: "macchiato", group: "catppuccin", light: false,
      ramp: ["#1e2030", "#24273a", "#363a4f", "#494d64", "#5b6078", "#8087a2", "#cad3f5"], accent: "#c6a0f6" },
    { id: "frappe", name: "frappé", group: "catppuccin", light: false,
      ramp: ["#292c3c", "#303446", "#414559", "#51576d", "#626880", "#838ba7", "#c6d0f5"], accent: "#ca9ee6" },
    { id: "latte", name: "latte", group: "catppuccin", light: true,
      ramp: ["#dce0e8", "#eff1f5", "#e6e9ef", "#ccd0da", "#acb0be", "#6c6f85", "#4c4f69"], accent: "#8839ef" },
    { id: "rosepine", name: "main", group: "rosé pine", light: false,
      ramp: ["#191724", "#1f1d2e", "#26233a", "#403d52", "#524f67", "#908caa", "#e0def4"], accent: "#ebbcba" },
    { id: "rosepine-moon", name: "moon", group: "rosé pine", light: false,
      ramp: ["#232136", "#2a273f", "#393552", "#44415a", "#56526e", "#908caa", "#e0def4"], accent: "#ea9a97" },
    { id: "rosepine-dawn", name: "dawn", group: "rosé pine", light: true,
      ramp: ["#f2e9e1", "#fffaf3", "#faf4ed", "#dfdad9", "#cecacd", "#797593", "#575279"], accent: "#d7827e" },
    { id: "gruvbox", name: "dark", group: "gruvbox", light: false,
      ramp: ["#1d2021", "#282828", "#3c3836", "#504945", "#665c54", "#928374", "#ebdbb2"], accent: "#fe8019" },
    { id: "gruvbox-light", name: "light", group: "gruvbox", light: true,
      ramp: ["#ebdbb2", "#fbf1c7", "#f2e5bc", "#d5c4a1", "#bdae93", "#7c6f64", "#3c3836"], accent: "#af3a03" },
    { id: "nord", name: "nord", group: "more", light: false,
      ramp: ["#242933", "#2e3440", "#3b4252", "#434c5e", "#4c566a", "#616e88", "#d8dee9"], accent: "#88c0d0" },
    { id: "dracula", name: "dracula", group: "more", light: false,
      ramp: ["#191a21", "#282a36", "#343746", "#44475a", "#505877", "#6272a4", "#f8f8f2"], accent: "#bd93f9" },
    { id: "tokyonight", name: "tokyo night", group: "more", light: false,
      ramp: ["#16161e", "#1a1b26", "#292e42", "#3b4261", "#545c7e", "#737aa2", "#c0caf5"], accent: "#7aa2f7" },
    { id: "everforest", name: "everforest", group: "more", light: false,
      ramp: ["#232a2e", "#2d353b", "#343f44", "#475258", "#56635f", "#859289", "#d3c6aa"], accent: "#a7c080" },
    { id: "kanagawa", name: "kanagawa", group: "more", light: false,
      ramp: ["#16161d", "#1f1f28", "#2a2a37", "#363646", "#54546d", "#727169", "#dcd7ba"], accent: "#7e9cd8" }
];

const groups = ["catppuccin", "rosé pine", "gruvbox", "more"];

function rampsOf(id) {
    const chosen = all.find(s => s.id === id);
    const other = all.find(s => s.group === chosen.group && s.group !== "more" && s.light !== chosen.light);
    const ramps = {};
    for (const s of [chosen, other])
        if (s)
            ramps[s.light ? "light" : "dark"] = s.ramp;
    return ramps;
}
