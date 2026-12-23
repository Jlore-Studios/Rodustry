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
- Slice 5, `lane/payloads-05-stats` (contains slice 4, `train/1223-0535`):
  - a repair turret's coolant stat, and an accelerator's text when it's short of power;
  - units. The unit blocks' worlds run with real units and match Java to their end: every field, unit, id and random
    number. `unitorders.json` and `UnitOrders.spec` add worlds of orders: plans out of range, bans, tiers, map limits, a
    command given before and after, an assembler from its drones to the finished unit, and where one may stand.
    `Payload.read` makes a unit, through `EntityMapping`;
  - what is drawn under construction: a factory's, reconstructor's, cargo loader's and assembler's unit, a
    constructor's block, an accelerator's core, what a deconstructor takes apart. The vectors also hold the shader each
    draw is under and its parameters;
  - `UnitAssemblerModule`, `UnitBlock` and `Payload` are whole;
  - parity: `payload-conveyors`, `payload-deconstructor`, `payload-loaders`, `payload-mass-driver`, `reconstructors`,
    `unit-builder` and `unit-miner`, and `reactor-neoplasia`, `reactor-thorium`, `turret-segment` and `weather-rain` of
    others'. The harness counts entity ids from 0 in each scenario, so what ran before one can't change it.
- Slice 6, `lane/payloads-06-worlds` (contains slice 5, `train/1223-0600`, `lane/game-04-logic` and
  `lane/entities-05-io`): the lane's last parity scenarios, `payload-exit`, `repair-blocks`, `unit-assembler`,
  `unit-assembler-module`, `unit-cargo` and `unit-factory`, and with the whole `Logic` 130 of all 132. A building that
  holds a unit saves Java's bytes, and reads them back, in every world. Nothing of the unit blocks' worlds is exempt.

- Slice 7, `lane/payloads-07-displays` (contains slice 6, `train/1223-0830` and
  `lane/distribution-05-core`):
  - the accelerator's launch, whole: `buildConfiguration` with the sector it's given, and the launch cutscene from
    `beginLaunch` to `endLaunch`. `acceleratorlaunch.json` records one tick by tick at two frame rates: its effects,
    bullets, sounds, shakes, camera, the image that fades in, and what it hands the sector. `AcceleratorLaunch.spec`
    replays it, and `CampaignDraws.spec` has what it draws;
  - the tables of what a factory, reconstructor and assembler make (`unitoutputs.json`, `UnitOutputs.spec`): in and out
    of a campaign, with units banned and units unknown, and with assembler plans that no content has;
  - the warnings' icons, a unit taken apart (`UnitPayload` is whole), and the mouse cursors.

  Checked: the full run gave 3359 passed and 0 failed, content parity has no mismatch, and 130 of 132 parity scenarios
  agree. Of 416 mutations of the launch, 19 survive, each equivalent or a guard, but for the call of
  `deselect`, which slice 8 tests.

- Slice 8, `lane/payloads-08-menus` (contains slice 7, `train/1223-0930` and
  `lane/ui-10-styles`): the menus. `ItemSelection` whole, every
  `buildConfiguration` and what each kind's `display` adds. `VectorsPayloads.java`'s `MenuScenario` opens them on real
  buildings, clicks, searches, scrolls and leaves, and writes every element and where it is (`blockmenus.json`);
  `tests/blockmenus.luau` does the same to the port's, for `ItemSelection.spec`. Also `BuildingComp.deselect`, the icons
  and key bindings of `UnitCommand` and `UnitStance`, and `TextureAtlas`, whose two halves met.

  Checked with `train/1223-1030`: the full run gave 3477 passed and 2 failed, the two launches, whose lightning is
  since seeded. All 137 parity scenarios agree, and content parity has no mismatch.

- Slice 9, `lane/payloads-09-blockbars` (contains slice 8 and `train/1223-1030`): every bar the lane's blocks add, the
  cursors with the real `getCursor`, and the picture of the water a landing pad needs. `blockbars.json` has each bar's
  text, colors and fraction in the states that change them, for `BlockBars.spec`. Also the two texts the lane's blocks
  write in the world, a cargo loader's at the unit cap and an accelerator's short of power (`unitdraws.json`,
  `campaigndraws.json`). With it every file of the lane is `tested`. `lane/payloads-09-bars` was the same on other lanes' branches: leave it.

  Checked: the full run gave 3485 passed and 0 failed, content parity has no mismatch, and all 137 parity scenarios
  agree.

- Slice 10, `lane/payloads-10-panels` (contains `train/1223-1330` and `lane/liquids-09-previews`, for the consumers'
  `build`): the whole panel a building shows, with what every building has in it, for each kind of the lane's blocks.
  `blockmenus.json`'s `display` operations have a `panel` now, and a scenario of eleven blocks before and after they have
  power, items and a recipe. Nothing in the lane's code had to change. Eleven changes to what the panels are made of were
  tried: `ItemSelection.spec` catches eight, and the blocks' own specs the other three.

  Checked with `train/1223-1330`: the full run gave 3961 passed and 0 failed, content parity has no mismatch, and all 137
  parity scenarios agree.

- Slice 11, `lane/payloads-11-speed` (M17, contains `lane/bench-04-native`): the lane's part of a tick, which is `consumers`,
  `modules` and the blocks in `defense`, `production`, `liquid`, `units` and `payloads`. The mean of a tick,
  in ms, against the same code without the change (`bench compare`, three runs each, the same world hashes):

  | world | before | after | |
  |---|---|---|---|
  | serpulo | 41.36 | 39.39 | 0.95 times |
  | hex | 28.77 | 27.11 | 0.94 times |
  | tower | 4.73 | 4.14 | 0.87 times |

  What changed, each with the same result as before:
  - `ConsumeLiquidFilter.getConsumed` looks at the amounts first and asks its filter only about a liquid that is there.
  - `ItemModule.has` tells an item by its id, and reads the amounts itself.
  - A turret asks once a tick whether a player controls it, doesn't ease its recoil, heat and warmup from 0 to 0, and has
    no target to validate when it has none. `ReloadTurret.updateCooling` asks the coolant's efficiency once.
  - `LiquidTurret.findTarget` looks only at the tiles in the world with a fire.
  - `Drill.getDrillTime` doesn't look for a multiplier in an empty map.

  `TurretShortcuts.spec` holds the turrets' two shortcuts to upstream's own loop and order. Checked with
  `train/1223-1500`: 4440 tests passed and 0 failed before that spec's three were added, content parity has no mismatch,
  and all 142 parity scenarios agree.

  Tried and left out, since it gained nothing (1.00 times): drills, crafters and pumps that don't ease a warmup that is
  already there.

- Slice 12, `lane/payloads-12-planet-dialog` (contains `train/1223-1900`): the launch pad and the accelerator with the
  planets' dialog itself, which the game lane has ported (`CampaignDialog.spec`). Nothing had to change in either. Five
  wrong versions of the calls between them were tried, and the spec catches each. Upstream's planets name no
  `launchCandidates`, so the game's accelerator opens the dialog with nothing picked.
- Slice 13, `lane/payloads-13-defense-reading` (contains `origin/train/1223-1900` at a994a73a): a second reading of
  `src/core/world/blocks/defense`, which the defense lane wrote. All 27 files were read whole, line by line, next to
  their Java: `AutoDoor`, `BaseShield`, `BuildTurret`, `Door`, `ForceProjector`, `MendProjector`, `OverdriveProjector`,
  `Radar`, `RegenProjector`, `ShieldWall`, `ShockMine`, `ShockwaveTower`, `TargetDummy`, `Thruster` and `Wall`, and in
  `turrets` `BaseTurret`, `ContinuousLiquidTurret`, `ContinuousTurret`, `ItemTurret`, `LaserTurret`, `LiquidTurret`,
  `PayloadAmmoTurret`, `PointDefenseTurret`, `PowerTurret`, `ReloadTurret`, `TractorBeamTurret` and `Turret`, and the
  regions they load (`ContentRegions`). Every difference found but the one below is fixed, and `Reading.spec` fails without
  each fix (`payloads-reading.json`, from `VectorsPayloadsReading.java`):
  - an `ItemTurret`'s consumer had no `build` of its own, so a turret's panel looked for the item in its inventory, which
    is always empty, and never marked the ammo it had. It also left out a hidden item;
  - a `PayloadAmmoTurret`'s had none either: it showed no units, and marked every block held and not the one fired next.
    Its `efficiency` took any building with payloads for such a turret;
  - a `BuildTurret`'s building had no `shouldAutoTarget`, which `MobileInput` calls: a player controlling a build tower on
    a phone, with automatic targeting on, stopped the input with an error.

  Two comments that said what isn't so are right now (`AutoDoor`'s `rect`, `BaseShield`'s `super.read`). Seen and left:
  `TractorBeamTurret.draw` gives `absin` 0.6 as a double, which changes the last bit of the float, but no color of two
  million moments. No float product, int division or null of the others differs.

  Checked: the full run gave 4695 passed and 1 failed, and content parity and all 159 parity scenarios agree. The one was
  `Turrets.spec`'s stand-in for a `PayloadAmmoTurret`'s building, a table of no class, for which upstream's `instanceof`
  gives 0. It is of that class now, with the same numbers expected, and passes.

## Next

No file of the lane is `partial` or `todo`. The lane's functions are no longer among the ones that take most of a tick, but
for `TurretBuild.updateTile`, most of whose time is in what it calls. Among the 50 hottest functions of each world on
`train/1223-1900`, by their own time under the profiler, the lane's take 4.2 of 35.2 ms in serpulo, 2.3 of 26.9 in hex and
1.0 of 4.4 in tower. It is spread over many small calls, so trimming more would gain less than `bench compare` can tell
from noise, and would move the turrets away from upstream's code.

## Needs

- `bench`: `BuildingComp.updateConsumption` rounds its constant `0.0000001` for each consumer of each building, each tick.
  A local of the module would do.

Other lanes' blocks that wait for `ItemSelection` (sorters, unloaders, the sandbox sources, duct routers) can use it.

## Decisions

- A loaded block's stacks are `ItemStack`s, `LiquidStack`s and `PayloadStack`s (ContentData), and its assembler plans
  `AssemblerUnitPlan`s (`UnitAssembler.init`). The dump marks a constructor's lambda `$lambda`: BlockProducer and
  UnitFactory put theirs back in `init`.
- `UnlockableContent.unlock` saves to `Core.settings`, and errors without one: a host makes it.
- A replay frees what `Groups.queueFree` still holds before it seeds the random numbers. An earlier spec's fire, freed on
  the replay's first tick, would draw its new timers from them.
- The worlds of orders command flying units only: a ground unit's asks `ControlPathfinder`, whose thread runs by the wall
  clock in Java.
- Each recorded world starts with `Lightning.lastSeed` at 0: it counts up all game, so other specs' lightning moved a
  replay's.
- Each recorded world starts with Java's pools empty. A bullet left in one from an earlier world would shift the ids.
- An assembler writes its payloads in the order of a hash map keyed by identity, which no two Java runs share. Both
  sides sort those entries before they're compared.
- `Shaders.blockbuild` isn't set by a block: the renderer draws all of `Layer.blockBuilding` with it, and the block only
  gives it parameters. So the draw tests record its parameters for each draw on that layer.
- A `UnitType`'s `drawSoftShadow` is a boolean field that hides the method of that name: `UnitPayload` calls the
  class's, as `Fx` does.
- `Time.runTask` runs by the wall clock on a thread of its own. The recorded launch has a `Timer` that only keeps the
  task and its delay, and both sides run it by hand once that many ticks have passed.
- `ItemSelection.buildTable`'s eight overloads are one function, told apart by the type and number of its arguments.
- The panel every building has is the entities lane's, so the vectors hold only the cells a kind adds after it.
- The recorded menus have a font made up for them, whose letters' widths come from their codes, and every seventh content
  lacks its icon.
- A planet's `unlockedOnLand` holds a core, which is always unlocked, so the recorded launch adds a turret to see that
  what's on it is unlocked.

- `ContentData` leaves a `KeyBind` as it is. `UnitCommand` and `UnitStance` hold `Binding`'s own objects, and filling them
  from the dump would replace their keys with the dump's plain tables.

## Mutation checks

Saves: 126 changes, none survives (`PayloadRevisions.spec` caught the last 30). Drawing: 634 changes. What survives draws
the same: a color, stroke or layer that the next call sets again, an offset that is 0 for the block's size, a half turn
either way, a layer bound that nothing draws near. What is under construction: 387 changes to the seven `draw`s that have it, and again only what draws the same
survives (a rounding too small to see, a flush the draw list has no use for).

The launch: 416 changes. What survives draws the same (a color set again by the next call, a bound the values never sit on,
the length of a vector set right after) or is the port's own guard.

The menus: 228 changes, of which 16 survived the first cases. Four needed more of Java's (every overload of `buildTable`,
a sector of another planet, a unit whose command can't be changed, an import under one a tick). The 12 left change nothing: a group
that is cleared before its buttons are, a row ended twice, a check that `isFake` makes again, a step of two that ends the
same rows of five.

The bars: 121 changes. What survives `BlockBars.spec` and the blocks' own specs: two in a block
producer's `init`, which `PayloadBuildings.spec` catches, one in a landing pad's stats, which `StatElements.spec` catches, a power use for a loader without power, which no loader is, and a liquid bar
that a landing pad has already. The two texts: five changes, none survives.

The speedups: 20 changes, of which 16 fail the specs there were. `TurretShortcuts.spec` catches three more, and the last (no
bound on `y` in `LiquidTurret.findTarget`) reads only slots outside the array, which are empty.

## Open problems

None in the lane's files.
