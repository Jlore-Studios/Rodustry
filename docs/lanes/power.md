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
- The stats that multiply by a block's size (`Pump`, `Drill`, `BeamDrill`, `WallCrafter`, `AttributeCrafter`) round at
  each step, as Java does. They rounded once. No `WAITS` line is left in `StatTexts.spec` or `StatElements.spec`.
- Mutation of the new code: what survives shows nothing different (a bar rounds its fraction itself, a base-10 digit
  can't be out of range).
- `ColorPicker.show` is `showColor` in the port, which `LightBlock` calls now.

`lane/power-09-content`, `ItemSeq` and `UnlockableContent`:

- `ItemSeq.toString`, and its counts wrap as Java's ints do.
- `UnlockableContent`: without a host's settings an unlock takes effect and then errors, as Java's does, and a mod's
  content with no description shows "null" before the mod's name.
- `ContentMethods.spec` replays `content-methods.json` (`tools/extract/VectorsPowerContent.java`): 700 ops on `ItemSeq`s,
  and `UnlockableContent`'s icons, names, descriptions, tabs, answers and unlocks.
- The other files the coordinator named landed from other lanes first: `SectorPreset` (`distribution`), `Universe` and
  `Schematics.savePreview` (`production`, on `lane/production-09-ends`).

`lane/power-10-second-reading`, the second reading of `src/core/entities/comp` next to the Java:

- Read whole, all 49 files of upstream's folder: `BlockUnitComp`, `BuilderComp`, `BuildingComp`, `BuildingTetherComp`,
  `BulletComp`, `ChildComp`, `CrawlComp`, `DamageComp`, `DecalComp`, `DrawComp`, `EffectStateComp`, `ElevationMoveComp`,
  `EntityComp`, `FireComp`, `HealthComp`, `HitboxComp`, `ItemsComp`, `LaunchCoreComp`, `LegsComp`, `MechComp`,
  `MinerComp`, `OwnerComp`, `PayloadComp`, `PhysicsComp`, `PlayerComp`, `PosComp`, `PosTeamDef`,
  `PowerGraphUpdaterComp`, `PuddleComp`, `RotComp`, `SegmentComp`, `ShieldComp`, `ShielderComp`, `StatusComp`,
  `SyncComp`, `TankComp`, `TargetDummyComp`, `TeamComp`, `TimedComp`, `TimedKillComp`, `TimerComp`,
  `UnderwaterMoveComp`, `UnitComp`, `UnitTetherComp`, `VelComp`, `WaterCrawlComp`, `WaterMoveComp`, `WeaponsComp` and
  `WorldLabelComp`. `WeatherStateComp` too, whose Java is in `type/Weather.java`.
- Three differences could be seen, and are fixed: a fire's light and a liquid's light in a building came out one step
  too bright or too dark at some opacities (47 warmups for a fire), since the opacity wasn't rounded to a float before
  it became a byte of the color, and `PlayerComp.coloredName` said "nil" where Java says "null".
- `CompVectors.spec` holds them to `comps.json` (`tools/extract/VectorsPowerComps.java`): 400 fires, whose `draw` had no
  vectors before, 300 liquids' lights and 8 names. Half the states are floats next to where the light's byte changes.
- No `//` or `%` was wrong, no event, early return or order of iteration differed.
- Left as they are: the places and sizes `FireComp`, `BuildingComp.drawStatus`, `drawItemSelection` and `drawTeam` draw
  at, which are doubles on purpose (`Draw`'s header), and `VelComp.velAddNet(v)`, which would differ only if `v` were the
  entity's own `vel`.
- For the owners of `content/Fx` and `entities/effect`: their lights pass an opacity worked out in doubles in the same
  way (`Fx`'s `0.6 * e:fout()`, `TriangleEffect`, `ParticleEffect`). `lane/power-11-entities` has the effect classes.
- `WeaponVectors.spec` failed in train/1223-1900: `lane/entities-10-fights` made `Weapon` turn a bullet by `rotation()`,
  as Java does, and the spec's stand-in bullet still had `setRotation`. The stand-in has `rotation()` now. That train's
  other failure, `Damage.spec`, is fixed by `lane/world-10-sweep`, which this branch contains.

`lane/power-11-entities`, the second reading of `src/core/entities` with its bullets, effects, parts, patterns and units:

- Read whole, next to the Java. In `entities`: `Damage`, `Effect`, `EntityCollisions`, `EntityGroup`, `EntityIndexer`,
  `Fires`, `GroupDefs`, `Leg`, `LegDestroyData`, `Lightning`, `Mover`, `Predict`, `Puddles`, `Sized`, `TargetPriority`,
  `Units` and `UnitSorts`; `EntityIO` and the pool reset of `EntityProcess` next to the annotation processor's; and every
  one-definition assembly, its components, flags and class ID next to `@EntityDef` and `classids.properties`. In
  `bullet`, all 26 types. In `effect`, all 10 classes. In `part`, all 7. In `pattern`, all 8. In `units`: `AIController`,
  `BuildPlan`, `StatusEntry`, `UnitController` and `WeaponMount`. Not read: `abilities`, which the units lane has done.
- Fixed in `EntityGroup`: `clear` kept the runs an entity had scheduled inside `fixedUpdate`, so they ran after a reset;
  `update(filter)` updated the entity it had given the filter, where Java reads the array again after it; and
  `checkNextId` of the largest int went past it, where Java's sum wraps and leaves the last ID alone.
  `api/Host`, `payloadreplay` and `inputs` started the IDs over with that call, which in Java does nothing. They pass
  one less now, the largest ID that works in both, and the next ID is 0 as before.
- Fixed in `ParticleEffect`, `TriangleEffect` and `WaveEffect`: a light's opacity wasn't rounded to a float before it
  became a byte of the color, so it came out one step too bright or too dark at some opacities.
- Fixed in `EffectSpawnerPart`: an effect's rotation was rounded once where Java rounds each sum, so an effect could turn
  by a last place of a float.
- `SecondReading.spec` holds them to `entityreading.json` (`tools/extract/VectorsPowerEntities.java`). It also holds
  where the rays of `Damage.tileDamage` end, for 1,200 radii: each is a cosine cut to an int, which a last place could
  move by a tile, and none differs.
- Left as they are: the places, sizes and angles the parts and bullets draw at, which are doubles on purpose (`Draw`'s
  header). `RegionPart`'s heat light multiplies in doubles too, but `Draw.alpha` rounds that one product.
- For the owner of `content/Fx`: its lights still pass `0.6 * e:fout()` and the like in doubles, the same difference as
  the three effect classes had. Read, not proven to show.

`lane/power-12-played`, power, light and the Serpulo campaign played with `tools/play` and looked at picture by picture:

- Played: nodes and lasers, diodes, batteries, every generator and what each explosion does, beam nodes, the bars
  and the info of what is hovered or tapped (a phone too), a dark map near and far with illuminators; Ground Zero to its
  capture, research, the launch to Frozen Forest and its power objectives, coming back, the sector list and a sector's
  stats, resources sent by launch pad and landing in the other sector, save, quit and resume.
- Fixed in `SpriteFrame` and `Shapes.near`: a sprite whose corners sway (a tree's, seaweed's) was plain white triangles.
  It shows its texture on the nearest rectangle, so it moves and turns, but doesn't bend.
- Fixed in `SpriteFrame`, `ScreenBackend` and `PartBackend`: a texture that repeats (behind a schematic's preview, the
  clouds of a launch, a storm's noise) was stretched, or showed one piece. It is Roblox's `ScaleType.Tile` now, cut where
  the sprite ends. Only Studio can show that Roblox draws it as the play tool does.
- Fixed in `Images` and `Sources.copy`: what is drawn into an image made as the game runs had no tint, a part of another
  buffer was the whole of it, and a textured line was a plain one. A schematic's preview had a white speck for a shadow
  and white bars for lasers.
- `tools/play`: `picture(name)`, `texts()` and `module(path)` in a script, `WORK` for plays that run at once, images made as
  the game runs with their real pixels, buttons found by a label in them, and triangles the right way around (it drew
  each of them turned by half a turn).
- Upstream's own, kept: the map that picks a launch pad's destination first shows the panel of the last sector picked.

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

Nothing. Every file of the lane, and every one the coordinator added, is ported and tested, and it has been played. `powerdraws.luau` notes what
`Block.drawPlaceText` is given instead of drawing it, as `VectorsPower.java`'s recorder does, and `Fonts.spec` holds the
method itself to Java. `distribution` has M17 (speed) for `world/blocks/power`.

## Needs

Nothing.

## Open problems

None.
