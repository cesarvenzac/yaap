"""Soften the sharp corners of a glyph outline.

Takes the output of outline.swift (one "glyph" line, then one "path" line per
glyph) and prints SVG path data where every sharp corner is replaced by a
smooth fillet: a cubic whose handles follow the two edges, so the corner
curves continuously. Convex corners get radius R, concave ones a smaller one,
and no fillet eats more than 45% of a neighbouring segment, so small details
survive.

    swiftc -O outline.swift -o outline
    ./outline SourceHanSans-Heavy.otf ツ 0 > tsu.txt
    python3 round.py tsu.txt 48 > tsu-r48.path

Python 3.9, standard library only.
"""
import math
import re
import sys


def parse(d):
    toks = re.findall(r"[MLQCZ]|-?\d+\.?\d*", d)
    subs, cur, i, pos = [], None, 0, None
    while i < len(toks):
        t = toks[i]
        if t == "M":
            pos = (float(toks[i + 1]), float(toks[i + 2]))
            cur = {"start": pos, "segs": []}
            subs.append(cur)
            i += 3
        elif t == "L":
            p = (float(toks[i + 1]), float(toks[i + 2]))
            cur["segs"].append(["L", pos, p])
            pos, i = p, i + 3
        elif t == "Q":
            c, p = (float(toks[i + 1]), float(toks[i + 2])), (float(toks[i + 3]), float(toks[i + 4]))
            cur["segs"].append(["Q", pos, c, p])
            pos, i = p, i + 5
        elif t == "C":
            c1, c2 = (float(toks[i + 1]), float(toks[i + 2])), (float(toks[i + 3]), float(toks[i + 4]))
            p = (float(toks[i + 5]), float(toks[i + 6]))
            cur["segs"].append(["C", pos, c1, c2, p])
            pos, i = p, i + 7
        elif t == "Z":
            if pos != cur["start"]:
                cur["segs"].append(["L", pos, cur["start"]])
            pos, i = cur["start"], i + 1
        else:
            i += 1
    return subs


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def norm(v):
    n = math.hypot(*v)
    return (v[0] / n, v[1] / n) if n else (0.0, 0.0)


def point(s, t):
    if s[0] == "L":
        return lerp(s[1], s[2], t)
    if s[0] == "Q":
        return lerp(lerp(s[1], s[2], t), lerp(s[2], s[3], t), t)
    a, b, c = lerp(s[1], s[2], t), lerp(s[2], s[3], t), lerp(s[3], s[4], t)
    return lerp(lerp(a, b, t), lerp(b, c, t), t)


def split(s, t):
    if s[0] == "L":
        m = lerp(s[1], s[2], t)
        return ["L", s[1], m], ["L", m, s[2]]
    if s[0] == "Q":
        a, b = lerp(s[1], s[2], t), lerp(s[2], s[3], t)
        m = lerp(a, b, t)
        return ["Q", s[1], a, m], ["Q", m, b, s[3]]
    a, b, c = lerp(s[1], s[2], t), lerp(s[2], s[3], t), lerp(s[3], s[4], t)
    d, e = lerp(a, b, t), lerp(b, c, t)
    m = lerp(d, e, t)
    return ["C", s[1], a, d, m], ["C", m, e, c, s[4]]


def length(s, n=40):
    if s[0] == "L":
        return math.dist(s[1], s[2])
    pts = [point(s, i / n) for i in range(n + 1)]
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(n))


def tangent_start(s):
    for p in s[2:]:
        if p != s[1]:
            return norm((p[0] - s[1][0], p[1] - s[1][1]))
    return (0.0, 0.0)


def tangent_end(s):
    pts = s[1:]
    for p in reversed(pts[:-1]):
        if p != pts[-1]:
            return norm((pts[-1][0] - p[0], pts[-1][1] - p[1]))
    return (0.0, 0.0)


def param_at(s, dist, from_end=False):
    total = length(s)
    if total == 0:
        return 0.0
    if s[0] == "L":
        return 1 - dist / total if from_end else dist / total
    lo, hi = 0.0, 1.0
    for _ in range(30):
        mid = (lo + hi) / 2
        a, b = split(s, mid)
        part = length(b if from_end else a)
        if (part < dist) != from_end:
            lo = mid
        else:
            hi = mid
    return (lo + hi) / 2


def area(sp, n=12):
    pts = [point(s, i / n) for s in sp["segs"] for i in range(n)]
    return 0.5 * sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))


def fmt(p):
    return f"{p[0]:.2f} {p[1]:.2f}"


def round_corners(d, R=40.0, r_concave=10.0, min_angle=25.0, smooth=0.62):
    subs = parse(d)
    areas = [area(s) for s in subs]
    outer_sign = math.copysign(1, max(areas, key=abs))
    out = []
    for sp, A in zip(subs, areas):
        segs = [s for s in sp["segs"] if length(s) > 1e-6]
        n = len(segs)
        hole = math.copysign(1, A) != outer_sign
        trims = []
        for k in range(n):
            d1, d2 = tangent_end(segs[k - 1]), tangent_start(segs[k])
            ang = math.degrees(math.acos(max(-1.0, min(1.0, d1[0] * d2[0] + d1[1] * d2[1]))))
            if ang < min_angle:
                trims.append(0.0)
                continue
            convex = (math.copysign(1, d1[0] * d2[1] - d1[1] * d2[0]) == math.copysign(1, A)) != hole
            rad = R if convex else r_concave
            t = rad * math.tan(math.radians(ang) / 2)
            trims.append(min(t, 0.45 * length(segs[k - 1]), 0.45 * length(segs[k])))
        pieces = []
        for k in range(n):
            s = segs[k]
            if trims[k] > 0:
                s = split(s, param_at(s, trims[k]))[1]
            if trims[(k + 1) % n] > 0:
                s = split(s, param_at(s, trims[(k + 1) % n], from_end=True))[0]
            pieces.append(s)
        path = f"M{fmt(pieces[0][1])}"
        for k in range(n):
            s = pieces[k]
            path += {"L": lambda: f"L{fmt(s[2])}",
                     "Q": lambda: f"Q{fmt(s[2])} {fmt(s[3])}",
                     "C": lambda: f"C{fmt(s[2])} {fmt(s[3])} {fmt(s[4])}"}[s[0]]()
            t = trims[(k + 1) % n]
            if t > 0:
                nxt = pieces[(k + 1) % n]
                a, b = s[-1], nxt[1]
                d1, d2 = tangent_end(s), tangent_start(nxt)
                c1 = (a[0] + d1[0] * t * smooth, a[1] + d1[1] * t * smooth)
                c2 = (b[0] - d2[0] * t * smooth, b[1] - d2[1] * t * smooth)
                path += f"C{fmt(c1)} {fmt(c2)} {fmt(b)}"
        out.append(path + "Z")
    return "".join(out)


if __name__ == "__main__":
    lines = open(sys.argv[1]).read().splitlines()
    R = float(sys.argv[2]) if len(sys.argv) > 2 else 48.0
    for line in lines:
        if line.startswith("path "):
            print(round_corners(line[5:], R=R))
