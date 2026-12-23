#!/usr/bin/env python3
"""Prints what the accessibility tree of the run looks like on the way to the page of the browser in front (issue #336).

It is the data that the fixtures of GestoLinux/Tests/Fixtures/atspi do not hold yet, and the number of nodes that the
agent reads for it: the path from the registry through the application and the window to the first node "document
web", with the role and the state bits of every node on it, the number of applications and of active windows, every
document that the window holds with its state bits, how many nodes the agent's walk reads (the walk of
`AtspiPageQuery`: no node below an entry, a password field or a bar, nothing below a document), and how long it took.

It is meant for the local test pages of run.sh only and prints no text of any node: only role names, numbers, the
name of the application that holds the active window, and the address of a document if it is a page of 127.0.0.1.
The address of the local test page is printed with its query part (for example "?n=1"); that is the test page's own.

Uses the Atspi library of the system (python3-gi and gir1.2-atspi-2.0), on the session bus of the run.
"""
import sys
import time

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi  # noqa: E402

MAXIMUM_NODES = 400
# The same as AtspiPageQuery: its limits and the roles it never opens.
AGENT_MAXIMUM_NODES = 400
AGENT_MAXIMUM_DEPTH = 10
CLOSED_ROLES = {"password text", "entry", "page tab list", "tool bar", "menu bar"}


def bits(node):
    value = 0
    for state in node.get_state_set().get_states():
        value |= 1 << int(state)
    return value


def names(value):
    found = []
    for number in range(64):
        if value & (1 << number):
            try:
                found.append(Atspi.StateType(number).value_nick)
            except ValueError:
                found.append(str(number))
    return ",".join(found)


def describe(node):
    value = bits(node)
    return "%s[0x%x %s]" % (node.get_role_name(), value, names(value))


def children(node):
    try:
        return [node.get_child_at_index(index) for index in range(node.get_child_count())]
    except Exception:
        return []


def local_uri(document):
    uri = Atspi.Document.get_document_attribute_value(document, "URI") or ""
    return uri if uri.startswith("http://127.0.0.1:") else "(not a page of this run)"


def agent_walk(window):
    """The nodes the agent reads: role of every node below the window, not below closed roles or a document."""
    queue = [(child, 1) for child in children(window) if child is not None]
    index = 0
    reads = 0
    documents = []
    while index < len(queue):
        node, depth = queue[index]
        index += 1
        reads += 1
        role = node.get_role_name()
        if role == "document web":
            documents.append(node)
        elif role not in CLOSED_ROLES and depth < AGENT_MAXIMUM_DEPTH:
            queue.extend((child, depth + 1) for child in children(node) if child is not None)
    return reads, documents


def print_tree(node, depth, left):
    """Role and state bits of `node` and below it, at most `left[0]` lines; never below a document or a closed role."""
    if left[0] <= 0:
        return
    left[0] -= 1
    print("%s%s" % ("  " * depth, describe(node)))
    role = node.get_role_name()
    if role == "document web" or role in CLOSED_ROLES or depth >= AGENT_MAXIMUM_DEPTH:
        return
    for child in children(node):
        if child is not None:
            print_tree(child, depth + 1, left)


def windows():
    """Every window of every application that has an active one: roles, state bits and counts, no names, no texts.
    For the moment a menu of the browser is open, when `main` finds no document to describe."""
    Atspi.init()
    for application in children(Atspi.get_desktop(0)):
        own = [window for window in children(application) if window is not None]
        if not any(window.get_state_set().contains(Atspi.StateType.ACTIVE) for window in own):
            continue
        print("application with an active window: %d windows" % len(own))
        for number, window in enumerate(own, 1):
            reads, documents = agent_walk(window)
            print("window %d: %d nodes for the agent, %d documents" % (number, reads, len(documents)))
            print_tree(window, 1, [40])
    return 0


def main():
    if "--windows" in sys.argv:
        return windows()
    started = time.monotonic()
    Atspi.init()
    desktop = Atspi.get_desktop(0)
    applications = children(desktop)
    active = []
    for application in applications:
        for window in children(application):
            if window is not None and window.get_state_set().contains(Atspi.StateType.ACTIVE):
                active.append((application, window))
    print("registry: %d applications, %d active windows" % (len(applications), len(active)))
    if len(active) != 1:
        return 1
    application, window = active[0]
    print("application: name=%s %s" % (application.get_name(), describe(application)))
    print("window: %s" % describe(window))

    # The way to the first "document web": breadth first, with the parent of every node.
    queue = [(window, [window])]
    seen = 0
    found = None
    while queue and seen < MAXIMUM_NODES and found is None:
        node, way = queue.pop(0)
        for child in children(node):
            if child is None:
                continue
            seen += 1
            if child.get_role_name() == "document web":
                found = way + [child]
                break
            queue.append((child, way + [child]))
    if found is None:
        print("no document web within %d nodes" % seen)
        return 1
    print("path: " + " > ".join(describe(node) for node in found))
    print("nodes looked at for the path: %d (breadth first, nothing left out)" % seen)

    reads, documents = agent_walk(window)
    # The whole window, with the exclusions of the agent (closed roles, nothing below a document), no limit applied.
    print("the whole window has %d nodes for the agent (its limit is %d) and %d documents"
          % (reads, AGENT_MAXIMUM_NODES, len(documents)))
    for number, document in enumerate(documents, 1):
        print("document %d: %s, URI attribute: %s" % (number, describe(document), local_uri(document)))
    print("walk took %d ms" % int((time.monotonic() - started) * 1000))
    return 0


sys.exit(main())
