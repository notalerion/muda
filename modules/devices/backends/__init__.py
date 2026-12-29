# SPDX-License-Identifier: GPL-3.0-or-later
"""How a device is reached. One file for each way, all with the same four functions:

  find(way)     what a pattern in the way leads to: a list of texts, each one becomes {path}
  there(way)    is it here at all; must not change anything
  refused(way)  why it may not be written, in words; "" when it may
  read(way)     its value as text
  write(way)    do it; raises Failed with words for the user

A backend that can show pictures, one after the other, has also
  frames(way)   an object with send(colours), a list of (red, green, blue) from 0 to 255, and close()

`way` is a dict from device.json with the words in braces already filled in. Its first key names the backend.
"""


class Failed(Exception):
    pass
