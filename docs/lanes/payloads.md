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
  lanes'. In a trial with `lane/defense-01-buildings` and `lane/liquids-02-buildings` too, `payload-loaders` and
  `payload-mass-driver` passed as well.

## Next

1. When units can be created (`UnitType.create` is on `lane/units-05-unittype`, `EntityMapping` nowhere yet): take each
   scenario out of `WAITING` in `UnitBuildings.spec` and out of `UnitSaves.spec`, and fix what then differs. The parity
   scenarios `payload-conveyors`, `payload-deconstructor`, `payload-exit`, `unit-*`, `reconstructors` and `repair-blocks`
   wait for the same.
2. What is left in the files that are `partial`, each named in its header, as its lane lands it (Needs).

## Needs

- `entities` and `units`: `UnitType.create` and `gen.EntityMapping`, for the factories, reconstructors, cargo loader,
  repair and assembler worlds, and `Payload.read` of a unit.
- `defense`: `WallBuild` (on its branch), for the assembler world, which runs to its first drone with it, and
  `payload-mass-driver`. `liquids`: `LiquidRouterBuild` (on its branch), for `payload-loaders`.
- `world`: `BuildingComp.onDestroyed`, for a payload that dies.
- `world`: `BuildingComp`'s `draw`, `drawTeamTop`, `payloadDraw`, `drawSelect` and `drawItemSelection`. `STANDINS` in
  `tests/blockdraws.luau` takes their place, each only while `BuildingComp.clientOnly` names it.
- `view`: `Drawf.construct` (the build shader), for a factory's, reconstructor's and cargo loader's unit in the making;
  the renderer's launch cutscene, for the accelerator's `beginLaunch`, `zoomLaunch`, `updateLaunch` and `drawLaunch`;
  the lasers in `Block.drawPotentialLinks`, which the draw tests skip as no case has a power node.
- `ui`: `gen.Icon`, for the deconstructor's warning; every `buildConfiguration`, `setBars` and `display`.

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
