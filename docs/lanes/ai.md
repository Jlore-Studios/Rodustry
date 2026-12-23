# Lane: ai

See [LANES.md](../LANES.md). Java's vectors for this lane come from `tools/extract/VectorsAi.java`, into
`data/upstream/vectors/ai-*.json`.

## Done

1. **`lane/ai-01-controllers`: every controller.** `AIController`, the 17 AI types and `RtsAI`, whole. `UnitCommand` gives
   each command its AI. What calls `Call` stays partial until it lands.
   - Proof: `ControllerVectors.spec`. 418 controllers, of every type but `NoAI`, on unit types, weapons and rules drawn at
     random, run for 90 ticks on a small map whose units and buildings change each tick. 40 `RtsAI` teams give orders the
     same way. Every call on the unit, every field and every draw from `Mathf.rand` is held to Java's to the bit.
     Java's run drives upstream's own `Call`; the spec stands in for it.
   - `Controllers.spec` has what no drawn case reaches: the defaults, `NoAI`, `CommandAI.afterRead`, a type with no
     commands, and `RtsAI`'s core units. Every branch runs but `RtsAI.handleSquad`'s empty squad, which its caller never
     gives.
   - 34 of 39 random mutants failed the spec at first. One survivor was a real gap (`BuilderAI` dropping a plan another
     player breaks), now covered. The other four move a comparison's exact edge, which random floats don't land on.

2. **`lane/ai-02-units`, on slice 1 and `lane/bullets-02-damage`: the real `Units` and `Predict`.** The cases' units are in
   a real `Groups.unit` and really move, so predictions lead them. `UnitCommand` and `UnitStance` give their text and
   their icon's character. All but `CargoAI`, `CommandAI`, `MinerAI` and `PrebuildAI` are tested now.
   - Proof: the same 458 cases, and `ai-text.json` for the text. 20 of 21 new mutants failed; the last one showed that no
     test filled `CommandAI`'s queue, and `Controllers.spec` does now.

3. **`lane/ai-03-paths`, on slice 2 and `lane/pathfinding-03-control`: in progress, no pull request yet.** `CommandAI` calls
   the real `ControlPathfinder`, held to Java by the same cases. It waits for `Call` (Next), to save a CI run. The tracker
   check fails there until the pathfinding lane sets its entries for `ControlPathfinder` and `UnitGroup`: merge its next
   push first.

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

3. Wire `Call` when it has the six methods below, and drop the spec's own. That settles the last four AI types: `CargoAI`,
   `CommandAI`, `MinerAI` and `PrebuildAI`. Then open slice 3's pull request.
4. `UnitCommand.getIcon` and `UnitStance.getIcon`, when something gives the generated `Icon`'s drawables.

## Needs

- **ui:** `InputHandler`'s remote methods, which no branch has: `transferItemTo`, `takeItems`, `pickedUnitPayload`,
  `pickedBuildPayload`, `payloadDropped` and `unitEnteredPayload`. `gen/Call` itself is on
  `lane/world-02-building-behavior` (and another on `lane/entities-03-unitcomp`): one of the two has to win.
- **ui or view:** the generated `Icon`.
- **pathfinding:** `Vars.init` making `Vars.pathfinder`, `Vars.controlPath`, `Vars.spawner` and `Vars.indexer`.
- **entities, units:** a real unit from `UnitType.create`, and what `UnitType.init` reads off its class.
- **world, distribution, payloads, defense:** `ConstructBlock.ConstructBuild`, `CoreBlock.CoreBuild`,
  `UnitCargoUnloadPoint`'s building and `BaseTurret.BaseTurretBuild`, by those names. `Tile.solid` and `getLinkedTilesAs`
  with a building or a block bigger than a tile.
- **game:** `Teams.updateTeamStats`.

## Open problems

- `FlyingAI` reads the end of `targetFlags` as Java's trailing null. A content pack whose list has no null can't say so
  (for the mod lane).
- `tests/core/entities/abilities/Abilities.spec.luau` (units) leaves `Vars.world` set. The whole suite passes, but
  `Edges.spec` fails if it runs right after, as in a sharded run.
