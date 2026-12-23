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
- Slice 5, `lane/payloads-05-stats` (contains slice 4, `train/1223-0434`, `lane/entities-04-unitcomp`,
  `lane/bullets-04-kinds`, `lane/defense-01-buildings` and `lane/liquids-03-bridges`):
  - a repair turret's coolant stat, and an accelerator's text when it's short of power;
  - units. The unit blocks' worlds run with real units and match Java to their end: every field, unit, id and random
    number. `unitorders.json` and `UnitOrders.spec` add worlds of orders: plans out of range, bans, tiers, map limits, a
    command given before and after, an assembler from its drones to the finished unit, and where one may stand.
    `Payload.read` makes a unit, through `EntityMapping`;
  - what is drawn under construction: a factory's, reconstructor's, cargo loader's and assembler's unit, a
    constructor's block, an accelerator's core, what a deconstructor takes apart. The vectors also hold the shader each
    draw is under and its parameters;
  - `UnitAssemblerModule`, `UnitBlock` and `Payload` are whole;
  - parity: `payload-conveyors`, `payload-deconstructor`, `payload-loaders`, `payload-mass-driver` and
    `reconstructors`.

## Next

1. When `EntityIO` writes and reads units: empty `UNWRITTEN` in `UnitBuildings.spec` and take "waits for TypeIO" off
   `UnitSaves.spec`. Until then the bytes of a building that holds a unit aren't compared, only the rest of it.
2. Settle the parity scenarios that are left: `payload-exit`, `repair-blocks`, `unit-assembler`,
   `unit-assembler-module`, `unit-builder`, `unit-cargo`, `unit-factory` and `unit-miner`. All have agreed with Java in a
   trial that filled the gaps below by hand.
3. A unit taken apart by a deconstructor (`UnitPayload.drawShadow`), once `UnitType.drawSoftShadow` is ported: add its
   case to `Draws.payloads`.
4. What is left in the files that are `partial`, each named in its header, as its lane lands it (Needs).

## Needs

- `entities` and `saves`: `EntityIO`'s and `TypeIO`'s `read` and `write` of a unit.
- `game` (in `lane/game-04-logic`): `Logic.play` giving each core the rules' loadout, and `Logic.update` calling
  `Teams.updateTeamStats`. Then `payloadreplay`'s own `updateTeamStats` can go.
- `ai` (in `lane/ai-04-input`): `Call.takeItems` and `Call.transferItemTo`, for `unit-cargo` and `unit-miner`. In
  `tools/parity/lib.luau`: the path finders, ids from 0 in each scenario (`EntityGroup.checkNextId(2147483647)` does it:
  the counter starts over past the last int, and a flying unit's wobble depends on its id), and a probe's `plans()`.
- `units` (in `lane/units-07-drawing`): `UnitType.drawSoftShadow`.
- `ui`: `gen.Icon`, for the warnings of a deconstructor and a unit payload; every `buildConfiguration`, `setBars` and
  `display`; fonts, for `Block.drawPlaceText`.
- `view`: the renderer's launch cutscene, for the accelerator's `beginLaunch`, `zoomLaunch`, `updateLaunch` and
  `drawLaunch`.

## Decisions

- A loaded block's stacks are `ItemStack`s, `LiquidStack`s and `PayloadStack`s (ContentData), and its assembler plans
  `AssemblerUnitPlan`s (`UnitAssembler.init`). The dump marks a constructor's lambda `$lambda`: BlockProducer and
  UnitFactory put theirs back in `init`.
- `UnlockableContent.unlock` saves to `Core.settings`, and errors without one: a host makes it.
- A replay frees what `Groups.queueFree` still holds before it seeds the random numbers. An earlier spec's fire, freed on
  the replay's first tick, would draw its new timers from them.
- `payloadreplay` keeps `Teams.updateTeamStats` of its own until `Logic.update` calls the game lane's.
- The worlds of orders command flying units only: a ground unit's asks `ControlPathfinder`, whose thread runs by the wall
  clock in Java.
- Each recorded world starts with Java's pools empty. A bullet left in one from an earlier world would shift the ids.
- An assembler writes its payloads in the order of a hash map keyed by identity, which no two Java runs share. Both
  sides sort those entries before they're compared.
- `Shaders.blockbuild` isn't set by a block: the renderer draws all of `Layer.blockBuilding` with it, and the block only
  gives it parameters. So the draw tests record its parameters for each draw on that layer.
- A `UnitType`'s `drawSoftShadow` is a boolean field that hides the method of that name: `UnitPayload` calls the
  class's, as `Fx` does.

## Mutation checks

Saves: 126 changes, none survives (`PayloadRevisions.spec` caught the last 30). Drawing: 634 changes. What survives draws
the same: a color, stroke or layer that the next call sets again, an offset that is 0 for the block's size, a half turn
either way, a layer bound that nothing draws near. The deconstructor's warning isn't covered until `gen.Icon` is
ported. What is under construction: 387 changes to the seven `draw`s that have it, and again only what draws the same
survives (a rounding too small to see, a flush the draw list has no use for).

## Open problems

- `Vars.control` (the deconstructor's and loader's selection) is a stand-in in the draw tests until the ui lane has it.
