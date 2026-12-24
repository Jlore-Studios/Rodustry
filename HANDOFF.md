# Handoff

Where the port stands on 2026-12-23. Every session reads this first. The coordinator keeps it current; a lane writes in
`docs/lanes/` ([docs/LANES.md](docs/LANES.md)).

**Part 1 is complete** by docs/PLAN.md's list, and released: `v0.1.0`, on 6707487. The tag had been on 50a1b53, an unfinished
commit, and was moved on 2026-12-23 at a person's word. What shows that it is complete:

- No file is `todo` or `partial`: 1,105 tested, 34 ported (upstream's own tests, and interfaces and small classes), 39
  replaced and 86 skipped, each with its reason (`port/status.json`).
- CI passes: 5,000 tests, upstream's own among them, the content parity with nothing pending, and 180 parity scenarios, with
  one or more for each block class and each AI type. The worlds' hashes and the scenarios are the same on every run.
- The demo place builds, and `docs/API.md` has nothing "To come".
- What still says "not yet ported" in `src/` was read through on 2026-12-23. It guards corners of Java's library that nothing
  here uses (zip64 archives, some of a pattern's classes), or a class that isn't ported, of which there is none left. All 156
  calls of the net have code, and all 36 languages their names and numbers.

## Done

- **Every upstream file in scope is settled**: 1,264 of 1,264 (`PORT_STATUS.md`), since #322.
- M0 to M14: the port, held to Java by vectors (`data/upstream/vectors/`), the content dump, upstream's own tests and 180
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

1. Several real players at once and a real phone are still to be tried, and nobody has watched the demo place on a screen.
   Two and three players were played with `tools/play`, in every mode; PvP with one in Studio only waits for another.
2. A place of one's own on this port (lane `host`): entry points under `roblox/` that another place's scripts can start, and
   hooks into the server. Today they start only as the demo place.
3. A campaign that a server hosts for several players (lane `campaign`). Today it runs on a player's own machine.
4. What a game built on this port finds wrong in it is fixed here, with a test.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `test-2`, `test-3`, `build`,
`tracker`, `content`, `content-again`, `parity` and `bench`.

## For the person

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
