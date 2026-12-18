"""Serves site/ on http://localhost:8000 (or the port given) as Cloudflare does
(cloudflare.config.ts), so the preview behaves like the live site:

- /tour serves tour.html;
- the `/*` headers in _headers go on every response, the Content-Security-Policy
  included, so a page that breaks the policy breaks here first;
- an address that matches no file gets 404.html, with a 404 status;
- what .assetsignore keeps off the live site (tools/, the Python scripts,
  README.md) is a 404 here too.

    python3 site/serve.py [port]

Python 3.9, standard library only.
"""
import fnmatch
import functools
import http.server
import os
import sys
import urllib.parse

ROOT = os.path.dirname(os.path.abspath(__file__))


def site_headers():
    """The headers _headers gives every page (its `/*` block)."""
    headers, current = [], None
    try:
        lines = open(os.path.join(ROOT, "_headers"), encoding="utf-8").read().splitlines()
    except FileNotFoundError:
        return headers
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if not line[0].isspace():
            current = line.strip()
        elif current == "/*" and ":" in line:
            name, value = line.strip().split(":", 1)
            headers.append((name.strip(), value.strip()))
    return headers


def ignored(path):
    """Whether .assetsignore keeps this site-relative path off the live site."""
    try:
        rules = [r.strip() for r in open(os.path.join(ROOT, ".assetsignore"), encoding="utf-8")]
    except FileNotFoundError:
        return False
    for rule in rules:
        if not rule or rule.startswith("#"):
            continue
        if rule.endswith("/"):
            if path == rule[:-1] or path.startswith(rule):
                return True
        elif fnmatch.fnmatch(os.path.basename(path), rule) or fnmatch.fnmatch(path, rule):
            return True
    return False


class Handler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        parts = urllib.parse.urlsplit(self.path)
        relative = urllib.parse.unquote(parts.path).lstrip("/")
        local = os.path.join(ROOT, relative)
        if not os.path.exists(local) and os.path.isfile(local + ".html"):
            relative += ".html"
            local += ".html"
        missing = not os.path.exists(local) or ignored(relative)
        if missing:
            self.path = "/404.html"
            self.status = 404
        else:
            self.path = urllib.parse.urlunsplit(parts._replace(path="/" + relative))
        return super().send_head()

    def send_response(self, code, message=None):
        # A missing address keeps its 404, though the page it serves exists.
        super().send_response(getattr(self, "status", None) or code, message)

    def end_headers(self):
        for name, value in site_headers():
            self.send_header(name, value)
        # A preview: always the files as they are now.
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
    handler = functools.partial(Handler, directory=ROOT)
    with http.server.ThreadingHTTPServer(("127.0.0.1", port), handler) as server:
        print(f"Yaap's site on http://localhost:{port}")
        server.serve_forever()


if __name__ == "__main__":
    main()
