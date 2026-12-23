# Lane: api

See [LANES.md](../LANES.md).

## For the other lanes

`parity/README.md` says how to write a scenario and what "pending" means. When your slice makes a pending scenario
agree with Java, run `lune run tools/parity settle` and commit what it changes.

CI splits the specs over four processes, and the split moves as specs are added, so a spec may run after any other.
- `tests/run.luau` fails a spec that leaves a field of `Vars` or `Core`, a listener of `Events` or the length of a frame
  (`Time.delta`, `Time.setDeltaProvider`) changed. It names the field, or the line that added the listener, and the test, and undoes the change for the specs after it.
- `tests/keep.luau` is the cure: `return keep({ Vars, Core }, { ... })` puts the modules' fields back after each test and
  drops its listeners. `keep({}, ...)` does the listeners and the frame alone, which is what a spec that calls `World.new()` needs.
- What may stay (`tests/globals.luau`): the fields `Vars.init()` makes and the listeners it adds, and the listeners a
  module adds as it loads. So never call `Events.clear()` in a spec.
- A helper that keeps the content for several specs asks `tests/latest.luau` whether it is still the one in `Blocks`.
- The runner doesn't see other statics, so a spec that changes one puts it back itself. Ones that have bitten:
  `TechTree.all`, `PowerNode.maxRange`, `LogicDisplay.displays` (clear `Groups` first), an effect's `clip`.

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

2. `lane/api-02-scenarios`: scenarios for distribution, sandbox, storage, production, heat, liquids and power.
   - `lune run tools/parity coverage` lists the block classes and AI types without one. A block that never changes, or
     that no probe names, doesn't count.
   - `sh tools/parity/steady.sh` checks that Java's digests don't depend on the order of the run or on identity hashes.

3. `lane/api-03-scenarios-units`: scenarios for defense, turrets, payloads, units, campaign, logic and the AI types.
   - Every block class and AI type has one, and `tests/Parity.spec.luau` holds that. The exceptions, with reasons, are
     `coverage.EXEMPT`.
   - A run starts with `Lightning.lastSeed` at 0 and `GlobalVars.rand` seeded, on both sides. It leaves `Vars.world` as
     it found it.
   - A name Mindustry doesn't know (a command, a stance, an item) is an error in Java too, not a null.
   - `Host.frame` no longer runs the pathfinders: they make their pass inside the update (`PathClock`).

4. `lane/api-04-spec-isolation`: each spec puts back what it changes. All specs pass alone and in shuffled orders.
   What stays behind on purpose: the fields `Vars.init()` makes, which a spec that needs them makes again, and the
   clocks (`Time.time`, `Time.globalTime`, `PathClock.ticks`), which only grow.

5. `lane/api-05-spec-guard`: the runner holds every spec to that, by name.
   It watches `Vars`, `Core`, listeners, a frame's length, the entities in `Groups`, and the statics in `STATICS`
   (`tests/globals.luau`): when another module's static leaks from one spec into another, add it there.
   A spec that replaces a class (`BaseTurret.BaseTurretBuild`) must make the content first: a module that loads while
   it is replaced keeps the stand-in as its parent class.
   To look for what it can't see, run the specs in shuffled orders, each split over four processes. More than four at
   once run out of memory.
6. `lane/api-07-runner-memory`: `tests/run --jobs 4` splits the specs into 16 parts and runs four at a time. A process
   keeps the content its specs make until it ends, so four long ones reached 14.5 GB; these stay near 4 GB. Raise
   `PARTS_PER_JOB` in `tests/run.luau` when the suite outgrows that.

## Next

1. The API: worlds, intents, snapshots, events, content filter, presets, appearance, schematics (docs/API.md). First
   the host's application, which keeps the listeners and runs `Core.app`'s posted tasks at the start of a frame.
2. `bench/`: the runner and its scenarios, once worlds run.

## Needs

- `world`: `Vars.world` made by `Vars.init()`, `World.beginMapLoad` and `endMapLoad`, `Tile.setFloor`, `setOverlay`,
  `setBlock` and `remove`. Then `needsWorld` in `tools/parity/lib.luau` goes. `BuildingComp`'s `tmpTiles` and `Tile`'s
  `tileSet` as an `OrderedSet`: Java's order there is by identity hash, so arbitrary, and the harness gives Java
  insertion order (parity/README.md, "What a run holds still"). An `ObjectSet` would put `proximity` in another order.
- `entities`: a way to set `EntityGroup`'s last id back to 0, as ParityRun does. The harness then clears the groups and
  their pools between scenarios (`lib.run` marks the place). `Vars.asyncCore` with `begin()` and `end_()`.
- `pathfinding`: `Vars.pathfinder` and `Vars.controlPath` made by `Vars.init()`. Java's control pathfinder takes a turn
  every second frame, the other one every frame.
- `game`: `Vars.fogControl`, whose `run()` is `updateStatic()` and `updateDynamic()` where they have events, no threads.
- `bullets`: `Lightning.lastSeed` as a field of the module, for a run to reset.
- `logic`: `LogicBlock.compress(code, links)` as it is, and a processor that takes its buffer as a config.

## Open problems

- `EnemyCoreField` seeds a `Rand` with an identity hash when `randomWaveAI` is on and waves are off, so no scenario may
  combine the two.
