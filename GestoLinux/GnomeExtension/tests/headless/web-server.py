#!/usr/bin/env python3
"""The test pages of the Brave section of run.sh, on 127.0.0.1 only (issue #336).

Usage: web-server.py <folder>. Serves the files of the folder, with connections that stay open (HTTP/1.1), so a
sample of `ss` can see the browser talk to this server. Prints "Serving HTTP on 127.0.0.1 port <n>" once it listens
and one line per request on standard error, as `python3 -m http.server` does. Nothing is bound to another address.
"""
import functools
import http.server
import sys


class Handler(http.server.SimpleHTTPRequestHandler):
    # Keep-alive: the answers carry their length, so the connection can stay open.
    protocol_version = "HTTP/1.1"


def main():
    handler = functools.partial(Handler, directory=sys.argv[1])
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        print("Serving HTTP on 127.0.0.1 port %d" % server.server_address[1], flush=True)
        server.serve_forever()


main()
