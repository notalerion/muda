# Which task manager
Read on 2026-12-29. Judged from source and pictures; none of the five was built or run.

|Program|Like Windows 11|Our colours, windows and nothing|Rest|
|---|---|---|---|
|[TuxManager](https://github.com/benapetr/TuxManager) (GPL-3.0+, Qt widgets, Arch extra)|No: tabs and a plain table, the older one|Qt colours only, no tinted columns|Light, own code for AMD|
|Mission Center (GPL-3.0+, GTK4, Arch extra)|Partly: Performance yes, frame and lists are GNOME|libadwaita, no second look|Heavy: rproc's README names about 239 MB|
|rproc (MIT, Rust, Slint)|Closest of the five|One fixed theme, no tinted columns, no search in the title|Has code for AMD (`src/monitor/gpu/amd.rs`)|
|tmop (Rust, egui)|Not looked into further|Skins|Unknown|
|plasma-systemmonitor (installed)|No: Plasma pages|Plasma colours|Pulls in the Plasma sensor service|

Decision: our own window, `modules/task-manager/`. Each of the others would need a lasting fork for two looks. It is a module with the role `task-manager`, so another program can take its place.
