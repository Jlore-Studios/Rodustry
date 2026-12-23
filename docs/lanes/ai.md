# Lane: ai

See [LANES.md](../LANES.md). Java's vectors for this lane come from `tools/extract/VectorsAi.java`, into
`data/upstream/vectors/ai-*.json`.

## Done

1. **`lane/ai-01-controllers`: every controller.** `AIController`, the 17 AI types and `RtsAI`, whole. `UnitCommand` gives
   each command its AI. Those that call `Units`, `Predict`, `ControlPathfinder` or `Call` stay partial until those land.
   - Proof: `ControllerVectors.spec`. 418 controllers, of every type but `NoAI`, on unit types, weapons and rules drawn at
     random, run for 90 ticks on a small map whose units and buildings change each tick. 40 `RtsAI` teams give orders the
     same way. Every call on the unit, every field and every draw from `Mathf.rand` is held to Java's to the bit.
     Java's run drives upstream's own `Units`, `Predict` and `Call`; the spec stands in for them.
   - `Controllers.spec` has what no drawn case reaches: the defaults, `NoAI`, `CommandAI.afterRead`, a type with no
     commands, and `RtsAI`'s core units. Every branch runs but `RtsAI.handleSquad`'s empty squad, which its caller never
     gives.
   - 34 of 39 random mutants failed the spec at first. One survivor was a real gap (`BuilderAI` dropping a plan another
     player breaks), now covered. The other four move a comparison's exact edge, which random floats don't land on.

## Decisions

- **What other lanes haven't ported** is called through `src/core/ai/Pending.luau`: `module(name)` errors "not yet ported"
  for every member, and a spec can `provide` one. When a lane lands one, require it where the stand-in was, take its name
  off the list there, and drop its stand-in from `ControllerVectors.spec`. The file goes when the list is empty.
- **Names that clash with a method** (CLAUDE.md, rule 3): the fields are `targetField`, `fallbackField`, `commandField` and
  `commandQueueField`. A controller's `unit(Unit)` is `setUnit(unit)`.
- **`instanceof` an entity interface** is `EntityProcess.is(x, "VelComp")`.
- **The spec's types get four things from Java's vectors** that `UnitType.init` reads off the entity class, which isn't
  ported: `allowLegStep` and its kin, `flowfieldPathType`, `pathCostId` and the payload commands.
- **A case in `VectorsAi.java` is one stream of draws.** The spec makes the same draws in the same order. To find where
  the two part, set `STEP` to 1 in a copy of the Java file: the log then keeps every row.

## Next

2. Wire what lands: `Units` and `Predict` (`lane/bullets-02-damage` has them), then `ControlPathfinder` and `Call`.
3. `UnitCommand`'s and `UnitStance`'s text and icons, once the bundle and `Iconc` serve them.

## Needs

- **bullets:** `Units` and `Predict` on main.
- **pathfinding:** `ControlPathfinder`, and `Vars.pathfinder`, `Vars.controlPath`, `Vars.spawner` and `Vars.indexer`.
- **Nobody has claimed it yet:** `mindustry.gen.Call`, running `InputHandler`'s remote methods in a local game
  (`transferItemTo`, `takeItems`, `pickedUnitPayload`, `pickedBuildPayload`, `payloadDropped`, `unitEnteredPayload`).
- **entities, units:** a real unit from `UnitType.create`, and what `UnitType.init` reads off its class.
- **world, distribution, payloads, defense:** `ConstructBlock.ConstructBuild`, `CoreBlock.CoreBuild`,
  `UnitCargoUnloadPoint`'s building and `BaseTurret.BaseTurretBuild`, by those names. `Tile.solid` and `getLinkedTilesAs`
  with a building or a block bigger than a tile.
- **game:** `Teams.updateTeamStats` and `TeamData.tree`.

## Open problems

- `FlyingAI` reads the end of `targetFlags` as Java's trailing null. A content pack whose list has no null can't say so
  (for the mod lane).
- `tests/core/entities/abilities/Abilities.spec.luau` (units) leaves `Vars.world` set. The whole suite passes, but
  `Edges.spec` fails if it runs right after, as in a sharded run.
