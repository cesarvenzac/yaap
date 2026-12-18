"""Makes a stylesheet's dark mode switchable.

Every `@media (prefers-color-scheme: dark) { ... }` block keeps following the
system, but only when the page hasn't been set to light; and a copy of its
rules applies when the page is set to dark. The page's switch sets
<html data-theme="light" | "dark"> (assets/js/common.js).

    python3 site/tools/themes.py site/styles.css

Run it on CSS written with plain media blocks; it leaves blocks it already
made alone. Python 3.9, standard library only.
"""
import re
import sys

MEDIA = "@media (prefers-color-scheme: dark) {"
SYSTEM = ':root:not([data-theme="light"])'
CHOSEN = ':root[data-theme="dark"]'
MARK = "/* themes.py */"


def block_end(css, start):
    """The index just past the brace that closes the block opened before `start`."""
    depth = 1
    i = start
    while depth:
        c = css[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        i += 1
    return i


def split_selectors(selector):
    parts, depth, current = [], 0, ""
    for c in selector:
        if c in "([":
            depth += 1
        elif c in ")]":
            depth -= 1
        if c == "," and depth == 0:
            parts.append(current.strip())
            current = ""
        else:
            current += c
    parts.append(current.strip())
    return parts


def scope(selector, root):
    """`selector`, only under `root` (an <html> condition)."""
    out = []
    for s in split_selectors(selector):
        if s.startswith(":root"):
            out.append(root + s[len(":root"):])
        else:
            out.append(f"{root} {s}")
    return ", ".join(out)


def rules(body):
    """(selector, declarations) for each plain rule in a block's body."""
    found, i = [], 0
    while True:
        open_ = body.find("{", i)
        if open_ < 0:
            return found
        end = block_end(body, open_ + 1)
        found.append((body[i:open_].strip(), body[open_ + 1:end - 1].strip()))
        i = end


def themeable(css):
    out, i = "", 0
    while True:
        at = css.find(MEDIA, i)
        if at < 0:
            return out + css[i:]
        end = block_end(css, at + len(MEDIA))
        body = css[at + len(MEDIA):end - 1]
        if MARK in body:
            out += css[i:end]
            i = end
            continue
        found = rules(body)
        system = "\n".join(f"  {scope(sel, SYSTEM)} {{ {decls} }}" for sel, decls in found)
        chosen = "\n".join(f"{scope(sel, CHOSEN)} {{ {decls} }}" for sel, decls in found)
        out += css[i:at] + f"{MEDIA}\n  {MARK}\n{system}\n}}\n{chosen}"
        i = end


if __name__ == "__main__":
    for path in sys.argv[1:]:
        text = open(path, encoding="utf-8").read()
        new = themeable(text)
        if ":root[data-theme=\"dark\"] { color-scheme: dark; }" not in new:
            new += '\n:root[data-theme="dark"] { color-scheme: dark; }\n:root[data-theme="light"] { color-scheme: light; }\n'
        open(path, "w", encoding="utf-8").write(new)
        print(path, text.count(MEDIA), "dark blocks made switchable")
