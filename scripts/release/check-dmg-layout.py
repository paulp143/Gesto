"""Checks the window layout stored in the .DS_Store of a Gesto disk image volume.

Usage: python3 -I check-dmg-layout.py <.DS_Store> <app file name>

Finder creates .DS_Store as soon as it opens a volume, so its existence proves nothing. This checks
the values that scripts/release/dmg-layout.applescript sets: window size, icon size, a picture
background and the positions of the app and the Applications link. Prints one line per problem and
exits 1 if there is one (0 otherwise, 2 on wrong usage).
"""
import plistlib
import struct
import sys
from typing import Optional

# Must match scripts/release/dmg-layout.applescript and scripts/assets/make-dmg-background.swift.
EXPECTED_WINDOW_SIZE = "{660, 400}"
EXPECTED_ICON_SIZE = 128.0
EXPECTED_POSITIONS = {"app": (180, 190), "Applications": (480, 190)}
BACKGROUND_TYPE_PICTURE = 2


def blob(data: bytes, code: bytes) -> Optional[bytes]:
    """Returns the payload of the first '<code>blob' record, or None."""
    start = data.find(code + b"blob")
    if start < 0:
        return None
    length = struct.unpack(">I", data[start + 8:start + 12])[0]
    return data[start + 12:start + 12 + length]


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: check-dmg-layout.py <.DS_Store> <app file name>", file=sys.stderr)
        return 2
    data = open(sys.argv[1], "rb").read()
    problems = []

    bwsp = blob(data, b"bwsp")
    if bwsp is None:
        problems.append("no window settings (bwsp)")
    elif EXPECTED_WINDOW_SIZE not in plistlib.loads(bwsp).get("WindowBounds", ""):
        problems.append("window size is not " + EXPECTED_WINDOW_SIZE)

    icvp = blob(data, b"icvp")
    if icvp is None:
        problems.append("no icon view settings (icvp)")
    else:
        view = plistlib.loads(icvp)
        if view.get("iconSize") != EXPECTED_ICON_SIZE:
            problems.append("icon size is %r, expected %r" % (view.get("iconSize"), EXPECTED_ICON_SIZE))
        if view.get("backgroundType") != BACKGROUND_TYPE_PICTURE:
            problems.append("no picture background (backgroundType %r)" % view.get("backgroundType"))

    names = {"app": sys.argv[2], "Applications": "Applications"}
    for label, name in names.items():
        key = name.encode("utf-16-be") + b"Iloc"
        start = data.find(key)
        if start < 0:
            problems.append("no position stored for " + name)
            continue
        offset = start + len(key) + 8  # skip the 'blob' type and the length
        position = struct.unpack(">II", data[offset:offset + 8])
        if position != EXPECTED_POSITIONS[label]:
            problems.append("%s is at %r, expected %r" % (name, position, EXPECTED_POSITIONS[label]))

    for problem in problems:
        print(problem)
    return 1 if problems else 0


sys.exit(main())
