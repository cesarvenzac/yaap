# Yaap design direction: Graphite

How the panel looks, reads and moves, on macOS and Windows, and how the site follows it. **Locked on Nov 29, 2026** after comparing three looks (native glass, a branded look, and Graphite) and three rounds on Graphite, using Emil Kowalski's design-engineering principles ([animations.dev](https://animations.dev/)). The exploration lives on the maintainer's design canvas; **this file is the source of truth**.

Changes go here first, then into the site's working prototype ([site/](../site/)), then into the apps ([macos/Yaap/App/](../macos/Yaap/App/), later `windows/`).

## The idea

Yaap interrupts you tens of times a day, about something you have to get right. It should feel like a good colleague tapping your shoulder: quiet, brief, precise, never pushy.

1. **Read it in one glance.** Who is asking and from where, then what Claude wants, then your answer. Nothing important behind a scrollbar.
2. **One decision at a time.** One card at the front, one question at a time.
3. **Exact over pretty.** The full command, the changed words in an edit, the host in a URL. Nothing cut short without saying so.
4. **Motion explains; it never decorates.** Only where something came from, that something changed, or that your click landed.
5. **Nothing moves under your cursor.** No layout shift from focus, hints, labels or arriving cards.
6. **Out of the way when you're already there.** No panel while you're in the app that asked.
7. **At home next to Claude Code, and clearly Yaap.** Match how Claude Code behaves (its words, keys and restraint); never borrow Claude's brand (its colours, typefaces or marks). See [Not Claude's look](#not-claudes-look).

## The card: three bands

```
┌──────────────────────────────────────────────┐
│ ▣ web-app  ⑂ main                       1/3  │  who is asking, and from where
│   Add retries to the API client · iTerm · 2m │  (a lighter strip, hairline below)
├──────────────────────────────────────────────┤
│ Bash command                                 │  what Claude wants: its own words
│ Run the test suite, one file at a time       │  first, then the exact thing
│ ┌──────────────────────────────────────────┐ │
│ │ $ npm test -- --runInBand                │ │
│ └──────────────────────────────────────────┘ │
│ ☐ Always allow `npm test -- --runInBand` in  │
│   this project                               │
├──────────────────────────────────────────────┤
│ Answer in iTerm ↗           [ Deny ] [ Allow ]│  your answer
└──────────────────────────────────────────────┘
   └────────────────────────────────────────┘     the cards waiting behind
```

**Who is asking** (strip, top):
- Line 1: the app's icon, the **project** (the folder name), the **git branch** in mono, and the queue position (`1/3`) at the right, only when more than one card waits.
- Line 2, secondary and truncated: the **session title**, the **app**, and **how long it has waited** ("just now", "2 min ago").
- Sources: project, app and time come with every request. The branch is read by the app from the project folder. The session title is the one Claude keeps in the session's transcript: the name you gave the session (the Desktop app's sidebar name, or `/rename`), otherwise the title Claude wrote for it. The bridge reads only that, from the end of the transcript, and sends it with the request (protocol: `sessionTitle`). A new session may not have one yet; then the line leaves it out.

**What Claude wants** (middle), by kind:

| Kind | Label | Title | Then |
| --- | --- | --- | --- |
| Shell command | "Bash command" ("PowerShell command" on Windows when it is one) | Claude's description of it; the command itself if there is none | the command in a code block |
| Edit | "Edit" | the file name, with `+3 −2` at the right | the path, then the diff with the changed words marked, the code highlighted |
| New file | "Write" | the file name, with its line count | the path, then the first lines, highlighted |
| Notebook cell | "Notebook" ("Notebook · new cell", "Notebook · delete cell") | the notebook's file name, with the cell at the right | the path, then the cell's new code, highlighted |
| Reading a file | "Read" | the file name | the full path |
| Web search | "Web search" | the query | nothing more |
| Web page | "Fetch" | the host | the full address, host in bold |
| A plan | "Plan" | the plan's first heading (without "Plan:"), or "Claude's plan" | the plan, headings in semibold, lists as lists |
| MCP tool | the server's name | the tool's short name | its input, as highlighted JSON |
| Question | "Question 2 of 3 · choose any" with the progress at the right | the question | the options |
| Anything else | "Tool" | the tool's name | its input, as highlighted JSON |

Long content shows 8 lines, then a fade and "Show all 24 lines". Never a scrollbar inside the card.

**Code is highlighted by the file's type**, quietly: keywords, strings, numbers and comments, in the colors of the table below, on top of the diff's rows and marks. Swift, JavaScript and TypeScript, Python, Rust, Go, Ruby, Java and Kotlin, C, C++ and Objective-C, C#, PHP, shell scripts, SQL, CSS, HTML and XML, JSON, YAML and TOML. Anything else (a `.txt`, a file with no extension) stays plain. The highlighting never hides a character and never changes what's shown: it's color only.

**Your answer** (footer, top hairline): "Answer in ‹app› ↗" at the left (the app the request came from, short name: iTerm, Terminal, Claude, VS Code), then **Deny** and **Allow**. A question has **Back** and **Next**, then **Send**. A plan has **Keep planning** and **Approve**: Approve is Claude's own "approve the plan", and Keep planning tells Claude to keep planning.

### Keys

- **No key glyphs in buttons.** They pushed labels off centre and added noise. Return (Enter on Windows) is the blue button, Escape is "Answer in …": the platform defaults. Tooltips name the keys.
- **Number keys** show on option rows, at the right, only while the panel has focus. Their space is kept when hidden, so focus never shifts anything.
- **Hold ⌘ to see the keys** (Ctrl on Windows). While the panel has focus, holding ⌘ alone for 0.3 s puts a small key chip on the top-right corner of each button that has one: `↩` on the blue button, `esc` on "Answer in …", `←` on Back. They sit over the button, so nothing moves, and they go the moment you let go. Without focus there are no chips: the keys wouldn't reach the panel.
- **No outline around the focused panel.** An accent ring around the whole card read as a warning. The number keys and the ⌘ chips say where the keys go.
- Keys act at once, with no animation.
- **⌃⌥Y gives the panel focus** from any app (Ctrl+Alt+Y on Windows): it shows if it was waiting or tucked away, takes the keys, and Return, Escape and the number keys work at once. Tab reaches the other buttons and the checkboxes when the system's keyboard navigation is on. **Show panel** in the menu does the same, so the panel can be reached with the keyboard alone (Control-F8 to the menu bar). The panel gives the keys back when it hides. Settings can turn the shortcut off.

### Questions

- One per step: the label line shows "Question 2 of 3" and a three-segment progress at the right. After the last one comes a review of each answer, with "Change", and **Send**.
- A single choice by click moves on after 150 ms, so you see it land; by key, at once. Multiple choice needs **Next**.
- The card keeps the height of its tallest step, so the window never jumps.
- Options are rows in one bordered list: the mark at the left, the label, a short description in secondary text, the number key at the right. A picked row has a soft background and a bold label. The last row is "Other answer", picked by typing.
- One question alone: no progress, no review. Pick, then **Send**.

### "Always allow"

A checkbox, "Always allow `npm test -- --runInBand` in this project", offering only Claude's own suggestions, in exact words. Ticking it turns **Allow** into **Always allow**: two deliberate actions, never in Allow's place. Allow keeps the width of its longer label.

### The queue

Up to two card edges peek out under the front card (7 px and 14 px down, scaled 0.96 and 0.92). A card joining slides out from under the front one, which never moves.

## When the panel shows

- **Not while you're in the app that asked.** Claude's own prompt is in front of you. The card waits in the queue, and the menu bar counts it.
- **As soon as you switch to another app,** the panel appears with the waiting card. Its buttons still wake up 0.4 s later.
- **Answered in that app meanwhile?** The card is withdrawn without ever showing.
- With cards from several apps, the panel shows whenever the front card's app isn't the one in front.
- First by app (the terminal app, or the Claude desktop app). Later by the exact place where Yaap can tell: the iTerm tab, the Desktop session.
- A setting in the menu turns this off: **Show Even in the App That Asked**. **Show panel** in the menu shows it anyway, until you next switch apps.
- Whenever the panel comes into view, its buttons wait 0.4 s again, however long the card waited out of sight.

## Where the panel sits

- **In a corner of a screen**, 16 pt from its edges: top right by default. There is no free placement: a corner is easy to find again, and the panel never ends up over what you're working on by accident.
- **Throw it to a corner.** Grab the panel anywhere that isn't a button, a choice or a text field, and it follows your pointer exactly. Let go and it carries on the way you threw it: Yaap works out where it would come to rest (your hand's speed over half a second, like a flicked list on iOS) and sends it to the corner nearest that point, on whichever screen that is. A flick toward a corner is enough; you never have to drag it all the way. It flies on a spring that starts at your hand's speed and lands in the corner without bouncing. Grab it mid-flight and it stops under your pointer.
- **Moving it never takes the keyboard.** A drag leaves the focus where it was; a click without moving gives the panel focus, as before.
- **Tuck it into the side** to see what's under it before you answer: throw or drag it past the left or right edge of the screen (an edge with no other screen beyond it). The card slides into the edge and fades, leaving a tab 22 pt wide at the height you let go, with ツ and the number waiting. Click the tab, or pull it out, and the panel comes back to its corner; its buttons wait 0.4 s again. A new card doesn't pull it out: the tab's number goes up. Tucking takes the keyboard focus from the panel. It stays tucked until you bring it back or the panel goes away; it next appears in its corner.
- **It grows away from its corner.** At the top, its top edge stays put and it grows down; at the bottom, its bottom edge stays put and it grows up. The cards waiting behind always peek out underneath.
- **It appears from its corner:** the 8 pt settle comes from above at the top, from below at the bottom.
- Yaap remembers the corner and the screen, not the tuck. If that screen is gone, the same corner of the main screen.

## Settings

A small window (Graphite, 420 pt wide), opened from **Settings…** (⌘,) in the menu, and the only place all the choices live together. The menu keeps its quick toggles.

```
┌──────────────────────────────────────────────┐
│ Settings                                     │
│                                              │
│ Where the panel appears                      │
│ ┌────────────────────┐  Top right            │
│ │▭                  ■│  Throw the panel to a │
│ │                    │  corner to move it.   │
│ │□                  □│                       │
│ └────────────────────┘                       │
│ ──────────────────────────────────────────── │
│ Sound                     [ Off | Tink | … ] │
│   A soft sound when a request shows up.      │
│ ──────────────────────────────────────────── │
│ ☐ Show even in the app that asked            │
│ ☑ Focus the panel with ⌃⌥Y                   │
│ ☐ Launch Yaap at login                       │
│ ☐ Check for updates automatically            │
└──────────────────────────────────────────────┘
```

- **Where the panel appears:** a small drawing of a screen, a corner button in each corner, the current one filled in Yaap blue. Picking one moves the panel there at once.
- **Sound:** off by default. A few quiet system sounds to pick from, each played once as you pick it.
- The same toggles as the menu: **Show even in the app that asked**, **Launch Yaap at login**. And **Focus the panel with ⌃⌥Y**, on by default, and **Check for updates automatically** (Updates, below).

## Updates

Yaap updates itself with [Sparkle](https://sparkle-project.org), the usual way for Mac apps outside the App Store, and only with your say-so:

- **It asks first.** The second time Yaap opens, Sparkle's own window asks whether to check for updates automatically. Until you say yes, Yaap never goes online. The answer is the **Check for updates automatically** setting, and **Check for Updates…** in the menu checks once, whenever you choose.
- **What a check sends:** a request for Yaap's update feed on GitHub, which tells GitHub the Yaap version asking. Nothing about you, your sessions or your requests. No system profile.
- **Only Yaap's own updates install.** Each release is signed with the maintainer's key, and the app holds its public half: Sparkle refuses anything else. An update installs when you agree, never in the middle of a card.
- Changes apply at once; there is no Save button.

## Sound

Off by default. When it's on: one sound when a card arrives and the panel shows it, at most once every 2 s. Never while the panel waits in the app that asked (Claude's own prompt is right there), and never for the cards that join a queue already on screen.

## Look

**Graphite**: barely-warm neutrals, a dense layout, mono only for what's technical, and one accent, Yaap blue `#3573FF`, for the blue button, focus and progress. Code follows the light or dark mode.

### Colours

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| `surface` | `#FFFFFF` | `#1B1B1A` | the card |
| `strip` | `#FAFAF9` | `#20201F` | the "who is asking" band |
| `ink` | `#1A1A19` | `#F5F5F4` | text, ticks, Deny's label |
| `sub` | `#3F3E3B` | `#D4D3D0` | secondary text that must read well |
| `muted` | `#6B6A66` | `#A3A29E` | labels, meta, quiet buttons (4.8:1 on `surface`) |
| `line` | `#ECEBE8` | `#2A2A28` | hairlines, list dividers |
| `lineStrong` | `#D9D8D4` | `#3B3A37` | Deny's outline |
| `selected` | `#F4F4F2` | `#252524` | a picked option |
| `chip` | `#F2F2F0` | `#262625` | inline code |
| `code` / `codeInk` | `#FAFAF9` / `#1A1A19` | `#131312` / `#E8E7E4` | code blocks |
| `prompt`, `plus` | `#15803D` | `#4ADE80` | `$`, added lines' sign |
| `minus` | `#B91C1C` | `#F87171` | removed lines' sign |
| code: keyword, JSON key | `#1D4ED8` | `#8DB4FF` | keywords, JSON keys |
| code: string | `#9A4A0B` | `#F5C27A` | strings |
| code: number | `#7C3AED` | `#C4A1FF` | numbers, `true`, `false`, `null` |
| code: comment | `muted` | `muted` | comments |
| diff rows | `#FEF3F2` / `#F0FBF3` | red / green at 10 % | removed / added lines |
| diff marks | `#FDCDCA` / `#BDEFCC` | red / green at 30 % | changed words |
| `accent` | `#3573FF` | `#3573FF` | the blue button, progress |
| focus ring | `#3573FF` at 35 %, 3 px | `#6196FF` at 45 %, 3 px | keyboard focus on a control (never around the panel) |

### Type

| | macOS | Windows |
| --- | --- | --- |
| Text | SF Pro | Segoe UI Variable |
| Code, paths, branch, counts | SF Mono | Cascadia Mono |
| Title | 15 semibold, tracking −0.01 em | 15 semibold |
| Body, options, buttons | 13 | 13 |
| Labels, secondary | 12.5 | 12.5 |
| Meta (strip line 2, kind label) | 11.5 | 11.5 |
| Code | 12.5, line height 1.55 | 12.5, line height 1.55 |

### Shape and space

| | macOS | Windows |
| --- | --- | --- |
| Card corners | 12 | 8 |
| Code blocks, option lists | 8 / 9 | 4 |
| Buttons | 7, 30 pt tall | 4, 32 px tall |
| Card width | 420 | 420 |
| Padding | 16 sides; strip 10 / 9; footer 12 | same |
| Gaps | 10 in the middle band, 8 between buttons | same |
| Shadow | 0.5 px hairline + 1 / 8 / 24 px layered shadows | 1 px stroke + an 8 px shadow (Windows 11 flyout) |
| Material | solid `surface` (no glass) | solid `surface` (Mica optional behind the window) |

### Buttons

- **Allow / Next / Send:** `accent` background, white semibold label, a faint top highlight and a 0.5 px darker edge. Hover darkens to `#2A63E8`.
- **Deny / Back:** `surface` with a 1 px `lineStrong` outline. Deny is never red: denying is the safe choice.
- **Answer in …:** a quiet text button in `muted`.
- Asleep for 0.4 s after a card reaches the front (opacity 0.45), then they wake up.

## Motion

Short, eased out, never bouncy. Exits are faster than entrances. One curve: `cubic-bezier(0.23, 1, 0.32, 1)` (SwiftUI `.timingCurve(0.23, 1, 0.32, 1, duration:)`, AppKit `CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)`, WinUI a `KeySpline` of 0.23,1 0.32,1).

One spring, for the throw only: it starts at your hand's speed, so the panel keeps going the way you sent it instead of starting again from rest. Critically damped (no bounce), response 0.32 s, and never faster toward the corner than lands without overshooting it.

The panel's window is moved and faded frame by frame by Yaap itself, never by the system's window animations. That way a card that changes the panel's height mid-move only changes its height: the edge at its corner stays where the motion puts it.

| What | Motion | Time | Reduce Motion |
| --- | --- | --- | --- |
| Panel appears | fades in and settles 8 px from its corner, scale 0.98 → 1 | 200 ms | fade, 150 ms |
| Panel goes away | fades out, no movement | 120 ms | same |
| Thrown | follows the pointer 1:1, then the spring from your hand's speed to the corner | about 300 ms | follows the pointer; on release fades out and back in at the corner, 120 ms each |
| Moved from Settings, brought back from a tuck | slides with the curve | 220 ms | fades out and back in at its new place, 120 ms each |
| Tucked | the spring into the edge; the card fades out and the tab in | spring; fades 160 ms | fade |
| ⌘ key chips | none: at once | 0 | same |
| Card answered | up 6 px, fades, scale 0.98 | 140 ms | fade, 100 ms |
| Next card takes the front | rises from its stack position; content fades in over 160 ms | 220 ms | fade, 150 ms |
| A card joins the queue | a stack edge slides out from under the front card | 160 ms | fade |
| Buttons wake up | opacity 0.45 → 1, after the 0.4 s arming | 160 ms | same |
| Next / Back, by click | the new step comes 16 px from the side you're heading to | 200 ms | fade, 120 ms |
| Anything by key | none: at once | 0 | same |
| Option picked | dot or tick scales 0.5 → 1, row tints | 160 ms | colour only |
| Press | buttons scale 0.97; option rows only tint, since they share one bordered list | 120 ms | none |
| Hover | background, pointer devices only | 120 ms `ease` | same |
| Allow ↔ Always allow | crossfade with a 2 px blur, width kept | 180 ms | crossfade |
| Queue count | the number rolls up or down | 160 ms | none |

Never animate from scale 0, never animate layout when a transform will do, never put a bounce in front of a decision.

## Accessibility

- **VoiceOver / Narrator:** "Permission request from web-app on branch main, in iTerm: Bash command, run the test suite, one file at a time. npm test -- --runInBand." That's the card's own label, and what VoiceOver announces each time a card comes to the front of a panel on screen: when one arrives, when the next follows an answer, when one that waited in the asking app shows. The panel never takes the keys by itself, so this is how you learn a card is there. By kind, after the colon: "Edit Greeting.swift, 3 lines added, 2 removed"; "Write notes.txt, 3 lines"; "Notebook demo.ipynb, cell-1"; "Read /etc/hosts"; "Web search, weather in Paris today"; "Fetch https://…"; "Plan, Add a README"; "github tool, create_issue"; and a question: "Question from web-app …: Which colour do you like?" ("3 questions. First: …"). Options are radio buttons or checkboxes with their descriptions; the progress reads "Question 2 of 3".
- **Contrast:** text at least 4.5:1, including `muted` on `surface` and `strip`, and code's colors on `code`. Increase Contrast / high contrast: hairlines to `lineStrong`, sleeping buttons at 0.6.
- **Reduce Motion:** fades yes, moves no, the same rule for every one of the owner's apps and sites (Dec 9, 2026). Nothing slides, scales, spins or scrolls by itself; things may fade in and out, briefly; a large surface that changes place fades out and back in rather than jumping. Anything that changes on its own can be paused, or ends within a few seconds. The table above has each case.
- **Keyboard only:** everything works once the panel has focus, and ⌃⌥Y or Show panel gives it focus (Keys).

## Not Claude's look

Yaap sits next to Claude Code and is clearly not Claude. Fine: the same words and keys as Claude Code's own prompt, neutral surfaces, a dense layout, mono for technical things, saying "works with Claude Code". Not fine: Claude's orange as a main colour, Anthropic's typefaces (licensed, and theirs), the spark mark, or layouts copied from Claude's apps. The reasons: CLAUDE.md and PLAN.md's branding rules, trust (you must know whether you're answering Claude's own prompt or a third-party panel), and the launch.

## Later

- A quiet hint on commands that delete, force-push, use `sudo` or pipe a download into a shell. It must never read as "this one is safe".
- The compact pill that expands into a card, if the card proves too big in daily use.

## The site

The panel in the hero and the demos is this document's panel, with its tokens and timings. Around it, the site has Yaap's own identity, grown from the ツ. The identity system, its idea (the corner of your eye), the atom (the ツ's eye, open, shut or wide) and its lines, is in [brand/direction.md](../brand/direction.md); the site's headline is its line, "One glance. One answer." Everything is cut from the mark's outline or from type, never drawn by hand; the desktops' wallpaper is the one thing that isn't Yaap's. See it all on one page at `site/identity/` (not linked from the site).

- **The ツ is a face.** Its two eyes and its smile are separate shapes, so it can react: each eye closes along its own 21° slant, and the smile lifts from its lower end. In the header it winks once as you arrive (once a visit), and smiles and winks when you point at it. In the hero's menu bar it dozes while nothing is waiting, perks up when a request arrives, and smiles when you've answered everything. Each reaction plays once and never loops. With Reduce Motion it stays still.
- **The name is drawn:** "yaap", lowercase, in the ツ's own font (Source Han Sans Bold), its corners softened like the mark's ([brand/README.md](../brand/README.md)). The header shows the mark and the name, never the app icon's tile (the tile is for the Dock).
- **Type:** headings in Geist Medium, bundled (OFL), at −0.02 em, as the identity sets them ([brand/direction.md](../brand/direction.md)). Everything else is in the system font, like the app. Nothing is loaded from elsewhere.
- **Blues only:** mist `#C9D9FB`, cornflower `#8FB0FF`, Yaap blue `#3573FF`, deep `#1F4FD6`, and two night blues for the dark band, `#16213C` and `#1C2A4B`. No second accent and no purple-to-blue gradients.
- **The wallpaper is not branded.** Each little desktop in the demos looks like a Mac as it comes: soft folded ribbons in the site's blues, in a day version and a night version, rendered in Blender ([site/tools/wallpaper.py](../site/tools/wallpaper.py)). It's original, not Apple's: Apple's wallpapers are theirs. The ツ shows up on the desktop only where a Mac would show Yaap: in the menu bar.
- **Patterns:**
  - **The eye ribbon:** the ツ's eye, repeated at its own slant in the four blues. It forms the seam under the hero and the top edge of the footer. It drifts right to left only while you scroll. The first time you see it, its eyes blink in a wave, 24 ms apart.
  - **The night band:** where a page asks you to download or tip, the section goes dark from edge to edge. A checkerboard of the two night blues fills its right side and fades out toward the words. Its pieces are faces: as the band comes into view they appear one by one, then take turns moving diagonally like checkers pieces, on the lighter squares. One jumps another, which flinches. A face that lands on one of the two lit squares turns white and smiles. It plays once (about four seconds), then the board is still; with Reduce Motion the pieces are simply in their last places.
  - **The dither:** each page's header has the ツ blurred into light and drawn as an ordered (8×8 Bayer) dither of blue dots, under a fine grain.
- **Buttons:** the primary is the panel's Allow at page size. Point at it and a band of light crosses it once (700 ms); a Download arrow also dips 2 px. The secondary is a soft blue tint. Both press to 0.97, hovers work only on pointer devices, and the logo never goes in a button.
- **Show, don't list.** The hero is the working panel with every motion above, and each claim has a live demo built from the same card: the panel that waits, a throw and a tuck, the buttons' wake-up, the first answer winning, the ⌘ keys, every kind of card.
- **Icons are Phosphor's** (MIT), drawn by [morph](https://cesarvenzac.com/morph). Duotone for what a page talks about, where the fill is the object itself; bold for controls and checks. The icons of the claims, of Works with and of Privacy sit on a Yaap-blue tile. A claim's icon morphs once, as it comes into view, from the problem to the answer (a timer into a shield). Copy morphs into a check; ☰ into ×; + into −.
- **Motion on the page:** sections rise 12 px and fade in once, 500 ms, 50 ms apart; questions open in 220 ms and close in 160 ms; a phone's menu drops 4 px in 180 ms. Nothing waits for an animation before it can be clicked. With Reduce Motion: fades only, and icons change at once. Nothing on the page moves on its own: motion answers a scroll, a point or a click.
- **Light and dark** follow the system until you pick one with the switch in the header; the page remembers your choice, and the change crossfades in 160 ms.
