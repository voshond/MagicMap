# Development

The developer manual behind the [README](../README.md)'s "How it works".


The rebuild's design is in [architecture.md](../architecture.md); the addon (the repo root is the
addon root, `MagicMap.toc`), its folders, load order and the Runtime contract are in
[structure.md](structure.md). **Atlas** (`atlas/`) is the library of facts that hold
(tiles, labels, walk grid, uiMaps, areas, places, interiors and the capitals' buildings,
NPCs / objects / items / quests, coordinates and camera maths), from data the offline tools generate (`Data/`, see
[atlas-data.md](atlas-data.md)).

## Setup

    python3 -m venv .venv && .venv/bin/pip install -r tools/requirements-dev.txt

## Regenerate data

Each generator reads a local install (see its docstring for options) and states the build
in its output's header. Run them in this order: gen_tilecolor and gen_interiors read Data/Tiles.lua (gen_base too, with TileColor, Areas and AreaGrid, so it runs after them), gen_questie
reads Data/UiMaps.lua from gen_world and gen_world's ItemIcons reads gen_questie's
Data/Items.lua (the data diet), so gen_world runs again after it; gen_labels reads Anchors,
Places, Areas, UiMaps, Tiles and Walk, so it runs last. The rest are independent. gen_questie's
four files (Npcs, Objects, Items, Quests) come from QuestieDB and Questie, used under
their GPLv3 terms (NOTICE.md); they're committed like the rest.

    W="/Applications/World of Warcraft"
    .venv/bin/python tools/gen_tiles.py     local "$W" wowf -o Data/Tiles.lua
    .venv/bin/python tools/gen_tilecolor.py local "$W" wowf -o Data/TileColor.lua
    .venv/bin/python tools/gen_anchors.py   local "$W" wowf -o Data/Anchors.lua
    .venv/bin/python tools/gen_walk.py      local "$W" wowf --cache promo/walkfine -o Data/Walk.lua  # + WalkParts.lua
    .venv/bin/python tools/gen_walk_rough.py --cache promo/walkfine -o Data/WalkRough.lua
    .venv/bin/python tools/gen_walk_regions.py -o Data/WalkRegions.lua   # + WalkGraph.lua; again after walk_links.json changes
    .venv/bin/python tools/gen_areagrid.py  local "$W" wowf -o Data/AreaGrid.lua
    .venv/bin/python tools/gen_world.py     local "$W" wowf -o Data   # UiMaps, Areas, Places, ItemIcons
    .venv/bin/python tools/gen_questie.py "$W/_forever_/Interface/AddOns/QuestieDB"
    .venv/bin/python tools/gen_chains.py    # Data/QuestChains.lua, from Data/Quests.lua
    .venv/bin/python tools/gen_world.py     local "$W" wowf -o Data   # again: ItemIcons for the items kept
    .venv/bin/python tools/gen_labels.py    -o Data/Labels.lua
    .venv/bin/python tools/gen_interiors.py local "$W" wowf -o Data/Interiors.lua   # reads Data/Tiles.lua's maps
    .venv/bin/python tools/gen_base.py      local "$W" wowf   # Textures/Base*.blp and Data/Base.lua; reads Tiles, TileColor, Areas, AreaGrid (--preview DIR: PNGs)
    .venv/bin/python tools/gen_sea.py       local "$W" wowf   # Textures/Sea*.tga and Data/Sea.lua, from the terrain (--bake demo/sea: the demo's)
    .venv/bin/python tools/gen_light.py     local "$W" wowf -o Data/Light.lua   # the time-of-day tint's light tables (no build in its header: compare the diff)

The transports and the zone facts come from a MapUtils checkout (https://github.com/d4kir92/MapUtils, GPLv3:
NOTICE.md), not the client; its Lua is read as data only:

    git clone --depth 1 https://github.com/d4kir92/MapUtils ../MapUtils
    .venv/bin/python tools/gen_transports.py ../MapUtils   # Data/Transports.lua (reads Data/UiMaps.lua)
    .venv/bin/python tools/gen_zone_facts.py ../MapUtils   # Data/Fishing.lua, Data/Legacy.lua
    .venv/bin/python tools/gen_instances.py ../MapUtils    # Data/Instances.lua, Textures/Dungeon*.blp (ADR 0013)

The map art repairs aren't regenerated with the rest: a new run gives new pictures, and each costs money
(OpenAI's image edits; the key is `OPENAI_API_KEY` or the repo's `.env`). `tools/ai_regions.json` holds the
places and which candidate was picked; `tools/ai_fix.py` makes candidates for one place, under `demo/aifix/`
(gitignored); `tools/ai_map.py` runs it for the listed places and bakes the picks. After a game patch that
changes tiles under a place, repaint it or the setting's build check keeps the patches off. The addon draws them on
the stamped build and later builds of the same version (Atlas.RepaintFits: builds within a version haven't touched
their tiles so far); still run `tools/ai_map.py check` on each new build, and `stamp` once it's clean. See
[ADR 0011](decisions/0011-ai-map-art.md).

The chrome's art (the atlases, files and fonts ui/Art.lua lists) is the client's own, and a name a build drops
draws nothing, silently. Nothing looks at login (about 100 probes a session, for an answer only a build changes), and
the tests check against the sim's list, not the client: on each new build, type `/mm check art` in game. It prints
the names the client lacks and traces each (`art`: `tools/telemetry.py --trace`).

The demo's assets, after the above: [demo/README.md](../demo/README.md).

## Install and try it in game

    .venv/bin/python tools/install.py      # into _forever_ (WoW Forever); another flavor folder as argument
    .venv/bin/python tools/install.py --host arch   # into the client on another machine, over ssh + rsync

`--host` (default `$MAGICMAP_HOST`; `--host ""` installs here) runs the same checks against the host's
AddOns folder (one `ssh host python3 -`) and rsyncs the staged, stamped build there; its WoW folder is
`--wow`, else `$MAGICMAP_HOST_WOW`, else arch's Faugus install (`HOST_WOW` in tools/install.py). The host
needs python3 and rsync.

It writes the TOC from the folders' `files.txt` (`--toc`: only that), then copies the TOC, its
files and Textures/ into `Interface/AddOns/MagicMap`. That is 1.0's folder too: while 1.0 is there it stops,
and `--replace-spike` moves 1.0 to `MagicMap.spike-backup` first (its saved data isn't
read: docs/decisions/0007-v2-storage-names.md). Log in (it says when files are new to the client:
restart it, not `/reload`), then:

- `/mm help` lists the commands. On a fresh install nothing of Blizzard's is touched until the welcome
  (ui/Welcome.lua) is answered: click the minimap button (or `/mm`) and pick what MagicMap replaces. After that,
  with the minimap replaced the map sits on the Minimap's spot from login (`/mm` or the minimap button hides and
  shows it, M grows it into the big map, `/mm reset` puts it back); the settings are the gear's Settings, `/mm feel`,
  or Game menu -> Options -> AddOns -> MagicMap
- with the map shown, Blizzard's Minimap draws its blips over the map (the overlay: `/mm overlay` says
  where it sits and why it hides); `/mm minimap blizzard` gives it back, `/mm layer <name>`
  toggles a layer (flow: docs/structure.md "One flow end to end")
- `/mm pins`, with the cursor on a pin that won't hover or click, or on two that overlap: what has the mouse, our
  pins and other addons' icons at the cursor, and how many of ours in view lie under another pin or an addon's icon;
  saved as a mark too (`tools/telemetry.py --marks` after a `/reload`)
- `/mm perf load`: Atlas's load cost (ms, KB) and time per step / event / timer / job
- `/mm errors`: errors caught so far (each is also printed once when it happens)

Trying the welcome: `/mm welcome` shows it again any time (Escape or the close button saves nothing). To see it
as a new player does, quit the game, delete the `MagicMap2DB` table from
`WTF/Account/<account>/SavedVariables/MagicMap.lua` (or that file), log in and click the minimap button.
An existing 2.0 save migrates instead, both replaced and no welcome (ui/Replace.lua `Load`). In the sim,
`sim.boot(saved="MagicMap2DB = nil")` is a fresh start (tools/tests/test_replace.py).

## Release

Set `## Version:` in `MagicMap.toc` (and README's zip name, tools/install.py's), add the version's notes at the top
of [CHANGELOG.md](../CHANGELOG.md), run every generator on the installed client (above; the QuestieDB-derived five
too) and `tools/check.sh`, commit, tag `v<version>`, then

    tools/package.sh v3.2.0   # dist/MagicMap-v3.2.0.zip

One zip of the committed tree, with LICENSE and NOTICE.md; it's unzipped into a scratch AddOns folder and loaded in
the sim from there (every TOC file present; 0 errors) or isn't written. It goes on the GitHub release with the
version's CHANGELOG section as its notes; the CurseForge / Wago listing is [dist/listing.md](../dist/listing.md).

## Telemetry

Play, `/reload`, then read what the addon saved (sessions, what each noticed without being asked: hovers with no
tooltip, clicks nothing came of, zooms nobody asked for, with a journal of what you did; errors with stacks, marks with
state and trace, screenshots matched to `/mm shot`, the validation log, client `Logs/` lines
that mention the addon, and other addons' errors while ours was loaded). The contract is [telemetry.md](telemetry.md).

    .venv/bin/python tools/telemetry.py                  # everything, newest first
    .venv/bin/python tools/telemetry.py --watch          # the newest session's odds, rates and journal (--trace: all of it)
    .venv/bin/python tools/telemetry.py --errors --full  # one section: --watch --errors --marks --shots --validation --logs
    .venv/bin/python tools/telemetry.py --since 30 --json   # last 30 minutes (or an ISO time), as JSON

Options: `--wow` (or `MAGICMAP_WOW`), `--flavor` (default `_forever_`), `--sv <file>`, `--trace N`.

## Test and lint

The tests include a headless smoke test: the TOC's files loaded in order on a simulated WoW
Forever client (`tools/tests/wowsim.lua`), logged in, ~60 frames and every `/mm` command,
with no Lua error expected; `tools/luacheck.py` over the TOC (globals, every file listed,
the TOC = what the folders' `files.txt` make: `tools/install.py --toc` writes it); and
`tools/lint_div.py`, no `/` that may divide by 0 (docs/structure.md "Rules"). luacheck runs as a
test (test_luacheck).

    tools/check.sh                                     # all three, as CI runs them (makes .venv if missing): before committing
    tools/check.sh --quick -k zoom                     # lint_div + the plain pass alone, pytest arguments passed on: while iterating
    PYTEST_XDIST_AUTO_NUM_WORKERS=4 tools/check.sh     # 4 workers in all (default: the CPUs), for several checks at once
    MM_CLOCK_SCALE=4 tools/check.sh                    # the sim's real clock 4x slow: the tests (counted clock) don't notice
    .venv/bin/python -m pytest tools/tests -q -p no:cacheprovider
    .venv/bin/python tools/luacheck.py                 # the TOC's files: globals, TOC, boundaries
    .venv/bin/python tools/lint_div.py                 # each / by a literal, a constant or a reason

`check.sh` runs the tests twice side by side (plain, and `MM_STRICT=1`), each spread over half the
CPUs by pytest-xdist, so every test boots its own Lua and writes only under its `tmp_path`
(`UPDATE_GOLDEN=1`: one pass after the other, the goldens rewritten by the first). `--quick -k X`
runs in one process (a few tests: workers cost more than they save); `--quick -n0 -s` shows the
tests' prints.

`tools/sim.py` drives the same simulated client (the tests boot through it) from Python or the
shell: `s = sim.boot(priced=True)`, then `s.blips([("Mailbox", 40, 20)])` (yards east and north of
where you log in), `s.slash("/mm toggle")`, `s.run(6)` (past login's 5 s grace: a grace's frames
aren't in perf's byState), `s.wheel(3)`, `s.drag(200, 0, 20)`, `s.walk(10, "east")`, `s.press("M")`,
`s.lua(code)` (sim and ns are locals), and read back
`s.perf()` (FrameStats: byState, alloc, ledger; per-name calls), `s.errors()`, `s.layers()`,
`s.pins()` (what's drawn: every pin and pill shown, T.Drawn; `pins` in a script);
`s.T` is the replays' harness (tools/tests/harness.lua: `sim.checked()` boots through its T.Boot, T.Invariants
after every frame, and `T.strictPins = True` adds one pin per real thing across layers). From the shell, a script:

    .venv/bin/python tools/sim.py --priced --run 'blip Mailbox 40 20; slash /mm toggle; run 6; wheel 3; run 2; perf; layers'
    .venv/bin/python tools/sim.py --run 'run 1; lua local cam = ns.UI.Camera.cam
    return cam.zoom, cam.cx'                          # lua: the rest of the script, lines and ';' as is
    .venv/bin/python tools/sim.py --help              # the commands

CI (`.github/workflows/check.yml`) runs `tools/check.sh` on every push and PR.

## Proof pictures

`tools/proof.py` drives the simulated client to a few states (the small map, the big map with its quest log, a map
picked from the zone title's menu, a folded header, the quest log off) and renders the window's frames to SVG and PNG,
with a contact sheet, in `.proof/` (gitignored):

```sh
.venv/bin/python tools/proof.py            # every scenario; .proof/index.html
.venv/bin/python tools/proof.py questlog   # those whose name holds the text
```

It renders with wowproof from [wow-ui-testing](https://github.com/voshond/wow-ui-testing), our shared test
library: `scripts/fetch-wut.sh` (a copy of the library's own) downloads the commit `.wut-version` pins into `.wut/`
(gitignored, never in the release zip: it's PolyForm Noncommercial), and `tools/proof.py` runs it first, so a clean
clone needs nothing else (the library is public; `GITHUB_TOKEN`/`GH_TOKEN` or a logged-in `gh`, when there, only
spare GitHub's rate limit). To bump it, put the new commit's full SHA in `.wut-version` (the next run refetches). While working on the
library itself, point `WUT_DIR` at its checkout instead:

```sh
bash scripts/fetch-wut.sh                                            # .wut/ at the pin (a no-op once there)
WUT_DIR=~/Documents/GitHub/wow-ui-testing .venv/bin/python tools/proof.py
```

The same library holds the sim to the real client: `tools/tests/test_api_contract.py` checks every widget method
`tools/tests/wowsim.lua` defines (per object type) and every global and `C_*` function it installs against wowmock's
API snapshot for the Forever build. Today's gaps are in `tools/tests/api_allowlist.json`, each with its reason: a
ratchet, so a new one fails and so does an entry that's no longer a gap.

`tools/proof/wowsim.lua` is the adapter over the sim's widgets (it reports each texture's `file`, a path or a
FileDataID, and its `atlas`). The pictures prove layout, text and colour, as the tests can't (an anchor that stretches
a row reads the same text), and they draw Blizzard's real art:

- `Interface\...` paths come from [Gethe/wow-ui-textures](https://github.com/Gethe/wow-ui-textures) (the ref
  `clientdata/forever.json` pins), FileDataIDs (the minimap tiles, the atlas sheets) from wago.tools' CASC at build
  1.60.1.70862 (BLPs decoded by the library, PNGs by ImageMagick). Needs `curl`, `jq`, `luajit` and ImageMagick: the
  library's decoder uses LuaJIT's ffi and shells out, which the sim's Lua 5.1 can't, so `tools/proof.py` resolves each
  file in a `luajit` process. Without `luajit` the art stays dashed boxes.
- Atlases go through `tools/proof/atlases.lua`, a committed subset of the client's atlas table: the names this addon
  uses plus the ping atlases. A name the addon starts using (a new literal in `ui/`, `game/` or `atlas/` is found by
  itself; one built dynamically or without a hyphen goes in `tools/proof/atlas_names.lua`) needs a regeneration:

  ```sh
  .venv/bin/python tools/proof.py --atlases     # downloads the pinned wago.tools exports; rewrites tools/proof/atlases.lua
  ```

- The ground (the minimap tiles) renders too. Everything downloads once into `.proof-art/` (gitignored: never commit
  it; the first run with the ground is a few hundred files and takes minutes, later ones are cached).

| Env | Effect |
| --- | --- |
| `MM_PROOF_GROUND=0` | leave the ground out: fast, and the layout alone |
| `MM_PROOF_ART=DIR` | the art cache (default `.proof-art/`) |
| `MM_PROOF_ART_FETCH=0` | offline: only what's cached (the rest stays dashed) |
| `GH_TOKEN` / `GITHUB_TOKEN` | spares GitHub's rate limit for the texture mirror |

Still dashed: the addon's own textures (the base and sea pictures) and `Interface\WorldMap\Gear_64` (not in the art
mirror). The sim's atlas sizes (`Sim.atlases` in `tools/tests/wowsim.lua`, as Forever reports them) aren't the export's,
so a piece sized by them (the metal frame's edges) is drawn at the sim's size with the real art.

PNGs need `rsvg-convert`.

The same scenarios also run on wowmock, the library's mocked client, through its render CLI (`tests/proof/`,
configured in `tests/wut.config.lua`):

```sh
luajit .wut/wowproof/cli.lua                  # every scenario; .proof/index.html
luajit .wut/wowproof/cli.lua small-map        # those whose name holds the text
```

Their atlases and Interface file IDs come from the library's client tables plus MagicMap's own subsets,
`tests/proof/atlases.lua` and `tests/proof/files.lua` (`tests/proof/setup.lua` adds both with `ClientData.Add`). The file
table lets Forever-only files such as `Interface\WorldMap\Gear_64`, which the art mirror lacks, come from CASC by their
file ID. A new atlas name or `Interface\` path in the addon needs a regeneration (after `scripts/fetch-framesui.sh`, so
FramesUI's names are scanned too):

```sh
python3 -B .wut/scripts/atlas_catalog.py --fetch --output tests/proof/atlases.lua --scan 'atlas/**/*.lua' 'ui/**/*.lua' 'game/**/*.lua' 'runtime/**/*.lua' 'model/**/*.lua' 'Libs/FramesUI/**/*.lua'
python3 -B .wut/scripts/file_tables.py --fetch --scan 'ui/**/*.lua' --output tests/proof/files.lua
```

Both tables are pinned to the library's build: bumping `.wut-version` to a new build needs them regenerated.
`tools/proof/atlases.lua` stays for `tools/proof.py` alone.

## How to add a setting

A setting is declared once, in the file that uses it; the settings window (ui/Feel.lua) is built from what's
declared, so a declared setting is in the window, resettable and saved, with nothing else to change:

    UI.Feel.Add("map", "Names", {   -- its page's key and section (nil: above the page's sections)
        { key = "labels.alpha", kind = "slider", label = "Zone name opacity", min = 0.3, max = 1, step = 0.05,
          pct = true, default = ZONE[4], apply = SetAlpha, tip = "How solid the zone names are." },
    })

- **key**: `<area>.<name>`, the name it's saved by in `UI.saved.feel` (only while it differs from its default).
  Never rename one: players' values are under it.
- **default**: today's value, taken from the constant the code already has (one copy). A function is read when
  asked: a value inherited from another setting (until it's set, its row and its `apply` follow that one).
- **kind**: `toggle`; `slider` (`min`, `max`, `step`, the default on its step; shown as `pct`, `of`, or `fmt`);
  `select` (`options = { { label, value, icon? } }`, or a function giving them); `color` (`colors = { { name,
  { r, g, b } } }`; a custom `"#rrggbb"` through the client's colour picker; `Feel.RGB` reads either); `list`
  (`options`, `ordered`; the value the chosen joined by commas: `Feel.List`); `button` (`run`).
- **How the code gets it**: `apply(v)` (called on a change and as the map shows), or `Feel.Get(key)` where it's
  used, with `Feel.rev` to notice a change. A value its owner keeps elsewhere: `get`/`set` (and `keep = true` for a
  switch a reset mustn't touch).
- **when**: a key or a function; the row shows only while it's on.
- **under**: a key; the row stands under that one, shown once its plus is opened (Settings > Pins' families and
  types). **lazy**: true makes its row the first time it shows (a long closed list: the zones' tints). **art**: `function(row, last)`, a region drawn left of the label (a pin type's icon as the map draws it).
- **A new kind of pin**: `UI.PinTypes.Add({ id, family, name, look, icons?, groups?, tip })` beside the look it
  draws, and `type = id` on that look: its row on Settings > Pins comes with it (test_pins' `test_pin_inventory`
  fails for a pin drawn without a type, or art that isn't Blizzard's).
- **A page of its own**: `UI.Feel.Page({ key, title, icon, order, tip, sections })`, its order between the others'
  (General 10, Map 20, Title 25, Pins 30, Resources 35, Quest pill 40, Tracking 45, Pathing 50, Quest areas 60, Grouping 70, Diagnostics 90).

Then list it in ui/Feel.lua's header (its page's line) and docs/features.md's settings table. test_lookfeel's
`test_settings_declared` fails if the code reads a key by name that isn't declared, or a declared one lacks a page,
label, tip or default its control offers; `test_settings_layout` if a row doesn't fit its page (only Pins may scroll, with its rows opened).

## Boundaries

`tools/luacheck.py` enforces [architecture.md](../architecture.md)'s Rules per folder: the
globals each may read (`BOUNDARIES`: sections of `tools/lua51_globals.txt` and
`tools/wow_globals.txt`) and the `ns.<System>`s it may use (`NS_RULES`, a static scan).
Also: `Runtime.On` only in game/ (Game registers game events) and `UI.View` only in
game/Apply.lua (`ONLY`); only a system's own folder sets its fields, but for the hooks it
declares (`HOOKS`: Runtime's `onError`, `onTrace`); named frames only from `FRAME_NAMES`.

| folder   | globals                                       | ns                                         |
|----------|-----------------------------------------------|--------------------------------------------|
| atlas/   | Lua 5.1 only                                  | Atlas, Data (its generated `ns.Data`)      |
| runtime/ | Lua 5.1 + `[lua]` `[runtime]`: frame, clocks | Runtime                                    |
| model/   | Lua 5.1 only                                  | Model, Atlas, Runtime                      |
| ui/      | Lua 5.1 + `[lua]` `[ui]`: widgets, input     | UI, Atlas, Runtime; Model's read API (`Known`, `Target`, `Route`, `you`, `hooked`, `Focus`); `Game.Command` (slash and saved data too) |
| game/    | all of it, and only it the SavedVariables     | Game, Atlas, Runtime; `UI.View` (game/Apply.lua), `Model.Observe` / `Load` / `SAVED` |
| game/parts/, game/commands/ | as game/                     | Game, Atlas, Runtime (no View, no Model: Observe and Apply have those) |

Known violations waiting on a contract are `BASELINE` in `tools/luacheck.py` (each with
its TODO); the check fails once one is gone, so the list only shrinks.

## Demo

Atlas on its own in a browser (the hosted one: https://magic-map-outdoor.exe.xyz): the server runs Atlas in Lua (lupa) over its
bundled data and serves its answers as JSON; `demo/index.html` only draws them, Kalimdor, the Eastern Kingdoms and Zephras Isle
as one map. Its assets, how they're baked and how it's deployed: [demo/README.md](../demo/README.md).

    .venv/bin/python demo/server.py        # http://localhost:8000 (optional port argument)

