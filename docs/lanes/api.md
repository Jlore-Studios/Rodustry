# Lane: api

See [LANES.md](../LANES.md).

## For the other lanes

`parity/README.md` says how to write a scenario and what "pending" means. When your slice makes a pending scenario
agree with Java, run `lune run tools/parity settle` and commit what it changes.

## Done

1. `lane/api-01-parity-worlds`: the parity harness runs whole worlds.
   - Java (`tools/parity/ParityRun.java`): maps, blocks with configs and contents, units with orders, timed actions,
     digests of every building, unit, bullet, fire, puddle and weather, and probes of any field or method by reflection.
   - Java is deterministic there: Arc's Time gets a clock that counts frames (`RODUSTRY_OVERLAY` in
     `tools/upstream-test.sh`), upstream's threads run between frames, `Mathf.rand` is seeded, the pools start empty.
     The digests are the same in a second run and in reverse order.
   - The port (`tools/parity/lib.luau`, `digest.luau`): the same steps, by upstream's names. `src/api/Host.luau` is one
     frame of the dedicated server's loop, for the harness and for the API's worlds.
   - Pending scenarios, `settle`, and `run.sh <name>`. Ten scenarios, one passing (`wave-countdown`).
   - `Time.nanos()` and `millis()` count frames, so classes that read them port as they are.

## Next

1. Scenarios, one per block class and AI type, family by family, with a check that lists the classes none covers.
2. The API: worlds, intents, snapshots, events, content filter, presets, appearance, schematics (docs/API.md).
3. `bench/`: the runner and its scenarios, once worlds run.

## Needs

- `world`: `Vars.world` made by `Vars.init()`, `World.beginMapLoad` and `endMapLoad`, `Tile.setFloor`, `setOverlay`,
  `setBlock` and `remove`. Then `needsWorld` in `tools/parity/lib.luau` goes.
- `entities`: a way to set `EntityGroup`'s last id back to 0, as ParityRun does. The harness then clears the groups and
  their pools between scenarios (`lib.run` marks the place). `Vars.asyncCore` with `begin()` and `end_()`.
- `pathfinding`: `Vars.pathfinder` and `Vars.controlPath`, whose `run()` is one turn of the Java thread's loop, no
  thread and no sleep. `ControlPathfinder.run`'s `lastInvalidCheck` becomes a field. `game`: the same for
  `Vars.fogControl`: `run()` is `updateStatic()` and `updateDynamic()` where they have events.
- `arc`: `Core.app.post()`, whose tasks `Host.frame` should run first in a frame.

## Open problems

- `EnemyCoreField` seeds a `Rand` with an identity hash when `randomWaveAI` is on and waves are off, so no scenario may
  combine the two.
