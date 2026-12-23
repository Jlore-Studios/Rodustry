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

3. **`lane/ai-03-paths`: `ControlPathfinder`.** `CommandAI` calls the real one, held to Java by the same cases. It has no
   pull request of its own: slice 4 is stacked on it and contains it.

4. **`lane/ai-04-input`: `InputHandler`'s remote methods.** Every `@Remote` method, `createItemTransfer`, and the
   chunked orders, called through `gen/Call`. That settles the last four AI types: `CargoAI`, `CommandAI`, `MinerAI` and
   `PrebuildAI`. `QueryEachable` is `lane/liquids-04-drawing`'s, copied, and waits for slice 5's tests.
   - Proof: the 458 cases of slice 1 now run the real methods, and `ai-remotes.json` has 80 cases more: 4,800 calls to
     all 38 methods, on units, buildings and players in every state, with nulls, orders to cancel and pickups at the
     edge of reach. Events, effects, items, liquids, orders, formations and draws are held to Java's to the bit.
   - `InputHandler.spec` has what a hosted game refuses, in upstream's words. What `netServer.admins` would decide
     errors "not yet ported".

## Decisions

- **`unit.controller` is a field**, as the entities lane's `UnitComp` has it, and `setController` its setter.
  `player.unit(unit)` is `player:setUnit(unit)`.
- **`Call` only runs the method.** Nothing is sent. In a game that isn't hosted that is all upstream's does.
- **Names that clash with a method** (CLAUDE.md, rule 3): the fields are `targetField`, `fallbackField`, `commandField` and
  `commandQueueField`. A controller's `unit(Unit)` is `setUnit(unit)`.
- **`instanceof` an entity interface** is `EntityProcess.is(x, "VelComp")`.
- **The spec's types get four things from Java's vectors** that `UnitType.init` reads off the entity class, which isn't
  ported: `allowLegStep` and its kin, `flowfieldPathType`, `pathCostId` and the payload commands.
- **A case in `VectorsAi.java` is one stream of draws.** The spec makes the same draws in the same order. To find where
  the two part, set `STEP` to 1 in a copy of the Java file: the log then keeps every row.
- **What a remote case can't ask for**, since upstream throws or never ends on it: `pickedBuildPayload` with no unit (its
  sound needs a place), and units that carry each other in a ring.
- **`texts()` runs last in `VectorsAi`.** It makes a `UnitCommand`, which joins the content that other cases draw from.

## Next

The coordinator gave this lane all of `mindustry/input` but `Placement` and `PlaceMode`, which ui ported.

5. `InputHandler`'s placement, plans and config code, held to Java, with `QueryEachable`. `Binding` is ui's, on
   `lane/ui-05-editor-dialogs`: take that file.
6. `DesktopInput` and `MobileInput`, as far as they can be tested without a screen.
7. The generated `Icon`, built like `Iconc`, once arc's `TextureRegionDrawable` lands. It settles `UnitCommand.getIcon`
   and `UnitStance.getIcon`.

## Needs

- **units:** `UnitType.getUnitStances` and `allowStance` in main (they are on `lane/units-05-unittype`). The spec stands in
  for them: drop its two once they land.
- **a net lane:** `Administration.allowAction`, for every request a hosted game's players make.
- **arc:** `TextureRegionDrawable`, for `Icon`.
- **pathfinding:** `Vars.init` making `Vars.pathfinder`, `Vars.controlPath`, `Vars.spawner` and `Vars.indexer`.
- **entities, units:** a real unit from `UnitType.create`, and what `UnitType.init` reads off its class.
- **world, distribution, payloads, defense:** `ConstructBlock.ConstructBuild`, `CoreBlock.CoreBuild`,
  `UnitCargoUnloadPoint`'s building and `BaseTurret.BaseTurretBuild`, by those names. `Tile.solid` and `getLinkedTilesAs`
  with a building or a block bigger than a tile.
- **game:** `Teams.updateTeamStats`.

## Open problems

- `FlyingAI` reads the end of `targetFlags` as Java's trailing null. A content pack whose list has no null can't say so
  (for the mod lane).
