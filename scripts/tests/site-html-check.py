#!/usr/bin/env python3
"""Allowlist check for the HTML of the GitHub Pages site (issue #134).

Usage: site-html-check.py <docs directory>

Every tag, every attribute and every URL on the page must be on an explicit allowlist, so that nothing
can load or send anything from another host. The check parses the HTML instead of searching it with
regular expressions, so quoting style, letter case and line breaks do not matter. It prints one line per
problem and exits with 1 if there is any.
"""
import os
import sys
from html.parser import HTMLParser

CSP = ("default-src 'none'; img-src 'self'; style-src 'self'; script-src 'self'; "
       "base-uri 'none'; form-action 'none'")
ALLOWED_HREF_PREFIXES = ("https://github.com/paulp143/", "https://www.apache.org/licenses/")
GLOBAL_ATTRIBUTES = {"class", "id", "role", "aria-label", "aria-live", "aria-hidden", "data-gesture"}
ALLOWED_TAGS = {
    "a": {"href"}, "body": set(), "br": set(), "canvas": set(), "code": set(), "div": set(), "footer": set(),
    "h1": set(), "h2": set(), "h3": set(), "head": set(), "header": set(), "html": {"lang"},
    "img": {"src", "width", "height", "alt"}, "li": set(), "link": {"rel", "href"}, "main": set(),
    "meta": {"charset", "name", "content", "http-equiv"}, "nav": set(), "noscript": set(), "ol": set(),
    "p": set(), "path": {"pathlength", "d"}, "polygon": {"points"}, "pre": set(), "script": {"src", "defer"},
    "section": set(), "span": set(),
    "svg": {"viewbox", "width", "height", "focusable"}, "title": set(), "ul": set(),
}
ALLOWED_META_NAMES = {"viewport", "color-scheme", "theme-color", "description", "referrer"}
REQUIRED_IDS = {"top", "about", "gestures", "try", "download", "first-launch", "privacy", "license",
                "hero-canvas", "try-canvas", "try-hint", "try-result", "try-status"}


class Checker(HTMLParser):
    def __init__(self, docs):
        super().__init__(convert_charrefs=True)
        self.docs = docs
        self.errors = []
        self.ids = set()
        self.anchors = []
        self.in_result = False
        self.meta_names = set()
        self.csp_seen = 0
        self.resource_before_csp = False
        self.script_depth = 0
        self.result_classes = set()
        self.has_stylesheet = False
        self.has_script = False
        self.status_live = False
        self.canvas_label = False

    def error_line(self, text):
        self.errors.append(text)

    def handle_starttag(self, tag, attrs):
        names = [name for name, _ in attrs]
        values = {name: value for name, value in attrs}
        if len(set(names)) != len(names):
            self.error_line("<%s> repeats an attribute" % tag)
        if tag not in ALLOWED_TAGS:
            self.error_line("tag <%s> is not allowed" % tag)
            return
        for name in names:
            if name not in ALLOWED_TAGS[tag] | GLOBAL_ATTRIBUTES:
                self.error_line("attribute '%s' on <%s> is not allowed" % (name, tag))
        if "id" in values:
            if values["id"] in self.ids:
                self.error_line("duplicate id '%s'" % values["id"])
            self.ids.add(values["id"])
            if values["id"] == "try-status" and values.get("aria-live") == "polite":
                self.status_live = True
            if values["id"] == "try-canvas" and values.get("role") == "img" and values.get("aria-label"):
                self.canvas_label = True
            if values["id"] == "try-result":
                self.in_result = True
        if tag == "span" and self.in_result:
            self.result_classes.add(values.get("class"))
        if tag == "meta":
            self.check_meta(values)
        elif tag == "link":
            if values.get("rel") != "stylesheet" or values.get("href") != "style.css":
                self.error_line("the only <link> allowed is rel=stylesheet href=style.css")
            else:
                self.has_stylesheet = True
            if not self.csp_seen:
                self.resource_before_csp = True
        elif tag == "script":
            if values.get("src") != "site.js" or "defer" not in values:
                self.error_line("the only <script> allowed is <script src=\"site.js\" defer>")
            else:
                self.has_script = True
            if not self.csp_seen:
                self.resource_before_csp = True
            self.script_depth += 1
        elif tag == "a":
            href = values.get("href")
            if href is None:
                self.error_line("<a> without href")
            elif href.startswith("#"):
                self.anchors.append(href[1:])
            elif not href.startswith(ALLOWED_HREF_PREFIXES):
                self.error_line("link not allowed: %s" % href)
        elif tag == "img":
            src = values.get("src") or ""
            if ":" in src or src.startswith("/") or src.startswith("."):
                self.error_line("image source is not a plain relative path: %s" % src)
            elif not os.path.isfile(os.path.join(self.docs, src)):
                self.error_line("image does not exist: %s" % src)

    def handle_endtag(self, tag):
        if tag == "script" and self.script_depth:
            self.script_depth -= 1
        if tag == "p":
            self.in_result = False

    def handle_data(self, data):
        if self.script_depth and data.strip():
            self.error_line("inline script code")
        if "http://" in data:
            self.error_line("an http:// URL in the text")

    def check_meta(self, values):
        if "http-equiv" in values:
            if values["http-equiv"].lower() != "content-security-policy":
                self.error_line("meta http-equiv other than the Content-Security-Policy: %s" % values["http-equiv"])
                return
            self.csp_seen += 1
            if values.get("content") != CSP:
                self.error_line("the Content-Security-Policy is not the expected one: %s" % values.get("content"))
        elif "charset" in values:
            pass
        elif values.get("name") in ALLOWED_META_NAMES:
            self.meta_names.add(values["name"])
            if values["name"] == "referrer" and values.get("content") != "no-referrer":
                self.error_line("the referrer policy must be no-referrer")
        else:
            self.error_line("meta tag not allowed: %s" % values)

    def finish(self):
        if self.csp_seen != 1:
            self.error_line("expected exactly one Content-Security-Policy meta tag, found %d" % self.csp_seen)
        if self.resource_before_csp:
            self.error_line("a stylesheet or script comes before the Content-Security-Policy")
        for name in ("viewport", "referrer"):
            if name not in self.meta_names:
                self.error_line("the meta tag '%s' is missing" % name)
        if not self.has_stylesheet or not self.has_script:
            self.error_line("the stylesheet or the script is missing")
        for anchor in self.anchors:
            if anchor not in self.ids:
                self.error_line("link to #%s has no target" % anchor)
        for needed in sorted(REQUIRED_IDS - self.ids):
            self.error_line("id '%s' is missing" % needed)
        if self.result_classes != {"try-keys", "try-action"}:
            self.error_line("#try-result must contain the spans try-keys and try-action")
        if not self.status_live:
            self.error_line("#try-status must be a polite live region")
        if not self.canvas_label:
            self.error_line("#try-canvas needs role=img and an aria-label")


def main():
    docs = sys.argv[1]
    checker = Checker(docs)
    with open(os.path.join(docs, "index.html"), encoding="utf-8") as handle:
        checker.feed(handle.read())
    checker.close()
    checker.finish()
    for line in checker.errors:
        print(line)
    return 1 if checker.errors else 0


if __name__ == "__main__":
    sys.exit(main())
