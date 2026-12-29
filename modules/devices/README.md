# Devices (`modules/devices`)

`devices.py` finds which `drivers/*/device.json` fit this computer and does what they say, through `backends/` (file, dbus, command,
openrgb). `muda device …` is for people, the rest for `services/hardware.qml`. How to add a device: docs/DEVICES.md.
No program stays running but `devices.py stay`: it sleeps until the kernel changes the fan mode or the light, and holds own fan
curves; when it ends, the fans are automatic.

`glow.py` draws effects (`effects/*.py`, one pure function each) for the devices and for the picture on the page; it sleeps while nothing moves.
Existing engines looked at: OpenRGB Effects Plugin (needs the OpenRGB window), ckb-next (Corsair only), Artemis (Windows); none can feed asusd, so ours is small.

|Part|Source|Licence|
|---|---|---|
|asusd: commands, D-Bus names|asusctl 6 (gitlab.com/asus-linux/asusctl)|MPL-2.0, only used|
|Raw report 5d bc for four zones|rog-aura and G-Helper describe it|only used|
|OpenRGB: SDK protocol|its published documentation; own client in `backends/openrgb.py`|only used|
|Razer, Tuxedo, System76, Framework, Legion, MSI, HP, Dell|published D-Bus names, commands and kernel documentation|only used|
|Windows settings icons lightbulb, temperature, share, clipboard-task|Fluent UI System Icons|MIT|
|Nothing settings icon lightbulb|dotware `tray/input-keyboard-brightness.svg`|GPL-3.0|
