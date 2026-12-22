#!/usr/bin/env python3
"""Counts, for the given number of seconds, the events that could tell the opening and closing of a menu apart (issue
#336): window:activate, window:deactivate and object:state-changed:active. Prints event name, role of the source and
count, nothing else: no name, no text, no address. A test helper of run.sh; Gesto itself does not subscribe to these.

Uses the Atspi library of the system (python3-gi and gir1.2-atspi-2.0), on the session bus of the run.
"""
import collections
import sys

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi, GLib  # noqa: E402

EVENTS = ("window:activate", "window:deactivate", "object:state-changed:active")


def main():
    seconds = int(sys.argv[1])
    counts = collections.Counter()

    def heard(event):
        try:
            role = event.source.get_role_name()
        except Exception:
            role = "(gone)"
        counts[(event.type, role, event.detail1)] += 1

    listener = Atspi.EventListener.new(heard)
    for name in EVENTS:
        listener.register(name)
    loop = GLib.MainLoop()
    GLib.timeout_add_seconds(seconds, loop.quit)
    loop.run()
    for name in EVENTS:
        listener.deregister(name)
    for (kind, role, detail), count in sorted(counts.items()):
        print("%s detail=%d role=%s count=%d" % (kind, detail, role, count))
    if not counts:
        print("none of these events")


main()
