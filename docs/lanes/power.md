# Lane: power

See [LANES.md](../LANES.md). It owns `world/blocks/power`, the power graph and its updater, and `world/meta`.

## Done

`lane/power-01-buildings`:

- Every power block's inner building class, in its block's module: `PowerGenerator.GeneratorBuild`,
  `SolarGenerator.SolarGeneratorBuild`, `ConsumeGenerator.ConsumeGeneratorBuild`, `HeaterGenerator.HeaterGeneratorBuild`,
  `ThermalGenerator.ThermalGeneratorBuild`, `NuclearReactor.NuclearReactorBuild`, `ImpactReactor.ImpactReactorBuild`,
  `VariableReactor.VariableReactorBuild`, `Battery.BatteryBuild`, `PowerDiode.PowerDiodeBuild`, `LightBlock.LightBuild`,
  `PowerNode.PowerNodeBuild`, `LongPowerNode.LongPowerNodeBuild` and `BeamNode.BeamNodeBuild`.
- `PowerNode`'s configs, link rules, `getPotentialLinks` and `getNodeLinks`, `ThermalGenerator.canPlaceOn` and
  `Attribute.env`.

- `tools/extract/VectorsPower.java`: small headless worlds of power blocks run in Java, tick by tick, into
  `data/upstream/vectors/powerworld.json`, and `BuildVisibility`'s answers in every state into `buildvisibility.json`.
- `BuildVisibility`. Its `coreZoneOnly` needs the block indexer, which `Vars.initWorld` makes.
- In the shared content code: a content-built block's configs run (they had lost their handlers to the dump's markers),
  and so do its consumers' multipliers.

`lane/power-02-proofs`, on the real Building base:

- `PowerWorld.spec` replays `powerworld.json` (`tests/powerreplay.luau`): 20 worlds with every power block, bit for bit.
- Upstream's `ConsumeGeneratorTests` and `DirectConsumerTests`, and `PowerTestFixture` on real blocks.
- `Logic.updateEntities`, the weather's attributes in `Logic.update`, and `Groups.clear` in `Logic.reset` (the `game`
  lane's file): without them nothing in a parity scenario updates. The parity harness runs headless with a block
  indexer, as `ParityRun` does.
- The parity scenarios `power-diode` and `power-floor` agree with Java.
- The mutation check: 938 mutants of the lane's files. What survives changes nothing Java would show (an effect's
  place, a second check of what a first one ruled out, a base method that does nothing), or is in the explosions.

`lane/power-03-meta`, the text of stats:

- `Stat`, `StatCat` and `StatUnit`'s `localized()` and icons, `Stats.statInfo`, `BuildVisibility.coreZoneOnly`, the
  `StatValues` that are plain text, `StatValues.statusText`, and the reactors' meltdown and warmup figures.
- `StatTexts.spec` holds them to `stattexts.json`: the stats of all 681 contents Java has, in order, and the text of the
  2,600 values that are plain text. An empty bundle answers `???key???`, so no upstream text is in it. Its `WAITS` list
  names what another lane's file still lacks; one that lands is compared from then on, and its line can go.

`lane/power-04-explosions`, a generator's explosion (`PowerGenerator.onExplosion`), whole:

- 14 more worlds in `powerworld.json`: each reactor's explosion on its own (damage, fires, puddles, boulders,
  fireballs), then meltdowns, a flux reactor's instability, a neoplasia reactor bursting and chains of them. The bullets
  in the air are compared too.
- 6 of them have bullets, and waited for the bullets lane.

`lane/power-05-drawing`, what the power blocks draw and where their placement lines keep them:

- The nodes' lasers, ranges and planned links, the beam nodes' beams, the diode's arrow, the lights, and the batteries',
  generators' and reactors' own layers and light. `Block.drawPotentialLinks` (the `world` lane's file) with them, which
  only needed the nodes.
- `PowerDraws.spec` replays `powerdraws.json` (`tests/powerdraws.luau`): 9 worlds with every power block, on upstream's
  own sprite sizes, every sprite and light in Java's order, color and layer. The worlds themselves are held to the bit,
  as `powerworld.json`'s are.
- Mutation of the new code: what survives draws nothing different. `Drawf.circles` sets its own stroke and color, and
  no power block has a size that tells the rest apart.
- What is left of the lane's files is their bars, which need the `ui` lane's `Bar`, and `LightBlock`'s color picker.

- `lane/view-06-blocks` drew the power blocks too, at the same time. Train 12 kept this lane's version of `blocks/power`,
  which passes both lanes' vectors: `PowerDraws.spec` and `WorldDraws.spec`.

`lane/power-06-stats`, the stats' displays:

- `StatValues` is whole, on Arc's scene elements: items, liquids, floors and blocks, drills, boosters, weapons, abilities
  and ammo. `world/meta` has nothing left to port.
- `StatElements.spec` holds the trees of elements to `statelements.json`: every content's stats that aren't plain text,
  each factory with odd arguments, lists of floors as the map changes, and 200 random sets of bullets, unfolded and
  folded. `tests/stattrees.luau` writes a tree as text the way `VectorsPower.java` (`Trees`) does. Its `WAITS` names the
  tables other lanes' classes build themselves.
- The 6 worlds with bullets run to the end and `PowerWorld.spec` lets nothing wait. Every power and reactor parity
  scenario agrees.

`lane/power-07-bars`, the last of `blocks/power`:

- The bars of the generators, reactors, nodes, beam nodes and diodes, on `ui`'s `Bar`, `LightBlock`'s color picker, and
  `VariableReactor`'s explosion effect. Every file of the lane is ported.
- `PowerBars.spec` replays `powerbars.json` (`VectorsPower.java`'s `bars`): 3 worlds with powerworld.json's ops and one
  more, "bars", which says what each bar of every building shows. Balances run from nothing to infinity and NaN.
- The bars every block has (`health`, `power`, `items`, the liquids) are `Block`'s, the `world` lane's file.
  `lane/power-08-blocks` compares those too, so no bar waits.

`lane/power-08-blocks`, what the coordinator gave the lane next: the gaps in `world/blocks/environment`, `heat` and
`production`:

- The editor's color button (`ColoredFloor`, `ColoredWall`), letter (`CharacterOverlay`) and number (`RuneOverlay`), a
  wall ore's word from the bundle, `Separator`'s output table, and the bars of the heat blocks, crafters and drills.
- `BlockDisplays.spec` replays `block-displays.json` (`tools/extract/VectorsPowerBlocks.java`): four screens, on
  `VectorsUiScreens`' host, with every kind of config and typed text, and the bars of 1,000 buildings, whose fields run
  from nothing to infinity and NaN and include the sums that only a rounded step gets right.
- Mutation of the new code: what survives shows nothing different (a bar rounds its fraction itself, a base-10 digit
  can't be out of range).
- `ColorPicker.show` is `showColor` in the port, which `LightBlock` calls now.

## Conventions and decisions

- A world replay empties the pools first, in Java and here (`Pools.clear`). A new `Fire` or `Puddle` draws random numbers
  that one from its pool doesn't, so what an earlier spec freed would shift the random source.
- While a power block draws in a replay, both sides number the buildings from 1 in the order they were made. A drawer
  takes its random numbers from a building's id, and ids go on counting from whatever ran before.
- `src/core/core/Renderer.luau` is `lane/distribution-04-drawing`'s file as it is there, so the two merge.
- The building classes follow "A block's building class" in [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md), from the
  world lane's `lane/world-01-building`, which this branch contains.
- A field that shares its name with a method takes the `Field` suffix, as CLAUDE.md says: `warmupField`, `heatField`,
  `totalProgressField`, `sideHeatField`.
- `Block.init` turns off the buffer of a consumer that gives no power, so `PowerGraph.distributePower`'s buffered branch
  only runs on a graph a test builds by hand. `PowerGraph.spec` holds it.
- The core only runs on the server, so upstream's `net.client()` checks are left out, and `headless` ones that redraw the
  minimap are the view's.
- Specs share a process in CI (`lune run tests/run --jobs 4`): run that before a slice's last push, since each spec alone
  hides what one leaves behind. A class that listens to events (`BlockIndexer`, `World`, `Logic`) is made inside
  `tools/listeners.luau`'s `capture`, and listens only while the replay or the harness runs.

## Next

`type/ItemSeq`, `type/SectorPreset`, `ctype/UnlockableContent`, `game/Universe` and `game/Schematics`, on
`lane/power-09-content`. The rest of the lane's files are ported and tested. `powerdraws.luau` notes what `Block.drawPlaceText` is given instead of
drawing it, as `VectorsPower.java`'s recorder does, and `Fonts.spec` holds the method itself to Java. When a line of
`WAITS` under Needs lands, drop it.

## Needs

- **ui**: `UI.init` making `Vars.ui.picker`, which a light's button and a colored floor's ask for.
- **systems**: `LStatement` (`logic/LStatement.luau`) calls `picker:show`, which is `picker:showColor` in the port.
- **distribution**: `Junction`'s capacity and `MassDriver`'s reload (`StatTexts.spec`'s `WAITS`).
- **production**: `Pump.setStats` rounds `60 * pumpAmount * size * size` once, and Java rounds each step: an impulse pump
  shows 118.8 where Java shows 118.799.

## Open problems

None.
