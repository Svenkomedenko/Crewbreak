# Crewbreak

A 2D top-down social deduction game for the browser, made with **Godot 4.3+**
(GDScript, GL Compatibility renderer, single-threaded HTML5 export).
One human plays with up to 14 bots on one of three hand-built stations. Crewmates
do tasks and find the Impostors; Impostors kill, vent and sabotage. Bots chat
in meetings – optionally powered by Claude (Anthropic API), with a complete
offline rule-based fallback.

All art is drawn procedurally in code and all audio is synthesized at runtime,
so the project has no external assets and the web build stays small.

---

## 1. Open the project

1. Install **Godot 4.3** (or newer 4.x) – the standard build, not .NET.
2. Start Godot → **Import** → select `project.godot` in this folder.
3. Press **F5** to play. The first screen is "Click or tap to start" (browsers
   only allow audio after a user interaction, so audio is unlocked there).

## 2. Export for the web

1. Install the export templates: **Editor → Manage Export Templates → Download and Install**.
2. **Project → Export…** – the preset **Web** is already configured:
   * single-threaded (`Thread Support` off) – works on itch.io, GitHub Pages
     and any static host without special COOP/COEP headers,
   * custom loading screen (`web/shell.html`),
   * virtual keyboard enabled for mobile chat,
   * output `build/web/index.html`.
3. Click **Export Project** (uncheck "Export With Debug" for a release build).

Command line:

```bash
godot --headless --export-release "Web" build/web/index.html
```

## 3. Test locally

Browsers refuse to run Godot builds from `file://`. Start a small server:

```bash
python serve.py            # http://localhost:8000
# or
cd build/web && python -m http.server 8000
```

Open <http://localhost:8000> in Chrome, Edge, Firefox or Safari (desktop or mobile on the same network).

### Single HTML file

`dist/crewbreak.html` is the whole game in **one self-contained file** (about
11 MB): the engine, the game data and the audio worklet are embedded
(gzip + base64) and unpacked in the browser. Double-click it to play from disk,
or upload just this one file anywhere. Rebuild it after a new web export with:

```bash
python tools/make_single_html.py     # writes build/crewbreak.html
```

It needs a browser with `DecompressionStream` (Chrome/Edge 80+, Firefox 113+,
Safari 16.4+). Opened from disk (`file://`), settings are stored per file
location by the browser; AI dialogue via an API key also works from disk.

## 4. Publish

### itch.io
1. Zip the **contents** of `build/web` (so `index.html` is at the zip root).
2. New project → *Kind of project*: **HTML** → upload the zip → tick
   **This file will be played in the browser**.
3. Viewport e.g. 1280 × 720, enable **Fullscreen button** and
   **Mobile friendly** (landscape). SharedArrayBuffer support is *not* needed.

### GitHub Pages
1. Copy the contents of `build/web` into a `docs/` folder (or a `gh-pages` branch).
2. Repository **Settings → Pages** → deploy from that branch/folder.
3. Open `https://<user>.github.io/<repo>/`.

---

## 5. AI dialogue (Claude) – optional

Without any setup the bots use the **offline dialogue engine**
(`scripts/meeting/dialogue_rules.gd`): hundreds of templates, alibis built from
each bot's memory log, confirmations and call-outs, replies to everything you
type, voting from suspicion. The game is fully playable this way.

For more natural conversations the bots can use **Claude Haiku 5.5**
(`claude-haiku-5-5`) through the Anthropic Messages API. There are two ways:

### Option A – your own API key (simplest)
1. Get a key at <https://console.anthropic.com/> (Claude Console account).
2. In the game: **SETTINGS → Anthropic API key** → paste → **TEST KEY**.
3. The key is stored **only locally** in `user://settings.cfg` (in the browser
   this is IndexedDB of that site). It is never part of the project or the
   exported files, and it is sent only to `api.anthropic.com`.
   The request uses the `anthropic-dangerous-direct-browser-access: true`
   header that Anthropic requires for calls made directly from a browser.
   **CLEAR KEY** removes it.

> Anyone with access to your browser profile can read a locally stored key.
> Use a key with a low spending limit, or use Option B for a public build.

### Option B – proxy server (key stays on your server)
`proxy/server.js` is a tiny Node.js (18+) proxy with **no dependencies**. The
key lives only in an environment variable on the server; players need no key.

```bash
ANTHROPIC_API_KEY=your-key-here node proxy/server.js
# optional: PORT=8787 ALLOWED_ORIGIN=https://you.itch.io RATE_LIMIT=30
```

Then in the game: **SETTINGS → Proxy URL** → `http://localhost:8787/v1/messages`
(or your deployed URL, which must be HTTPS when the game is served over HTTPS).
When a proxy URL is set the game sends no key at all. The proxy only allows the
Haiku model, caps `max_tokens`, limits body size and rate-limits per IP.

### How the bots use it
* One batched request per round asks for several NPC messages as structured
  JSON (`output_config.format` with a JSON schema); votes are decided by a
  separate JSON request.
* Each NPC gets its name/color, personality, true role, skill, its own
  **memory log** (timestamped sightings), the full chat so far, who died where,
  and previous meetings. Crewmates tell the truth from memory (which can be
  wrong for low-skill bots); Impostors lie with a planned alibi.
* If a request fails or takes too long, the offline engine answers instead, so
  you are never left without a reply. After repeated failures the meeting
  switches to offline dialogue and the status line says so.

---

## 6. Controls

| Action | Keyboard / mouse | Controller | Touch |
|---|---|---|---|
| Move | WASD / arrow keys | Left stick / D-pad | Virtual joystick (left) |
| Use / task / vent / fix | E or Space | A | USE button |
| Kill (Impostor) | Q | X | KILL button |
| Report body | R | Y | REPORT button |
| Sabotage map (Impostor) | F | – | SABOTAGE button |
| Task list | TAB | Back | tap the task list |
| Minimap | M | – | MAP button |
| Close window / cancel | ESC | B | X button |
| Chat in meetings | type + Enter | – | tap the text field (keyboard opens) |

Touch controls appear automatically on touch devices. Fullscreen buttons are in
the main menu and in-game (top right).

## 7. Match setup

Every option on the MATCH SETUP screen changes gameplay and is saved locally:
players (4–15), impostors (1–3, automatically limited to a third of the players),
your role (Random/Crew/Impostor), bot skill (Easy → Expert), emergency meetings,
discussion and voting time, kill cooldown and distance, impostor/crew vision,
sabotage cooldown, player speed, confirm ejects, common/long/short task counts,
visual tasks, task bar updates, anonymous votes, music and sound volume.

Bot skill in short:
* **Easy** – slow reactions, forgets and mixes up rooms, wanders, kills in front of witnesses, votes randomly at times.
* **Normal** – solid tasks, reports bodies, moderate memory.
* **Hard** – buddy system, tracks suspicious movement, logical votes.
* **Expert** – Impostors only kill without witnesses, build alibis, self-report and fake tasks convincingly; crewmates cross-check every claim.

## 8. Project layout

```
project.godot, export_presets.cfg, web/shell.html (loading screen)
scenes/              boot, main menu, match setup, game, end screen, minigames/*.tscn (one per mini-game)
scripts/autoload/    settings (save/load, input map), audio (synth SFX + music), juice, LLM client, game state
scripts/world/       map data (3 maps), grid world + pathfinding, rendering, fog of war, actors, bots, memory, tasks, sabotage, match
scripts/meeting/     meeting UI, meeting brain (LLM + scheduling), offline dialogue rules
scripts/minigames/   minigame base (panel, feedback, completion) + 15 mini-games
scripts/ui/          UI kit, menus, HUD, minimap, touch controls, overlays
proxy/server.js      optional API proxy     serve.py   local web server
tools/               headless checks: check.tscn (compile all), sim.tscn (bot soak test), validate_maps.gd
```

Developer checks (headless):

```bash
godot --headless --audio-driver Dummy res://tools/check.tscn            # load every script/scene
godot --headless --audio-driver Dummy res://tools/sim.tscn -- map=2 players=15 skill=3
godot --headless --audio-driver Dummy --script tools/validate_maps.gd   # map reachability
```

## 9. Technical notes and deliberate deviations

* **Pathfinding uses `AStarGrid2D`** on the map's 40 px grid instead of
  `NavigationAgent2D`. The maps are data-driven grids, so a grid A* is exact,
  very fast for 15 agents and fully deterministic in a single-threaded web build
  (navigation-server baking and avoidance cost more there). Paths are smoothed,
  wall-adjacent cells are penalised, and bots have stuck detection and re-pathing.
* **Limited vision is a ray-cast visibility polygon** (fog of war drawn as a
  triangle mesh) instead of `PointLight2D` + `LightOccluder2D`. 2D lights are
  expensive in the GL Compatibility renderer, especially on phones; the ray-cast
  fog gives the same wall-occluded vision at a stable 60 FPS.
* Collision is resolved against the same grid (axis-separated box sweep), so
  locked doors (Lock Doors sabotage) are just blocked cells.
* Only the Empty Garbage mini-game uses physics (`RigidBody2D` trash in its own
  `SubViewport` world).
