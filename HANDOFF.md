# Handoff

Where the port stands on 2026-12-23. Every session reads this first. The coordinator keeps it current; a lane writes in
`docs/lanes/` ([docs/LANES.md](docs/LANES.md)).

## Done

- **Every upstream file in scope is settled**: 1,264 of 1,264 (`PORT_STATUS.md`), since #322.
- M0 to M14: the port, held to Java by vectors (`data/upstream/vectors/`), the content dump, upstream's own tests and 171
  parity scenarios, with at least one for each block class and each AI type (`tests/Parity.spec.luau`).
- M15, the public API: worlds, rounds of Hex PvP and Tower Defense, intents, snapshots with deltas, maps, saves, content
  packs and schematics (`docs/API.md`). What it lacks is under "To come" there.
- M16, the Roblox layer: the demo place's server and client. It was played in Roblox Studio on 2026-12-23, from inside its
  client: joining, building, waves, the campaign on both planets, custom games, the map editor, schematics, saves, a
  round of Tower Defense, Hex PvP alone, and building by touch at a phone's size.
- M17: the bench (`bench/README.md`), native code where it helps, and its check in CI.

## Next

1. The logic editor isn't drawn. `LogicDialog`, `LCanvas` and `GlobalVarsDialog` were ported before `arc.scene` was, as
   what an editor holds, and nothing shows that yet (lane `ui`).
2. `docs/API.md`'s "To come": a team's plans and a server's menus (lane `bullets`).
3. What playing the demo found: thin seams between a planet's sectors (lane `view`), and a phone's notch (lane `world`).
4. Not played yet: attack, sandbox and PvP on the server, several real players at once, and a real phone. Nobody has
   watched the demo place on a screen.
5. The old open problems (`docs/HISTORY.md`, at its end), each checked and settled or brought here (lane `arc`).
6. Then Part 1 is done (docs/PLAN.md), and a person decides about its tag.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `test-2`, `build`, `tracker`,
`content`, `content-again`, `parity` and `bench`.

## For the person

- The `v0.1.0` tag was made on 50a1b53 while 944 files were still to do. Decide whether it stays as a pre-release, or moves
  once Part 1 is done.
- Sounds and music: their terms are unclear ([LICENSES.md](LICENSES.md)), so the port has none. Ask Anuke, or decide to
  replace them.
- The sprites have to be uploaded to Roblox before the demo place shows any (`tools/upload`).
- Drawings on logic displays and canvases can't pass a text filter: a published game allows them or not.

## Open problems

- `Simplex.spec`'s `rawTiled` is off by 1 ulp on ARM Macs and on Windows, whose math library isn't Linux's. On Windows,
  `Integer.spec` and `JsonValue.spec` each fail one test over the text of an error. CI, on Linux, passes them all.
- A frame's work that runs for ten seconds without a pause is stopped by Roblox. Long loads call `Threads.rest()`.
- A client has 80 MB for all the images and meshes it can edit, together.
