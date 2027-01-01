// SPDX-License-Identifier: GPL-3.0-or-later
// Ready-made desktops: widget, size, x, y, dress, zoom. A place up to 1 is a part of the free room, else pixels; less than
// 0 counts from the right. `upright` and `low` have the same widgets in the same order. `stage`: the screen its pixels are for
.pragma library

const all = [
    { name: "Clock", items: [["bigclock", "medium", 0.5, 0.35, "bare", 2]],
      upright: { stage: [1080, 1920], items: [["bigclock", "medium", 0.5, 200, "bare", 2.6]] } },
    { name: "Sky", items: [["bigclock", "small", -56, 48, "bare", 1.6]],
      upright: { stage: [1080, 1920], items: [["bigclock", "small", 0.5, 60, "bare", 2]] } },
    { name: "Corner", items: [["bigclock", "small", 40, 40, "bare", 1.5], ["weather", "small", 40, 272, "bare", 1], ["music", "small", 40, 430, "glass", 1]],
      upright: { stage: [1080, 1920], items: [["bigclock", "small", 100, 60, "bare", 2], ["weather", "small", 100, 376, "bare", 1.5], ["music", "small", 100, 619, "glass", 1.5]] } },
    { name: "Dashboard", items: [["bigclock", "small", -24, 24, "glass", 1], ["weather", "medium", -24, 182, "glass", 1], ["performance", "medium", -24, 498, "glass", 1], ["calendar", "medium", -336, 24, "glass", 1], ["todo", "medium", -336, 340, "glass", 1]],
      upright: { stage: [1080, 1920], items: [["bigclock", "small", 0.5, 120, "glass", 1.8], ["weather", "medium", 108, 430, "glass", 1.4], ["performance", "medium", 108, 880, "glass", 1.4], ["calendar", "medium", -108, 430, "glass", 1.4], ["todo", "medium", -108, 880, "glass", 1.4]] } },
    // Free ones: the same in every style
    { name: "Horizon", items: [["horizon", "", 0.5, 0.36, "bare", 1.2], ["bars", "", 0.5, 1, "bare", 1]],
      upright: { stage: [1080, 1920], items: [["horizon", "", 0.5, 380, "bare", 1.1], ["bars", "", 0.5, 1560, "bare", 1.25]] } },
    { name: "Elegance", items: [["elegance", "", 60, 60, "bare", 1.2], ["playing", "", 60, 1, "bare", 0.9], ["rings", "", -60, 1, "bare", 0.9]],
      upright: { stage: [1080, 1920], items: [["elegance", "", 0.5, 180, "bare", 1.8], ["playing", "", 0.5, 1560, "bare", 1.2], ["rings", "", 0.5, 1230, "bare", 1.55]] } },
    { name: "Blocks", items: [["blockclock", "", 0.5, 0.08, "bare", 1], ["blockhud", "", 0.5, 1, "bare", 1], ["blockweather", "", -32, 32, "bare", 1], ["blockbars", "", -32, 216, "bare", 0.67], ["blockmusic", "", -32, 356, "bare", 0.67]],
      upright: { stage: [1080, 1920], items: [["blockclock", "", 0.5, 140, "bare", 1.5], ["blockhud", "", 0.5, 1580, "bare", 1.5], ["blockweather", "", 0.5, 480, "bare", 1.5], ["blockbars", "", 0.5, 1090, "bare", 1.5], ["blockmusic", "", 0.5, 1390, "bare", 1.5]] } },
    { name: "Night city", items: [["cyberclock", "", 48, 48, "bare", 1.2], ["cyberstats", "", -48, 48, "bare", 1], ["cybermusic", "", 48, -32, "bare", 1.1], ["cyberweather", "", -48, -32, "bare", 1]],
      upright: { stage: [1080, 1920], items: [["cyberclock", "", 0.5, 140, "bare", 2], ["cyberstats", "", -110, 500, "bare", 1.25], ["cybermusic", "", 0.5, 1540, "bare", 1.87], ["cyberweather", "", 110, 500, "bare", 1.25]] } },
    { name: "Hextech", items: [["hexclock", "", 0.5, 0.1, "bare", 1.3], ["hexstats", "", -40, 1, "bare", 1.1], ["hexmusic", "", 40, 1, "bare", 1.1]],
      upright: { stage: [1080, 1920], items: [["hexclock", "", 0.5, 140, "bare", 1.5], ["hexstats", "", 0.5, 1130, "bare", 1.9], ["hexmusic", "", 0.5, 1540, "bare", 1.6]] } },
    { name: "Undercity", items: [["undercity", "", 48, 48, "bare", 1.3], ["visualizer", "", 0.5, 1, "bare", 0.9]],
      upright: { stage: [1080, 1920], items: [["undercity", "", 0.5, 160, "bare", 1.65], ["visualizer", "", 0.5, 1480, "bare", 1.2]] } },
    { name: "Flip clock", items: [["flipclock", "", 0.5, 0.3, "bare", 1.5], ["visualizer", "", 0.5, 1, "bare", 0.9]],
      upright: { stage: [1080, 1920], items: [["flipclock", "", 0.5, 300, "bare", 2.2], ["visualizer", "", 0.5, 1480, "bare", 1.2]] } },
    { name: "Reactor", items: [["reactor", "", -64, 0.4, "bare", 1.4], ["horizon", "", 64, 64, "bare", 0.8], ["playing", "", 64, -32, "bare", 0.8]],
      upright: { stage: [1080, 1920], items: [["reactor", "", 0.5, 620, "bare", 2], ["horizon", "", 0.5, 160, "bare", 1.1], ["playing", "", 0.5, 1560, "bare", 1.4]] } },
    { name: "Phantom", items: [["phantom", "", 40, 40, "bare", 1.4], ["visualizer", "", 40, 1, "bare", 0.8]],
      upright: { stage: [1080, 1920], items: [["phantom", "", 0.5, 160, "bare", 2], ["visualizer", "", 0.5, 1480, "bare", 1.2]] } },
    // The home of glyph-rice, in pixels of a screen of the size in `stage`; larger or smaller with the screen
    { name: "Dots", stage: [1920, 1080], items: [["dotclock", "", 182, 150, "bare", 1], ["dothello", "", 188, 560, "bare", 1],
        ["dotweather", "", -560, 150, "bare", 1], ["dotdate", "", -320, 150, "bare", 1], ["dotring", "", -80, 150, "bare", 1],
        ["dotmusic", "", -320, 390, "bare", 1], ["dotsystem", "", -80, 630, "bare", 1]],
      low: { stage: [1920, 1080], items: [["dotclock", "", 182, 80, "bare", 1], ["dothello", "", 188, 490, "bare", 1],
        ["dotweather", "", -560, 80, "bare", 1], ["dotdate", "", -320, 80, "bare", 1], ["dotring", "", -80, 80, "bare", 1],
        ["dotmusic", "", -320, 314, "bare", 1], ["dotsystem", "", -80, 548, "bare", 1]] },
      upright: { stage: [1080, 1920], items: [["dotclock", "", 130, 150, "bare", 1], ["dothello", "", 136, 560, "bare", 1],
        ["dotweather", "", 136, 830, "bare", 1], ["dotdate", "", 376, 830, "bare", 1], ["dotring", "", 616, 830, "bare", 1],
        ["dotmusic", "", 136, 1070, "bare", 1], ["dotsystem", "", 136, 1310, "bare", 1]] } },
    { name: "Retro", items: [["retrowindow", "", 0.5, 0.35, "bare", 1.5]],
      upright: { stage: [1080, 1920], items: [["retrowindow", "", 0.5, 400, "bare", 2.5]] } }
];

function every() {
    return all;
}
