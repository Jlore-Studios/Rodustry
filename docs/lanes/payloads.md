# Lane: payloads

See [LANES.md](../LANES.md). Upstream's `world/blocks/payloads`, `units` and `campaign`.

## Done

- Slices 1 and 2, `lane/payloads-02-units` (one pull request, since slice 1's worlds need slice 2's blocks): every
  building of the three folders, with its saves. `tools/extract/VectorsPayloads.java` runs them in small headless
  worlds and records every building's bytes and fields, tick by tick, in `data/upstream/vectors/payloadblocks.json`,
  `unitblocks.json` and `campaignblocks.json`. `tests/payloadreplay.luau` runs the same worlds on the port's real
  `Building` and stops at the first difference. All seven payload worlds, both campaign worlds and the unload points
  match Java. The others wait (Needs), and `UnitBuildings.spec` names what each waits for.
- Slice 3, `lane/payloads-03-drawing` (pushed, not finished): the draw methods, held to Java's draw calls
  (`payloaddraws.json`, `unitdraws.json`, `campaigndraws.json`), and every older save revision (`payloadrevisions.json`).

## Next

1. Slice 3: merge slice 2 into it, drop the draw specs' stand-in buildings for the real one, open its pull request.
2. When units can be created: take each scenario out of `WAITING` in `UnitBuildings.spec` and out of `UnitSaves.spec`,
   and fix what then differs. Take "pending" off the parity scenarios that pass
   (`lune run tools/parity settle payload-conveyors`, and the other payload, unit and launch names).

## Needs

- `entities` and `units`: `UnitType.create` and `gen.EntityMapping`, for the factories, reconstructors, cargo loader,
  repair and assembler worlds, and `Payload.read` of a unit.
- `defense`: `WallBuild` (on its branch), for the assembler world. With it, the world runs to its first drone.
- `world`: `Logic.updateEntities`, for the parity scenarios. `BuildingComp.onDestroyed`, for a payload that dies.
- `ui`: every `buildConfiguration`, `setBars` and `display`. `view`: shaders and `Core.atlas` icons, for slice 3.

## Decisions

- A loaded block's stacks are `ItemStack`s, `LiquidStack`s and `PayloadStack`s (ContentData), and its assembler plans
  `AssemblerUnitPlan`s (`UnitAssembler.init`). The dump marks a constructor's lambda `$lambda`: BlockProducer and
  UnitFactory put theirs back in `init`.
- `UnlockableContent.unlock` saves to `Core.settings`, and errors without one: a host makes it.
- A replay frees what `Groups.queueFree` still holds before it seeds the random numbers. An earlier spec's fire, freed on
  the replay's first tick, would draw its new timers from them.
- `payloadreplay` keeps `Teams.updateTeamStats` of its own until the game lane ports it.

## Open problems

- None of its own.
