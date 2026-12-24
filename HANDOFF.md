# Handoff

Where the port stands on 2026-12-24. Every session reads this first. The coordinator keeps it current; a lane writes in
`docs/lanes/` ([docs/LANES.md](docs/LANES.md)).

**Part 1 is complete** by docs/PLAN.md's list, and released. The latest release is `v0.1.2`, on 55915577 (2026-12-24). `v0.1.1` came the
day before, and has two grave faults that v0.1.2 fixes. What shows that Part 1 is complete:

- No file is `todo` or `partial`: 1,105 tested, 34 ported (upstream's own tests, and interfaces and small classes), 39
  replaced and 86 skipped, each with its reason (`port/status.json`).
- CI passes: upstream's own tests, the port's specs, the content parity with nothing pending, and some 300 parity scenarios, with
  one or more for each block class, each AI type and each unit type's weapons. The worlds' hashes and the scenarios are the same on every run.
- The demo place builds, and `docs/API.md` has nothing "To come".
- What still says "not yet ported" in `src/` was read through on 2026-12-23. It guards corners of Java's library that nothing
  here uses (zip64 archives, some of a pattern's classes), or a class that isn't ported, of which there is none left. All 156
  calls of the net have code, and all 36 languages their names and numbers.

## Done

- **Every upstream file in scope is settled**: 1,264 of 1,264 (`PORT_STATUS.md`), since #322.
- M0 to M14: the port, held to Java by vectors (`data/upstream/vectors/`), the content dump, upstream's own tests and some 290
  parity scenarios, with at least one for each block class and each AI type (`tests/Parity.spec.luau`).
- M15, the public API: worlds, rounds of Hex PvP and Tower Defense, intents, snapshots with deltas, maps, saves, content
  packs and schematics (`docs/API.md`).
- M16, the Roblox layer: the demo place's server and client. It was played in Roblox Studio on 2026-12-23, from inside its
  client: joining, building, waves, the campaign on both planets, custom games, the map editor, schematics, saves, a
  round of Tower Defense, Hex PvP alone, a sandbox server with a processor and its logic editor, a round of attack on
  Glacier to its end, building by touch at a phone's size, and a server held up by 30 and 50 ms a Heartbeat, which kept its
  60 ticks a second.
- M17: the bench (`bench/README.md`), native code where it helps, and its check in CI.

## Next

1. **60 frames a second for a player**, the owner's goal. In Roblox Studio on a good laptop, viewport 911x416, on 2026-12-24 with
   what v0.1.2 has:

   | | frames a second | a frame, ms | our script, ms | 90 in 100 within |
   |---|---|---|---|---|
   | a small quiet world | 60 | 16.6 | 2.3 | 3.7 |
   | a fight of 121 units and 36 turrets, 55 units in view | 27.8 | 35.9 | 18.5 | 25.8 |
   | Serpulo 27 at the core | 25.6 | 39.2 | 29.0 | 40.7 |

   Of the fight's frame 8.2 ms are Studio's own with nothing on the screen, and 5.1 more are the standing world's parts. Six lanes work on
   it: `pace` (a game's frame in slices over several of Roblox's), `retained` (what is drawn is kept), `objects` (fewer Instances), `hud`
   (the interface), `horizon` (a client's buildings that nobody sees) and `clientunits` (a client's units and bullets).
   The first step, sprites as Decals (#495), took the same fight from 24.8 to 29.3 and 30.0 frames a second, measured in turns on a slower
   hour of the same laptop: 6 ms a frame.
2. **Friends around the game**, what a place on Roblox wants: `watch` (somebody watches a player without taking part) and `social` (an
   Invite button, friends in the list of players, the first level's texts on a small screen).
3. Several real players at once and a real phone are still to be tried. A few simulated players and Studio's simulated phones were.
4. What a game built on this port finds wrong in it is fixed here, with a test.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `test-2`, `test-3`, `build`,
`tracker`, `content`, `content-again`, `parity` and `bench`.

## For the person

- Tower Defense: may the path end at the core's edge, so that three of the core's sides are free to build at (`TowerConfig.coreSides`,
  off; `docs/lanes/modes.md` has rounds played with it)? In Hex PvP it is decided: a player's first core is open to attack from the start.
- Sounds and music: 15 of Mindustry's 16 tracks and one of its 205 sounds may be used by what is written down, 3 may never, and
  the terms of 202 files are unknown, so they stay out ([LICENSES.md](LICENSES.md), `data/sounds/terms.json`). Say whether you
  accept that, and ask Anuke about the rest, or use Rodustry's own (`tools/sounds/made`), which nobody has listened to yet.
- Who may kick, ban and skip waves on a server: `ServerStorage`'s attribute `RodustryAdmins` takes user ids, and names
  nobody until they are filled in.
- The sprites have to be uploaded to Roblox before the demo place shows any (`tools/upload`).
- Drawings on logic displays and canvases can't pass a text filter: a published game allows them or not.

## Open problems

- `Simplex.spec`'s `rawTiled` is off by 1 ulp on ARM Macs and on Windows, whose math library isn't Linux's. On Windows,
  `Integer.spec` and `JsonValue.spec` each fail one test over the text of an error. CI, on Linux, passes them all.
- A frame's work that runs for ten seconds without a pause is stopped by Roblox. Long loads call `Threads.rest()`.
- A client has 80 MB for all the images and meshes it can edit, together.
