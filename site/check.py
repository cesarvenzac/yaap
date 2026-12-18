"""Checks the site's pages, with no browser and nothing installed:

    python3 site/check.py

- The header and footer (between <!-- chrome --> and <!-- /chrome -->) are
  the same on every page, but for which link says it's the current page.
- Every page says Yaap is independent of Anthropic.
- Every link to this site leads to a page, and every #anchor to an id.
- Every icon a page asks for is in assets/js/icons.js.
- Nothing is loaded from another site but Deisk's counter, which every page
  but the 404 has once, and which the policy in _headers allows: the privacy
  page says so.
- Every inline script is allowed by its hash in _headers, whose policy blocks
  any other: a script that changed would stop running on the live site.

Python 3.9, standard library only. Exits 1 and says why when a check fails.
"""
import base64
import hashlib
import html.parser
import os
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
# Deisk counts the site's visits (privacy.html, This website): its one script.
COUNTER = "https://yaap.deisk.app/count.js"
COUNTER_ORIGIN = "https://yaap.deisk.app"
DISCLAIMER = "Yaap is an independent project, not made or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic, PBC."


class Page(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.links = []  # (tag, attribute, value)
        self.icons = []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            self.ids.add(a["id"])
        for name in ("href", "src"):
            if name in a and a[name] is not None:
                self.links.append((tag, name, a[name], a.get("rel")))
        if a.get("data-icon"):
            self.icons.append(a["data-icon"])
        if a.get("data-morph"):
            self.icons.extend(a["data-morph"].split())


def main():
    problems = []
    pages = sorted(f for f in os.listdir(ROOT) if f.endswith(".html"))
    texts = {name: open(os.path.join(ROOT, name), encoding="utf-8").read() for name in pages}
    parsed = {}
    for name, text in texts.items():
        page = Page()
        page.feed(text)
        parsed[name] = page

    # The same chrome everywhere.
    def chrome(text):
        blocks = re.findall(r"<!-- chrome -->(.*?)<!-- /chrome -->", text, re.S)
        return [re.sub(r' aria-current="page"', "", b) for b in blocks]
    reference = chrome(texts["index.html"])
    if len(reference) != 2:
        problems.append("index.html: expected a header and a footer marked <!-- chrome -->")
    for name, text in texts.items():
        if chrome(text) != reference:
            problems.append(f"{name}: its header or footer differs from index.html's")
        if DISCLAIMER not in text:
            problems.append(f"{name}: the Anthropic disclaimer is missing")

    # Links lead somewhere; nothing loads from elsewhere.
    for name, page in parsed.items():
        for tag, attribute, value, rel in page.links:
            if re.match(r"^[a-z]+:", value) or value.startswith("//"):
                loads = attribute == "src" or (tag == "link" and rel != "canonical")
                if loads and not (tag == "script" and value == COUNTER):
                    problems.append(f"{name}: <{tag} {attribute}=\"{value}\"> loads from another site")
                continue
            path, _, anchor = value.partition("#")
            if not path:
                target = name
            elif path in ("./", "/"):
                target = "index.html"
            else:
                target = path.lstrip("/")
                if not os.path.exists(os.path.join(ROOT, target)):
                    target += ".html"
            if not os.path.exists(os.path.join(ROOT, target)):
                problems.append(f"{name}: {value} leads nowhere")
            elif anchor and target in parsed and anchor not in parsed[target].ids:
                problems.append(f"{name}: {value} has no #{anchor} to go to")

    # Deisk's counter is on every page but the 404, once, and nowhere else.
    for name, text in texts.items():
        times = text.count(f'<script async src="{COUNTER}"></script>')
        wanted = 0 if name == "404.html" else 1
        if times != wanted:
            problems.append(f"{name}: Deisk's counter is there {times} times, not {wanted}")

    # Icons exist.
    icons = set(re.findall(r"^export const (\w+) =", open(os.path.join(ROOT, "assets/js/icons.js"), encoding="utf-8").read(), re.M))
    scripts = "".join(open(os.path.join(ROOT, "assets/js", f), encoding="utf-8").read() for f in os.listdir(os.path.join(ROOT, "assets/js")))
    wanted = {i for page in parsed.values() for i in page.icons}
    wanted |= set(re.findall(r'icon: "([A-Z]\w*)"', scripts)) | set(re.findall(r'icons\.([A-Z]\w*)', scripts))
    wanted |= set(re.findall(r'icon\([^,]+, "([A-Z]\w*)"', scripts))
    icons |= set(re.findall(r"icons\.(\w+) = ", scripts))  # made as the page runs (the ツ)
    for name in sorted(wanted - icons):
        problems.append(f"the icon {name} isn't in assets/js/icons.js (add it to site/tools/icons.mjs)")

    # Inline scripts run only if _headers' Content-Security-Policy names their hash.
    headers = open(os.path.join(ROOT, "_headers"), encoding="utf-8").read()
    for name in pages + ["identity/index.html"]:
        text = open(os.path.join(ROOT, name), encoding="utf-8").read()
        for body in re.findall(r"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", text, re.S):
            digest = "sha256-" + base64.b64encode(hashlib.sha256(body.encode("utf-8")).digest()).decode()
            if f"'{digest}'" not in headers:
                problems.append(f"{name}: an inline script's hash, {digest}, isn't in _headers' script-src")

    # The policy lets the counter load and send what it counts, to its own address alone.
    policy = re.search(r"Content-Security-Policy: (.*)", headers).group(1)
    for directive in ("script-src", "connect-src"):
        sources = re.search(rf"{directive} ([^;]*)", policy).group(1).split()
        if COUNTER_ORIGIN not in sources:
            problems.append(f"_headers: {directive} doesn't allow {COUNTER_ORIGIN}, Deisk's counter")
        others = [s for s in sources if re.match(r"^(https?:|//|\*)", s) and s != COUNTER_ORIGIN]
        if others:
            problems.append(f"_headers: {directive} allows {', '.join(others)}, which the privacy page doesn't name")

    for problem in problems:
        print(problem)
    if problems:
        sys.exit(1)
    print(f"{len(pages)} pages: chrome, disclaimer, links, icons and Deisk's counter are fine")


if __name__ == "__main__":
    main()
