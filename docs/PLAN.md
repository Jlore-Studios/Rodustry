# Rodustry's plan: Part 1, the port

This is the plan the port follows, milestone by milestone: the ground rules, then M0 to M17 in order. It is Part 1
of Rodustry's build. Part 2 (a private game that uses this repository's public API only) and Part 3 (running it in
Roblox Studio and publishing) happen elsewhere. CLAUDE.md restates the rules as working instructions; where the two
disagree, fix whichever is wrong in the same change.

Rodustry's job here: translate ALL of Mindustry's game logic (Serpulo and Erekir: every block, unit, AI, game mode,
the campaign, logic processors, the map editor's tools) from Java to Luau. The core is pure Luau that runs and is
tested outside Roblox, under Lune on GitHub's public runners. On top of it goes the Roblox layer (server runner,
networking, a 2D top-down renderer, the UI), which is type-checked and built into a demo place here but run only in
Roblox Studio.

```text
GROUND RULES

1. License. The repo is GPL-3.0: the full license text in LICENSE. README says Rodustry is derived from Mindustry by Anuke and contributors (link github.com/Anuken/Mindustry), is not affiliated with or endorsed by them, and where to report issues. NOTICE credits Mindustry and Arc. Every file derived from upstream starts with:
   -- Rodustry: derived from Mindustry <upstream path> at <tag> (GPL-3.0, Anuke and contributors).
   -- Translated to Luau by Jlore Studios, <YYYY-MM-DD>. Changes: <one line>.
   Every original file starts with: -- Rodustry: original file (GPL-3.0).
   A test fails on any .luau file under src/ or roblox/ without one of these headers.

2. Pin upstream. Port the latest stable Mindustry release tag (find it with git ls-remote --tags, or on the releases page). Pin the Arc commit that tag builds with (Mindustry's gradle.properties or build.gradle names it). Record both, with commit hashes, in UPSTREAM.md. tools/fetch-upstream.sh clones both into upstream/, which is gitignored. Never commit upstream source.

3. Layout.
   src/core/     pure Luau: the simulation, content, IO, campaign, logic processors, modes
   src/view/     pure Luau: the presentation model (what to draw and play each frame)
   src/net/      pure Luau: intents, validation, snapshot codec
   src/api/      the public API (M15): the only module outside code may require
   roblox/       the Roblox layer: server runner, remotes, renderer, input, UI
   data/upstream/ content dumped from Java by tools/extract (generated, committed, GPL)
   parity/       scenarios and tolerances for the Java-vs-Luau parity harness
   tools/        inventory, extract, parity, sprites, bench, fetch-upstream
   tests/        Lune specs (*.spec.luau) and the runner
   port/status.json, PORT_STATUS.md   the tracker (M2)

4. Purity. src/core, src/view, src/net and src/api never touch Roblox or the clock: no game, workspace, script, Instance, task, tick, time, os.time, os.clock, DateTime, wait, math.random, Random, or any Roblox service. Randomness goes only through the ported Rand (M3), seeded from world state. A scan test and selene's std config enforce this. Determinism: the same seed and the same intents give the same state hash, and a test proves it.

5. Translate, don't redesign. Keep upstream's names and structure wherever Luau allows, so a reader can diff a module against its Java file. One Luau module per Java class where practical. Watch Java semantics:
   - Java's float is 32-bit and Luau's number is a 64-bit double. Arc's math (Mathf, Angles, Vec2 and their kin) rounds every float step to float32 (a buffer write and read), so its specs can hold it to Java bit for bit, and whatever runs on it starts from Java's numbers. Elsewhere, expect tiny drift: parity compares with tolerances (M2), and code rounds to float32 only where a test proves parity needs it.
   - Java integer / and % truncate toward zero. Lua's // and % floor, so they differ on negatives. Use the idiv and imod helpers (M3) wherever a value can be negative.
   - Java int wraps at 32 bits. Use the int32 helpers for hashes and packed positions (Point2.pack and the like).
   - Arrays are 0-based in Java and 1-based in Luau. Keep upstream's 0-based indices in data that is saved, sent or packed, and convert at the edges.
   - Iteration order: where upstream's behavior depends on the order of a map or set, reproduce that order. Never let behavior depend on pairs() order.
   --!strict in every file. --!native on hot modules, after a benchmark shows it helps. No per-tick table allocation in hot loops: use buffers for tile and entity arrays. The core takes no third-party dependencies. Every rules number traces either to upstream content (data/upstream) or to a named constant in a config module.

6. Toolchain (rokit.toml). Start from the versions Jlore Studios already uses (rojo 7.7.1, lune 0.10.5, stylua 2.6.0, selene 0.32.0), plus luau-lsp (type checking) and darklua (converting string requires for Roblox, if Roblox doesn't take them natively: check). Write requires as relative strings so one file runs under both Lune and Roblox.

7. CI (.github/workflows/ci.yml, ubuntu-latest, each job under 15 minutes, with rokit and Gradle caches):
   format   stylua --check
   lint     selene
   types    luau-lsp analyze: the pure dirs without Roblox definitions, roblox/ with them
   test     lune run tests (unit specs, ported upstream tests, determinism, purity, headers)
   tracker  port/status.json against upstream's file list (M2)
   content  Luau content after init equals the Java dump (M4)
   parity   build upstream with Gradle, run the scenarios in Java and in Luau, compare
   build    rojo build the demo place, uploaded as a workflow artifact
   bench    ms per tick on fixed scenarios. Fails on more than 2x regression from the committed baseline.

8. Working rules.
   - One milestone, or one slice of one, per pull request from your session branch to main. Merge only when every check is green. Never skip, weaken or delete a test to get green. Turn on auto-merge once it is ready.
   - Commit each step as it goes green. Push at checkpoints: a cloud container's unpushed work dies with it.
   - HANDOFF.md, short and current: what's done, what's next, open problems, the required check names. Update it before the session ends and whenever the usage limit is near (finish the step, push, update, stop).
   - Write a CLAUDE.md that restates these rules for later sessions.
   - Ask the person only for: a license question M1 can't settle, a blocked network host, repo settings, or a Hex PvP or Tower Defense design choice the rules below don't make.

MILESTONES (in order; each is done when its "done when" is green in CI)

M0 Bootstrap. LICENSE, README, NOTICE, UPSTREAM.md, CLAUDE.md, HANDOFF.md, rokit.toml, .gitignore, tools/fetch-upstream.sh. The test runner, tests/run.luau: discovers *.spec.luau, gives describe/it/expect, filters by name, exits non-zero on failure. The purity and header scans. ci.yml with every job (parity, content and bench may be stubs that pass until M2 to M4). A demo.project.json that builds an empty place.
   Done when: every job is green.

M1 License audit. Read upstream's LICENSE, README and CONTRIBUTING, and check every asset folder (core/assets, core/assets-raw: sprites, sounds, music, fonts, maps, bundles) for separate terms. Do the same for Arc. Write LICENSES.md: each folder, its terms, the quote and file that say so.
   - If the sprites and sounds are GPL-3.0 or compatible, M14 uses them.
   - If not, or if it's unclear, M14 uses generated placeholders, and LICENSES.md says they must be redrawn.
   - Fonts and music often carry their own licenses. List them separately.
   Done when: LICENSES.md covers every folder. Stop and ask if a term is ambiguous.

M2 Tracker, extractor, parity harness.
   - tools/inventory lists every .java file under upstream core/src/mindustry, plus the Arc classes the logic uses, into port/status.json: {file, package, status: todo|partial|ported|tested|replaced|skip, luau, reason}. (Built as tools/tracker. It also lists upstream's own tests, Mindustry's tests/src/test/java and Arc's arc-core/test, since every milestone ports them. partial marks a file translated in part, which a milestone may need before the one that finishes it. A partial port errors on what it lacks rather than diverging.)
   - skip is allowed only for: gl-rendering (shaders, batches, framebuffers: replaced by src/view and the Roblox renderer), platform (launchers, Steam, Discord, the updater, crash reporting), net-transport (sockets, wire packets: replaced by Roblox remotes; the sync logic itself is ported), mod-scripting (JS and Java mods: Rodustry allows data-only mods), audio-backend.
   - UI dialogs are "replaced", pointing to the roblox/ module that gives the player the same function.
   - PORT_STATUS.md is generated from status.json: counts by package and status.
   - tools/extract is a Java test class copied into upstream's own tests module at CI time, so it reuses Mindustry's headless test setup. It dumps every content entry (items, liquids, status effects, blocks, unit types, bullets, weathers, planets, sector presets, tech trees) to JSON twice: as constructed, and after init(). It records each entry's Java class and flags anonymous classes, whose overridden methods must be ported by hand. Commit the output under data/upstream/ with the tag it came from.
   - tools/parity uses the same trick. A scenario file (parity/scenarios/*.json) gives a map (or a generated one), blocks with rotation and config, units, rules, a tick count and a sample interval. It runs in real Mindustry, headless, and writes digests: core items, each building's items, liquids and power, unit positions and health, entity counts, the wave number. The Luau side runs the same scenario. parity/tolerances.json sets the per-metric tolerance: counts exact unless a scenario says otherwise, positions and amounts within tolerance.
   - From here on, every milestone ports the upstream JUnit tests for its area (upstream tests/) as Luau specs named after the Java test, and adds parity scenarios.
   Done when: tracker green with everything todo, extractor output committed, and one trivial scenario (empty map, the wave countdown for 600 ticks) passing parity.

M3 Foundations. Math (Mathf, Angles, Vec2, Rect, Geometry, Interp, Point2 packing, Simplex and Ridged noise). Rand: an exact port of arc.math.Rand (xorshift128+, 64-bit) on two 32-bit halves, specced against sequences dumped from Java. Java-semantics helpers (idiv, imod, int32, float32 rounding, bit ops). Collections where order matters (Seq, ordered maps, IntSeq, a binary heap). The Events bus. Time (ticks, delta). Reads and Writes over buffer (big-endian, like Java's data streams). zlib inflate and deflate in Luau, for maps, saves and schematics.
   Done when: Rand matches Java's vectors, and zlib round-trips files Java wrote.

M4 Content and world. Content types and the loader, all content from data/upstream plus a ported init(). World: Tile, Tiles (buffer-backed), floors, ores, walls, teams and team data, the Building base, ConstructBlock, build plans, map loading. MapIO, SaveIO and every SaveVersion upstream reads, plus writing the current version.
   Done when: content parity is 100% (every entry after Luau init equals Java's post-init dump), every built-in map under upstream core/assets/maps loads, and save then load round-trips identically.

M5 Distribution. Every item transport block on both planets: conveyors (all tiers, armored, plastanium), ducts, junctions, routers, sorters, overflow and underflow gates, bridges, phase conveyors, mass drivers, unloaders, stack conveyors, and the rest the tracker lists.
M6 Production. Drills (including burst and beam drills), crafters and separators, pumps and all liquid blocks, heat (Erekir), attributes, cultivators, everything that makes or moves liquids.
M7 Power. Power graphs, nodes (including Erekir beam nodes), batteries, diodes, every generator including reactors and their failure behavior, and consumers. Port upstream's power tests.
M8 Combat. Bullet types (all), damage, collision and quadtrees, status effects, every turret, walls, menders, overdrive projectors, force projectors, shields, fog and radar.
M9 Units. Unit types. Mindustry generates its entity classes from @Component classes with an annotation processor: build upstream with Gradle and read the generated sources as reference, then port the components into a composition model. Also: weapons, abilities, every AI type, the flow-field Pathfinder and the ControlPathfinder, RTS commands, factories, reconstructors, payload blocks, and player-controlled core units (building, mining, boosting).
M10 Game loop and rules. Logic, every Rules field, waves and DefaultWaves, spawners, game over and team elimination, fog of war, weather, sector damage, MapObjectives, world processors.
M11 Logic processors. The mlog assembler and executor (every instruction), processors, memory cells and banks, displays (draw commands go to the view model), switches and message blocks, with upstream's per-tick instruction limits. mlog reaches game state only, never Luau.
M12 Campaign. Serpulo and Erekir, their planet generators, sectors and presets, universe time, research and the tech trees, launching and loadouts, capture, invasions, Erekir's objectives.
M13 Modes. Survival, attack, PvP, sandbox, and the editor's tools as logic. Plus Rodustry's two presets (every number a named config value):
   Hex PvP. A hex grid of territories, each with a core, generated per round. A joining player spawns into a random free hex as their own team with a random team color, or spectates if none is free. Destroying a hex's core captures it for the attacker. The round ends on a timer (start: 45 minutes) or when one player is left. Placement: players still alive rank by hexes held (ties share a place), then eliminated players by how late they fell. Leaving counts as elimination at that moment. Serpulo content. Emits a round-result event with the placements.
   Tower Defense. Enemy waves spawn at the start of a fixed path and walk it to the shared core. They never target buildings or players. Path tiles can't be built on. All players are one team sharing the core's resources. Units that reach the core damage it. The round ends when the core falls, scoring waves cleared, then the next map in the rotation. Only a block's builder, or a passed vote, may deconstruct it. Build and deconstruct rate limits. Serpulo content. Emits a round-result event.
M14 Presentation model (src/view). A per-frame draw list from the ported draw() logic: sprite id, position, rotation, scale, tint, layer, with effects (Fx) and sounds as events. Testable without Roblox. tools/sprites builds the sprite manifest (id, source file, size) from upstream's sprites if M1 allows, else generated placeholders.
M15 Public API (src/api, documented in docs/API.md). Create, load and save a world. Step it. Apply player intents (validated, rejected with a reason). Per-player snapshots: a buffer codec with deltas, respecting fog. Events: round result (placements, hexes held, wave reached), player joined and left. An appearance hook: a skin id and a name-style id per unit, building and player, which the renderer reads. A content filter per world (which planets' content it allows). Rule presets (Hex PvP, Tower Defense, the standard modes). The schematic codec. Tables the API returns are frozen in tests, so outside code can't mutate core state.
   Done when: intent validation, snapshot round-trip and determinism specs pass.
M16 Roblox layer (roblox/).
   - Server runner: a fixed 60 Hz step on Heartbeat, with a cap on catch-up.
   - Remotes: RemoteEvent for intents, UnreliableRemoteEvent for snapshots.
   - Client: a top-down camera and a 2D renderer behind a backend interface. Start with flat world-space parts showing sprite images for buildings, the floor baked per chunk, and units and bullets moved with workspace:BulkMoveTo. Part 3 benchmarks it and may swap the backend.
   - Input to intents.
   - UI giving the functions of upstream's UI: build menu, schematics, research tree, core database, minimap, chat, player list, settings, the campaign map, launch and loadout, the editor, logic processor editing, pause and game over screens. Keep pure view-models apart from the Instance code.
   - All player-written text shown to others (chat, message blocks, processor prints, map and blueprint names) passes through a text-filter hook that defaults to TextService.
   - Content packs (models, images, sounds) replicate per player on demand through the content filter, so a private layer can hold a planet back.
   - demo.project.json builds a playable demo place.
   Done when: type-checked with Roblox definitions and built by CI. Not run here.
M17 Performance. Bench scenarios: a large Serpulo map with thousands of buildings and hundreds of units, a 16-player hex round, a full tower defense wave. Report ms per tick, commit a baseline, and add --!native where it helps.

PART 1 IS DONE WHEN: port/status.json has no todo; every ported upstream test, the content parity and every parity scenario pass, with at least one scenario per block class and per AI type; determinism holds; the demo place builds; docs/API.md is complete. Then tag the release v0.1.0 with notes and state in HANDOFF.md that Part 1 is complete.
```
