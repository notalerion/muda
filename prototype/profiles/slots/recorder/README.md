# Recorder
Slot `recorder`: the panel of Windows+G, the 3-2-1 and the strip while an area is recorded. Data: `services.capture` (`capture.qml`, `record.py`) and `services.capture.obs` (`obs.qml`, `obs.py`).

The real one:
- Snipping Tool: choose an area, window or screen, then Start; 3-2-1 in the area; a frame around it and a strip with stop, time, pause, microphone, sound and delete. Nothing of it is in the video.
- Game Bar: the screen gets darker, a bar at the top in the middle with one button per box; the boxes stand free and can be dragged by their title: Capture, Audio, Performance, settings.
- Escape, Windows+G or a click beside it closes it.

Ours:
- wf-recorder records areas and screens. It has no pause: a pause ends a piece, and ffmpeg joins the pieces without encoding them again.
- Sound and microphone are copied to one silent output while it records (`pactl`), so both can be switched on the way. It is removed at the end.
- gpu-screen-recorder keeps the last 30 seconds, and records when wf-recorder is missing. It reads the screen itself, so windows kept out of recordings do show in it.
- A whole screen: the strip goes to another screen, or nowhere if there is only one. The red mark in the bar stops it.
- OBS: its own remote control, 127.0.0.1 only. Port and password are read from the file of OBS for each connection and kept nowhere. If the remote control is off, the panel says where to switch it on; we do not, because OBS opens that port to the whole network.

Icons: `styles/windows/icons` (microsoft/fluentui-system-icons, MIT) and `DotIcon` (dotware, GPL-3.0).
