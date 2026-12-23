# Lane: payloads

See [LANES.md](../LANES.md). Upstream's `world/blocks/payloads`, `units` and `campaign`.

## Done

- Slices 1 and 2, `lane/payloads-02-units` (one pull request, since slice 1's worlds need slice 2's blocks): every
  building of the three folders, with its saves. `tools/extract/VectorsPayloads.java` runs them in small headless
  worlds and records every building's bytes and fields, tick by tick, in `data/upstream/vectors/payloadblocks.json`,
  `unitblocks.json` and `campaignblocks.json`. `tests/payloadreplay.luau` runs the same worlds on the port's real
  `Building` and stops at the first difference. All seven payload worlds, both campaign worlds and the unload points
  match Java. The others wait (Needs), and `UnitBuildings.spec` names what each waits for.
- Slice 3, `lane/payloads-03-drawing` (contains slice 2 and `lane/view-04-drawers`): every `draw`, `drawPlace`,
  `drawPlanRegion`, `drawSelect` and `drawConfigure` of the lane's blocks, and the pods and repair beams. The Java
  harness's `Draws` records what upstream draws (`payloaddraws.json`, `unitdraws.json`, `campaigndraws.json`), and
  `tests/blockdraws.luau` replays it on the port's buildings. `PayloadRevisions.spec` reads every older save revision of
  the 41 blocks as Java does (`payloadrevisions.json`).
- Slice 4, `lane/payloads-04-parity` (contains slice 3 and `lane/power-03-meta`, for `Logic.updateEntities`): the parity
  scenarios that pass once those meet: `accelerator`, `landing-pad`, `launch-pads`, `payload-constructor` and 30 of other
  lanes'.
- Slice 5, `lane/payloads-05-stats` (contains slice 4, `lane/entities-04-unitcomp`, `lane/bullets-04-kinds`,
  `lane/defense-01-buildings` and `lane/liquids-03-bridges`): a repair turret's coolant stat, an accelerator's text when
  it's short of power, and units. The unit blocks' worlds run with real units (`tests/unitclasses.luau`'s stand-in
  mapping) and match Java: every field, unit, id and random number. `Payload.read` makes a unit. `payload-loaders` and
  `payload-mass-driver` are off "pending".

## Next

1. When `EntityIO` writes and reads units: empty `UNWRITTEN` in `UnitBuildings.spec` and take "waits for TypeIO" off
   `UnitSaves.spec`. Until then the bytes of a building that holds a unit aren't compared, only the rest of it.
2. When `ai` reads `unit.controller` as a field: drop `CONTROLLER` in `UnitBuildings.spec`. The assembler's world has
   passed to its end with that one line of `CommandAI` changed.
3. When `EntityMapping` lands: drop `unitclasses.install()` from `tests/payloadreplay.luau`, and settle the parity
   scenarios that wait for units (Needs).
4. What is left in the files that are `partial`, each named in its header, as its lane lands it (Needs).

## Needs

All 15 of the lane's parity scenarios have agreed with Java, in a trial that filled these gaps by hand. So nothing in
the lane's own blocks stands in their way:

- `entities`: `gen.EntityMapping` (all nine below), and `EntityIO`'s `read` and `write` of a unit.
  `payload-conveyors`, `payload-deconstructor` and `reconstructors` need nothing else.
- `ai` and `api`: `controller` is a field of a unit (UnitComp's header), and these still call it as a method, which
  errors on a real unit: `CommandAI`, `MinerAI`, `GroundAI`, `FlyingFollowAI`, `BoostAI`, `BuilderAI`, `RtsAI`,
  `AIController` and `ControllerVectors.spec`'s probe unit; `tools/parity/digest.luau`'s `ai` and `step` (a probe's
  `controller()`), and `lib.luau`. For `payload-exit`, `unit-*` and `repair-blocks`.
- `api`, `tools/parity`: ids from 0 in each scenario. `EntityGroup.checkNextId(2147483647)` does it: the counter starts
  over past the last int. A flying unit's wobble depends on its id. And a probe should try `rotationField` before
  `rotation`: a turret's own float hides the building's int, as in Java.
- `game`: `Teams.updateTeamStats`, and `Logic.update` calling it: without it no unit is found, so repair blocks have no
  targets. `tests/payloadreplay.luau` has a stand-in to start from.
- `game`: `Logic.play` giving each core the rules' loadout (every scenario with a core and no items of its
  own).
- `ui`: `InputHandler.takeItems` and `transferItemTo`, for the cargo drone (`unit-cargo`). `gen.Icon`, for the
  deconstructor's warning; every `buildConfiguration`, `setBars` and `display`; fonts, for `Block.drawPlaceText`.
- `world`: `BuildingComp.onDestroyed`, for a payload that dies. `BuildingComp`'s `draw`, `drawTeamTop`, `payloadDraw`,
  `drawSelect` and `drawItemSelection`: `STANDINS` in `tests/blockdraws.luau` takes their place, each only while
  `BuildingComp.clientOnly` names it.
- `view`: `Drawf.construct` (the build shader), for a factory's, reconstructor's and cargo loader's unit in the making;
  the renderer's launch cutscene, for the accelerator's `beginLaunch`, `zoomLaunch`, `updateLaunch` and `drawLaunch`;
  the lasers in `Block.drawPotentialLinks`, which the draw tests skip as no case has a power node.

## Decisions

- A loaded block's stacks are `ItemStack`s, `LiquidStack`s and `PayloadStack`s (ContentData), and its assembler plans
  `AssemblerUnitPlan`s (`UnitAssembler.init`). The dump marks a constructor's lambda `$lambda`: BlockProducer and
  UnitFactory put theirs back in `init`.
- `UnlockableContent.unlock` saves to `Core.settings`, and errors without one: a host makes it.
- A replay frees what `Groups.queueFree` still holds before it seeds the random numbers. An earlier spec's fire, freed on
  the replay's first tick, would draw its new timers from them.
- `payloadreplay` keeps `Teams.updateTeamStats` of its own until the game lane ports it.

## Mutation checks

Saves: 126 changes, none survives (`PayloadRevisions.spec` caught the last 30). Drawing: 634 changes. What survives draws
the same: a color, stroke or layer that the next call sets again, an offset that is 0 for the block's size, a half turn
either way, a layer bound that nothing draws near. The deconstructor's warning isn't covered until `gen.Icon` is ported, nor is what follows
`Drawf.construct`.

## Open problems

- `Vars.control` (the deconstructor's and loader's selection) is a stand-in in the draw tests until the ui lane has it.
