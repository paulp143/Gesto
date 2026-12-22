#!/usr/bin/env python3
"""Stands in for the daemon towards gesto-agent in the Brave section of run.sh (issue #336).

It starts the agent with one end of a socket pair as its standard input, which is how the daemon talks to it, and
takes commands on its own standard input, one per line:

    send <line>     sends <line> to the agent; "\\t" in it becomes a tab
    ask <seconds>   sends page-watch 1 and prints "answer after <n> ms: <the line>"
    get <seconds>   prints "got: <the next line of the agent>" or "got: none" after that many seconds; a tab in the
                    line is printed as "\\t"
    pss             prints "pss: <Pss_Anon kB> <Pss kB>" of the agent, read from /proc
    pid             prints "pid: <process id of the agent>"
    quit            ends the agent and this program

The agent's standard error goes to the file named by the second argument; the agent runs with GESTO_PAGE_DIAGNOSTICS
set, so that file holds the reason and the counts of every read (never an address). Only the standard library is used. Nothing
is printed but what these commands ask for; the lines of the agent carry the host and path of the page, which is
what the test looks at.
"""
import os
import select
import socket
import subprocess
import sys
import time


def main():
    agent_path, log_path = sys.argv[1], sys.argv[2]
    ours, theirs = socket.socketpair()
    with open(log_path, "wb") as log:
        # The test switch makes the agent write one line per connection and per read with a reason and counts (no
        # address, no text) to its log, which says why a page was not reported.
        environment = dict(os.environ, GESTO_PAGE_DIAGNOSTICS="1")
        agent = subprocess.Popen([agent_path], stdin=theirs, stdout=subprocess.DEVNULL, stderr=log, env=environment)
    theirs.close()
    buffer = b""

    def next_line(seconds):
        nonlocal buffer
        deadline = time.monotonic() + seconds
        while b"\n" not in buffer:
            left = deadline - time.monotonic()
            if left <= 0:
                return None
            ready, _, _ = select.select([ours], [], [], left)
            if not ready:
                return None
            data = ours.recv(4096)
            if not data:
                return None
            buffer += data
        line, buffer = buffer.split(b"\n", 1)
        return line.decode("utf-8", "replace")

    def pss():
        values = {}
        with open("/proc/%d/smaps_rollup" % agent.pid) as rollup:
            for entry in rollup:
                name, _, rest = entry.partition(":")
                if name in ("Pss", "Pss_Anon"):
                    values[name] = rest.split()[0]
        return "%s %s" % (values.get("Pss_Anon", "?"), values.get("Pss", "?"))

    for command in sys.stdin:
        command = command.rstrip("\n")
        if command.startswith("send "):
            ours.sendall(command[5:].replace("\\t", "\t").encode("utf-8") + b"\n")
        elif command.startswith("get "):
            line = next_line(float(command[4:]))
            print("got: " + ("none" if line is None else line.replace("\t", "\\t")), flush=True)
        elif command.startswith("ask "):
            # page-watch 1 and the time until the next line: how long one read of the page takes, as the daemon
            # would see it.
            # Lines that came earlier (an answer to an older question) are thrown away, so that the line printed
            # is the answer to this question.
            buffer = b""
            ours.setblocking(False)
            try:
                while ours.recv(4096):
                    pass
            except BlockingIOError:
                pass
            ours.setblocking(True)
            started = time.monotonic()
            ours.sendall(b"page-watch\t1\t1\n")
            line = next_line(float(command[4:]))
            milliseconds = int((time.monotonic() - started) * 1000)
            print("answer after %d ms: %s" % (milliseconds, "none" if line is None else line.replace("\t", "\\t")),
                  flush=True)
        elif command == "pss":
            print("pss: " + pss(), flush=True)
        elif command == "pid":
            print("pid: %d" % agent.pid, flush=True)
        elif command == "quit":
            break
    ours.close()
    try:
        agent.wait(timeout=5)
    except subprocess.TimeoutExpired:
        agent.terminate()
        agent.wait()


main()
