# site/: Yaap's website

Six static pages and a 404, no framework and no build step:

| Page | What it's for |
|---|---|
| `index.html` | The pitch: the hero's panel to try, three claims each with a live demo, where it works, install, privacy, the price, questions |
| `tour.html` | Every behaviour, live: the panel that waits, throwing and tucking it, buttons that wait, the first answer winning, keys, every kind of card |
| `pricing.html` | Free forever; a one-time Yaap Pro later ([PLAN.md, Later: Yaap Pro](../PLAN.md#later-yaap-pro)), not for sale yet |
| `install.html` | Download, the plugin, checking it works, fixing problems, uninstalling |
| `privacy.html` | [SECURITY.md](../SECURITY.md) in plain words, and how to report a vulnerability |
| `changelog.html` | Release notes |
| `404.html` | "Nothing here.", for an address that matches no file |

The pages load nothing from other sites but Deisk's counter: no hosted fonts (Geist is bundled), no cookies, no CDN. Every page but the 404 counts its visits with `<script async src="https://yaap.deisk.app/count.js">` (Deisk's site `yaap`, its address getyaap.com), which sends what it counts to yaap.deisk.app alone; `common.js` marks the download links as the step `get-yaap`, the site's goal in Deisk. That's what the privacy page says, under This website: change both together.

`identity/index.html` is not a page of the site: it's Yaap's identity on one sheet (the face, the name, type, colours, patterns, the wallpaper, buttons, icons), for whoever works on the site. Nothing links to it and search engines are asked to skip it.

Every public page must say: *Yaap is an independent project, not made or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic, PBC.* (it's in the footer).

## Preview

```bash
python3 site/serve.py
```

Then open <http://localhost:8000>. It serves the site as Cloudflare does: `/tour` from `tour.html`, the headers in `_headers` (the Content-Security-Policy included, so a page that breaks it breaks here first), `404.html` for an address that matches nothing, and a 404 for what `.assetsignore` keeps off the live site. It tells the browser not to cache anything.

## Check

```bash
python3 site/check.py
```

It checks that every page has the same header and footer (between `<!-- chrome -->` and `<!-- /chrome -->`, apart from the current page's link), the disclaimer, links that lead somewhere, icons that exist, Deisk's counter on every page but the 404 and allowed by the policy, and nothing else loaded from elsewhere. CI runs it. The header and footer are copied into each page by hand: change one, change them all.

## How it's built

- **`styles.css`**: the page, the panel and Yaap's identity. Colours, type and motion follow [the design direction](../design/README.md): Graphite for the panel, and "The site" for the rest. One curve, `cubic-bezier(.23, 1, .32, 1)`, short and eased out, fades only with Reduce Motion. Its dark mode is written as plain `@media (prefers-color-scheme: dark)` blocks; `python3 site/tools/themes.py site/styles.css` makes new ones follow the header's light/dark switch too.
- **`assets/js/common.js`**, on every page: the links set at launch (`LINKS`), the light/dark switch, the icons, the ツ's face (`face(svg, "wink")`), the phone menu, the copy buttons, the questions (they open in 220 ms and close in 160 ms), and the reveals (once, 12 px up, 50 ms apart).
- **`assets/js/identity.js`**: the parts of the identity that are built in the page from the ツ's outline: the eye ribbon (it drifts with the scroll and blinks once), the night band's board (its pieces, faces, appear and take a few turns once), and the dithered ツ in page headers.
- **`assets/js/card.js`**: the Graphite card as markup (three bands), shared by the hero and the demos, as the app draws it.
- **`assets/js/hero.js`**: the hero's panel, **the working prototype of the design direction** with its real timings. Three requests arrive into a stack: a command with "Always allow", an edit with its changed words, and three questions taken one at a time. Buttons wake up 0.4 s after a card reaches the front; once the panel has focus, Return, Escape, `1`–`9` and `←` work, and holding ⌘ shows them. A design change goes into `design/README.md` first, then here, then into the app.
- **`assets/js/demos.js`**: the live demos, each started by an element with `data-demo` (`waits`, `throw`, `sleep`, `first`, `keys`, `kinds`). The throw uses the app's numbers (`PanelPlacement.release`, `ThrowSpring`).
- **Icons**: [Phosphor](https://phosphoricons.com)'s, drawn and morphed by [@cesarvenzac/morph](https://cesarvenzac.com/morph), both bundled under `assets/vendor/` with their licences. `<svg data-icon="Copy">` draws one; `<svg data-morph="Timer ShieldCheck">` morphs from the first to the second once it's in view. `assets/js/icons.js` is generated: to add an icon, add its name and weight to `tools/icons.mjs` and run it on a downloaded `@phosphor-icons/core` package (see the file).
- **Assets**: Geist Medium in `assets/fonts/geist/` (OFL, from the `geist` package); the little desktops' wallpapers `assets/wallpaper-day.jpg` and `wallpaper-night.jpg` (below). The ツ (`#tsu`) and the wordmark (`#yaap`) are symbols in each page's sprite.
- Colours and the ツ come from [../brand/README.md](../brand/README.md).

## The wallpaper

The demos' little desktops use a plain, Mac-like wallpaper, not a branded one: soft folded ribbons in the site's blues. `tools/wallpaper.py` builds and renders it in Blender (Cycles), day and night, at 1600 × 1000:

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b -P site/tools/wallpaper.py -- /tmp/wallpaper 128
```

Then save both as JPEG into `assets/`:

```bash
sips -s format jpeg -s formatOptions 82 /tmp/wallpaper/wallpaper-day.png --out site/assets/wallpaper-day.jpg
```

```bash
sips -s format jpeg -s formatOptions 82 /tmp/wallpaper/wallpaper-night.png --out site/assets/wallpaper-night.jpg
```

## Before it goes live

It goes live with the public repository (PLAN.md, Going public). `LINKS` at the top of `assets/js/common.js` already lead to the public repository: the latest release's DMG, the repository, and its private vulnerability report form. An empty one leaves its buttons on a page of this site. Still to fill in:

| What | Where |
|---|---|
| The tip page (GitHub Sponsors, Ko-fi, or a Lemon Squeezy "pay what you want" product) | `LINKS.tip`, and the README's tip link |
| The domain | `domains` in `cloudflare.config.ts`, and `og:image` on every page as an absolute URL, so link previews show the card |

`scripts/go-public.sh` reminds you of both. Before 1.0, also check the changelog's date and drop the "public beta" notes (the home page's fine print, and Install).

## Publishing

The site runs on **Cloudflare**, as an assets-only Worker: Cloudflare serves the files in `site/`, with no build step and no server code. [`cloudflare.config.ts`](../cloudflare.config.ts) names the Worker (`yaap-site`) and its behaviour: `/tour` serves `tour.html`, and an address that matches nothing gets [`404.html`](404.html) with a 404 status. Three files in `site/` shape what goes live:

| File | What it does |
|---|---|
| `_headers` | The headers on every response. Its Content-Security-Policy lets the pages load nothing from elsewhere but Deisk's counter (`https://yaap.deisk.app` in `script-src` and `connect-src`), as the privacy page says; the two inline scripts are allowed by their hashes, and `check.py` fails if one changes without its hash. |
| `.assetsignore` | What isn't served: `tools/`, the Python scripts and this README. `npm run site:deploy` copies `site/` without them before it uploads. |
| `404.html` | The page for a missing address. Its `<base href="/">` keeps its links working however deep the address. |

The Cloudflare CLI, `cf`, is pinned in [`package.json`](../package.json) (`npm ci` installs it):

```bash
npm run site:check
```

```bash
npm run site:deploy
```

`site:check` builds and validates the deploy without uploading anything; `site:deploy` uploads it (sign in first with `npx cf auth login`, or set `CLOUDFLARE_API_TOKEN`). On GitHub, [`.github/workflows/site.yml`](../.github/workflows/site.yml) checks every pull request that touches the site and deploys every push to `main`, once the repository has two secrets: `CLOUDFLARE_API_TOKEN` (a token that can edit Workers, and DNS for the domain) and `CLOUDFLARE_ACCOUNT_ID`. `scripts/go-public.sh` prints the commands that set them.

**The domain.** Buy it through Cloudflare Registrar, in the same account: Cloudflare then holds its DNS. Add it to `domains` in `cloudflare.config.ts`, and the next deploy publishes the site there and creates the DNS records itself. Then make `og:image` an absolute URL on every page, so link previews show the card. The site lives on **getyaap.com** (since Nov 29). `www.getyaap.com` redirects there with a 301 that keeps the path and query, through the zone's redirect rule "www to the bare domain" and a proxied `www` record: both are Cloudflare settings (dashboard → getyaap.com → Rules), not files in this repository. Until Dec 14 `_headers` also asks search engines to skip the site.

Deploying is the maintainer's decision: nothing goes live until a deploy runs with their credentials.
