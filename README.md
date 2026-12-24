# Rodustry

Rodustry is [Mindustry](https://github.com/Anuken/Mindustry)'s game logic ported from Java to Luau, so it can run on
Roblox. It aims to port everything: both planets (Serpulo and Erekir), every block and unit, the AI, the campaign,
logic processors, the game modes and the map editor's tools.

Rodustry is derived from Mindustry by Anuke and contributors and is licensed, like Mindustry, under the GNU General
Public License version 3 ([LICENSE](LICENSE)). It is **not affiliated with or endorsed by Anuke or the Mindustry
project.** Please report problems with Rodustry here, not to Mindustry.

## Status

Every source file in scope is ported, replaced or left out for a stated reason: [PORT_STATUS.md](PORT_STATUS.md) counts
them, and [HANDOFF.md](HANDOFF.md) says what was checked and what wasn't yet, above all play with many real people. It is
silent as it comes: 15 of Mindustry's 16 tracks and one of its sounds may be used, and the other sounds' terms are a no or unknown
([LICENSES.md](LICENSES.md)). Its sprites have to be uploaded to Roblox first.
It ports Mindustry **v160.8** and the Arc commit that release builds with ([UPSTREAM.md](UPSTREAM.md)).
[docs/PLAN.md](docs/PLAN.md) has the milestones.

## How it is built

- `src/` is pure Luau: the simulation, content, campaign, logic processors and modes (`src/core`), what to draw
  (`src/view`), player intents and snapshots (`src/net`), and the public API (`src/api`). It uses no Roblox API, no
  clock and no unseeded randomness, so it runs and is tested outside Roblox, under [Lune](https://lune-org.github.io/docs).
- `roblox/` is the Roblox layer: the server runner, networking, a 2D top-down renderer and the UI.
  `demo.project.json` builds a demo place from both with [Rojo](https://rojo.space).
- Each Luau file derived from Mindustry or Arc names its source file at the top, says it was translated to Luau by
  Jlore Studios, and gives the date and what changed.

## Working on it

```sh
sh tools/install-tools.sh     # the toolchain rokit.toml pins, into .tools/bin (Linux x86_64); elsewhere: rokit install
. tools/env.sh                # put it on PATH
sh tools/fetch-upstream.sh    # the pinned Mindustry and Arc sources, into upstream/ (never committed)
lune run tests/run            # every test; `lune run tests/run Purity` runs the specs whose names contain Purity
stylua src roblox tests tools # format
selene src tests tools        # lint everything but the Roblox layer (`cd roblox && selene .` for that)
lune run tools/tracker check  # the port tracker (needs upstream/)
rojo build demo.project.json -o build/RodustryDemo.rbxl
```

[CLAUDE.md](CLAUDE.md) has the rules every change follows. [NOTICE](NOTICE) has the credits.
