# brand/: Yaap's mark and colours

## The identity system

Yaap's identity has one idea, **the corner of your eye**. Yaap waits in a corner of the screen. When Claude Code asks, it catches your eye there: one glance, one answer. Every frame is calm, with Yaap in one corner. The atom is **the ツ's eye**, cut from the mark, in three states drawn from its own geometry: open (a request waits), shut (nothing to do) and wide (one just arrived). With the smile they make the face's five expressions. The line is "One glance. One answer." [direction.md](direction.md) has the idea, the palette, the type, the voice and the applications.

| File | What |
|---|---|
| `direction.md` | The idea, the atom, the palette, the type and the voice, with what was considered and dropped |
| `set.html` | The brand book and the applications as one page, each `<section data-shot>` a picture |
| `yaap.js` | The ツ, its eye, the pair of eyes and the drawn name, from the mark's own outlines, plus the face's states |
| `tokens.css`, `tokens.json` | The final values |
| `mark/eye*.svg` | The atom alone (open, shut) and the pair, exported from the set |
| `out/` | The renders at 2×: brand book pages, applications (link previews, README banner, X header, Product Hunt frames, posters, stickers), the board, the montage, the ツ's loop, and Product Hunt's 240 px animated thumbnail |
| `plates/` | The real panel and the site's desktop scene, grabbed from the site |

The set was made with the `identity` skill (`/plugin marketplace add cesarvenzac/skills`, then install `identity@cesarvenzac`). To render it again, from the repository's root, with Node 18+, Playwright with Chromium, and ffmpeg:

```bash
node "$SKILL/scripts/shoot.mjs" brand/set.html
```

```bash
node "$SKILL/scripts/film.mjs" brand/set.html --shot loop --seconds 4 --loop
```

`$SKILL` is the installed skill's folder (`claude plugin list --json` shows it).

### The demo

`docs/demo.gif` (the README's) and `out/demo-launch.mp4` (16:9, for launch posts) are the site's hero panel answering its three requests, filmed with the `showcase` skill (`showcase@cesarvenzac`). `walk/moves.json` is the cursor's script and `walk/prepare.mjs` the state it starts from. To film it again, serve the site (`python3 site/serve.py 8777`), then, with `$SHOWCASE` the installed showcase skill's folder:

```bash
node "$SHOWCASE/scripts/film.mjs" http://localhost:8777/ --pick ".scene" --prepare brand/walk/prepare.mjs --moves brand/walk/moves.json --zoom 1 --scale 1 --css "header.nav, .ribbon, footer, main > section:not(.hero), .hero-copy, .visually-hidden, [data-replay] { display: none !important; }" --out brand/out/demo.mp4 --keep-raw
```

```bash
node "$SHOWCASE/scripts/film.mjs" --take brand/out/demo.raw.mp4 --into brand/set.html --slot walk --out brand/out/demo-launch.mp4 --poster 6
```

The `--css` hides the rest of the page, which keeps a take to a few minutes instead of most of an hour, and `--zoom 1` keeps the whole little desktop in frame. The README's GIF is cut from `out/demo.mp4` at 640 px and 12 fps (bayer dithering, 160 colours) to stay near 2 MB.

## The mark

Yaap's mark is **ツ**, the katakana "tsu" that people use as a smiley: the face in `¯\_(ツ)_/¯`.

- It is the ツ of **Source Han Sans Heavy** (Adobe, [SIL Open Font License 1.1](https://github.com/adobe-fonts/source-han-sans/blob/release/LICENSE.txt), which allows its use in a logo), with every sharp corner softened by `tools/round.py` at radius 48 (units of 1000). We ship the outline, not the font.
- At menu-bar size it uses the **Bold** cut at radius 30, which sits better beside the system's own symbols.

| File | What |
|---|---|
| `mark/tsu-blue.svg`, `tsu-ink.svg`, `tsu-white.svg` | The mark (Heavy), in blue, ink and white |
| `mark/tsu-small.svg` | The small-size mark (Bold), black, for template images |
| `icon/yaap-*.png` | The app icon as macOS 26 renders it: default, dark, clear, tinted (512 px) |
| `tools/outline.swift`, `tools/round.py` | How the mark and the name were made (below) |

## The name

On the site, the name is drawn rather than typed: "yaap", lowercase, in the **Bold** cut of Source Han Sans (the ツ's own font), its corners softened at radius 30 like the small mark. It lives as the `#yaap` symbol in each page's sprite, beside `#tsu`. In text, the name is still written **Yaap**.

## Colours

| | Hex | Used for |
|---|---|---|
| Tile | `#E9ECF1` | The icon's background |
| Blue | `#3573FF` | The mark on the icon, links and the download button on the site |
| Blue, dark | `#6196FF` | The mark in dark mode |
| Ink | `#17171A` | Text |
| Mist, cornflower, deep | `#C9D9FB`, `#8FB0FF`, `#1F4FD6` | With Yaap blue, the four blues of the site's eye ribbon |
| Night | `#16213C`, `#1C2A4B` | The checkerboard in the site's dark band |

The site uses these blues and nothing else: no second accent ([design/README.md, The site](../design/README.md#the-site)).

The panel itself stays native: its Allow button uses the Mac's accent colour (blue by default), which is why the brand blue sits close to it.

## The app icon

`macos/Yaap/AppIcon.icon` is an Icon Composer file: the tile colour, the mark as one SVG layer, and no glass effects (no specular, shadow or translucency). Xcode renders it for macOS 26 (light, dark, clear and tinted come from the same file) and also writes `AppIcon.icns` for macOS 14 and 15.

The menu bar uses `MenuBarIcon` in `macos/Yaap/Assets.xcassets`: the Bold mark as a template image, 16 pt tall, with the number of waiting requests beside it.

## Rules

- The name is **Yaap**. Never "YAAP", never "Yaap for Claude".
- Nothing in the name, icon or logo says or looks like Claude, Claude Code or Anthropic. Claude's terracotta was tried and dropped: next to Claude's own icon, Yaap looked like an Anthropic app.
- Every public page carries: *Yaap is an independent project, not made or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic, PBC.*

## Remaking the mark

You need Source Han Sans Heavy and Bold (OTF, from [adobe-fonts/source-han-sans](https://github.com/adobe-fonts/source-han-sans)).

```bash
cd brand/tools && swiftc -O outline.swift -o outline
```

```bash
./outline SourceHanSans-Heavy.otf ツ 0 > tsu.txt && python3 round.py tsu.txt 48 > tsu.path
```

`outline` prints the glyph's outline with y pointing down (the glyph spans x 50…946, y −795…57 in Heavy). Put the path in an SVG, then render the icon to check it:

```bash
"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" macos/Yaap/AppIcon.icon --export-image --output-file icon.png --platform macOS --rendition Default --width 512 --height 512 --scale 1
```

Renditions: `Default`, `Dark`, `ClearLight`, `ClearDark`, `TintedLight`, `TintedDark`.

The name is made the same way, from the Bold cut: run `outline` on `yaap`, soften it with `round.py` at radius 30, and set each letter at the advance its `glyph` line gives.
