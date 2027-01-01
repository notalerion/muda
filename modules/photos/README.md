# Bring photos over (`modules/photos`)

`open WHERE` starts the window: the folder a card is open in, or a camera or phone as its folder in /sys. It is called by the question of a new
device (`shell/profiles/services/devices.qml`) and by Files (`plugins/explorer/menu.cpp`).

- `photos.qml` only shows and asks. `photos.py` works, in a session of its own: when the window closes it goes on with a notification.
- `camera.py` talks to cameras and phones over PTP and MTP through libgphoto2 (comes with kamera). Files keeps a phone for itself until it is
  unplugged, so its helper `kiod6` is asked to end when the phone is taken.
- New is what has no twin in Pictures by size, beginning, middle and end, under any name and in any folder. `photos-brought.jsonl` in the state
  folder adds those that were changed here since. A phone that gives no parts of files is compared by size and name.
- A photo gets its name only when it is whole (`O_TMPFILE`, then a link that refuses a taken name), so nothing half stays and nothing is written over.
- Deleting: only when ticked, only what this run brought, and only at its end: when every photo came over and every one was read back from the
  disk with the same SHA-256. After a stop, an error or a pulled cable nothing is deleted; a photo whose size the camera does not say never is.
- exiv2, ffmpeg and ffprobe read files of strangers, so they run in the cage of `modules/cage.py`: they see that one file and no network.
