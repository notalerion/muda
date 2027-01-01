# screen-edges

Two screens of different height or width touch along a part of their sides only. Beyond that part Hyprland holds the pointer
as at a wall. This plugin takes it to the nearest place of the neighbour, as "Ease cursor movement between displays" of Windows 11 does.

- Off until `hl.plugin.screen_edges.cross(true)`; `hypr/hyprland/displays.lua` calls it with the choice of Settings > Display.
- It goes over only at a side that a neighbour touches, by a push more across the side than along it.
- `CPointerManager::closestValid` is hooked, which gives the place on a screen for the place the hand wants. Not `move`: `dynamic-cursors` holds that one, and Hyprland takes one hook for each function. Not `warpTo`: the compiler builds it into `move`, so the hand never passes there.
- Not while a button is down, a program holds the pointer, or a window fills the screen.
