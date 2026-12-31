# dynamic-cursors: shake to find

The pointer grows while the mouse is shaken and shrinks back after 0.6 s. Tilt, rotate and
stretch are off. The plugin is [hypr-dynamic-cursors](https://github.com/VirtCode/hypr-dynamic-cursors)
(MIT) at the commit its author pins for Hyprland 0.57.2. It is optional.

    plugins/dynamic-cursors/build.sh    # fetches and builds build/plugins/dynamic-cursors.so
    plugins/dynamic-cursors/test/run    # needs the build; runs in tools/nested/session

- `load.lua` is what `hypr/hyprland.lua` runs. No `.so`: nothing happens. A `.so` that is cut
  off or was built for another Hyprland is not loaded, with one message, because loading it can
  crash Hyprland. The size and speed of the effect are set there. `ignore_warps` is off: the mouse
  of another computer (TwinDesk) sends places, not steps, and Hyprland takes each for a warp.
  Threshold 4 is the one of KWin's shake cursor.
- `idle.patch` stops the plugin's timer while the pointer rests. Without it Hyprland wakes up 65
  times a second at rest instead of 2.9, the same as without the plugin (20 s, two runs each).

After a Hyprland update the pointer simply no longer grows. Then take the new commit from the
project's `hyprpm.toml`, set `for_hyprland` and `rev` in `build.sh`, and run both scripts.
