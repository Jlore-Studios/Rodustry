# Lane: liquids

See [LANES.md](../LANES.md). It owns `world/blocks/liquid`, `Pump`, `SolidPump`, `Fracker` and `world/consumers`.

## Done

- Slice 1 (`lane/liquids-01-consumers`): every consumer's runtime side held to Java bit for bit.
  `tools/extract/VectorsLiquids.java` runs each upstream consumer on generated buildings (`efficiency`,
  `efficiencyMultiplier`, `update`, `trigger`, `requestedPower`, `apply`, `consumes`, `display`'s numbers, the order the
  multiplier is read in) and writes `liquids-consumers.json`; `ConsumerVectors.spec.luau` replays it. No difference
  turned up. The consumers with a `build(Building, Table)` stay partial for that method alone (Needs, `ui`).
  - Mutants that survive and are equivalent: dropping a rounding whose value the callee rounds again
    (`LiquidModule.remove`, the consumers' own `round`), a range that is a whole number (`ConsumeItemExplode`'s
    `size * 8 / 2`), and the double beside `0.00000001f`, which no float falls between.
  - Survivors that aren't equivalent, but that no case shows: some inner roundings of a product rounded again
    (`amount * edelta` before the multiplier in `update`, `1 - status` before the capacity) and those of
    `ConsumeItemExplode`'s chance. They follow the Java's float steps.
- Slice 2 (`lane/liquids-02-buildings`): `LiquidBuild`, `ConduitBuild`, `ArmoredConduitBuild`, `LiquidRouterBuild`,
  `LiquidJunctionBuild`, `PumpBuild`, `SolidPumpBuild` and `FrackerBuild`, whole but for drawing, and
  `Conduit.getReplacement`.
  - `LiquidBuildings.spec` holds each method to Java by float bits. What a method calls on `Building` is given and
    logged on both sides, so it needs nothing from the world lane.
  - Eight parity worlds: `conduit-kinds`, `liquid-routers`, `pump-floors`, `extractor-floors`, `liquid-reactions`,
    `liquid-mixing`, `conduit-leaks` and `liquid-bridges`. They check more than the api lane's `conduits`, `pumps`,
    `extractors`, `conduits-mix` and `bridge-conduits` do: every pump on every floor, starved extractors, dead ends and
    side entries.
  - Mutants that survive: `drawBool`'s argument (drawing), `+ 2` as `- 2` before a `% 4`, roundings of a constant no
    float falls between, `f32(size * 2)`, and a few single roundings that a later step rounds again.
- Slice 2 also seeds the rolls of `ConsumeItems.spec`'s `ConsumeItemExplode` case, which passed or failed by the order the
  specs ran in.

- Slice 3 (`lane/liquids-03-bridges`): `LiquidBridgeBuild`, held to Java by float bits, with no mutant left alive. The
  worlds ran for the first time, on the distribution lane's slice 3, the power lane's slice 2 (`Logic.updateEntities`)
  and the bullets lane's slice 2 (puddles). Every liquids world whose blocks are ported agrees with Java, `rand` included,
  the api lane's too. `moveLiquidForward` leaks into `Puddles`.
  One leak mutant survives: `deposit`'s `initial`, which only decides whether a ripple effect shows.

- Slice 4 (`lane/liquids-04-drawing`): what every liquid block, pump and extractor draws (`draw`, `drawCached`,
  `drawPlace`, `drawPlanRegion`, `load`, `icons`), and `Conduit.handlePlacementLine`.
  - `LiquidDraws.spec` replays `liquids-draws.json`: 610 buildings with the game's sprites, 160 plans, 80 searches of
    `QueryEachable`, 96 lines of conduits and 240 placed pumps. Each drawing ends with a sprite that shows the color,
    scale and layer it left.
  - Mutants that survive: roundings of a color that packs to 8 bits anyway or of text shown whole, a side of a loop or an
    offset that a `% 4` brings back, and `>` as `>=` or a double beside `0.001f`, which no amount falls between.
  - `tools/extract/VectorsLiquidsDraws.java` writes it, on `VectorsView`'s batch and renderer. It is a class of its own
    because Gradle gives each class a process, and the game `VectorsLiquids` starts goes on moving `Time.time` in its own.
  - It took what these blocks stop at elsewhere: `Autotiler`'s slices, `BuildingComp.drawCracks`, `Block.findPlan` with
    `InputHandler.QueryEachable`, and `Vars.iconSmall`.

- Slice 5 (`lane/liquids-04-techtree`): `SerpuloTechTree`, `ErekirTechTree`, `SectorPresets` and `SectorSubmissions`, which
  no lane had. The dump holds their 375 nodes and 95 presets, so each `load()` has `ContentData` build its own part.
  - `TechTrees.spec` builds both trees again with `TechTree`'s builders, given only what upstream's code gives them. That
    showed a cost multiplier that wasn't rounded as a float.
  - A node's objectives are `Objectives` now and its cost multipliers an `ObjectFloatMap`, shared by its tree. Both were
    plain tables that the content check couldn't tell apart. The check compares `shownPlanets` with the dump itself.
  - `TechNode` saves and reads what has been paid, and finds its name in the bundle. `getIcon` without an icon of its own
    waits for `TextureRegionDrawable` (`lane/arc-07-actions`).
- Slice 6 (`lane/liquids-05-schematics`): `Schematic`, `Schematics` and `Loadouts`, on `lane/saves-04-jsonio`'s `JsonIO`.
  - `Schematics.spec` replays `liquids-schematics.json`: 60 schematics written to Java's exact text and read back, 150
    turns, 90 lists of plans, 42 old or broken files, 30 worlds taken from, 60 placed in, and 62 steps of a folder's life.
    Mutants that survive are equivalent: buffer sizes, roundings of whole numbers, and `>= 0` of a direction of 1 or -1.
  - Two bugs outside the lane showed up. `BuildPlan.pointConfig` passed over an array of points that says its type, as
    one read from a save does, and a power node with no links had a config that couldn't be written.
  - A game's host sets `Vars.schematicDirectory`, `Vars.tmpDirectory` and `Vars.schematics`, then calls its `load()`.
  - The worlds hold no turret: one makes its `BlockUnit` as it is built, which waits for the units lane.
- Slice 7 (`lane/liquids-07-loadouts`): `Schematics.placeLaunchLoadout`, on the game lane's `Universe`. `Schematics.spec`
  replays `liquids-loadouts.json`: 120 steps of what a universe remembers to launch, and of launching it into worlds.
  None of 17 mutants survives. The planets' generators there are stand-ins with upstream's default loadouts.
- Slice 8 (`lane/liquids-08-control`): `core/Control`, the state of `core/Renderer` that isn't drawing (the camera's scale
  and shake, a core's landing and launch, what it reads of the settings), and what planets and sectors keep in the settings.
  - `Control.spec` replays `liquids-control.json`: ten lives of a control, 1,300 steps, with stand-ins on both sides for the
    saves, the sound, the input, the screens and the network. The worlds, the tech tree and the settings are the game's own.
    `Renderer.spec` replays 768 steps and `PlanetSettings.spec` 160, with 24 games' rules.
  - The input is a host's to set, and errors as not yet ported until then. Slice 11 has the player and a sector's damage,
    and the production lane its saves.
  - It found three things wrong in `Planet`: a planet that is its own `statParent` never came back from `getStats`, a planet
    had no stats until they were loaded, and Erekir's and Serpulo's `ruleSetter`s weren't there.
  - Java's `Control` makes a `SoundControl`, which needs Arc's native sound library, and `Time.runTask` runs on a thread by
    the clock. `VectorsLiquidsControl.quiet()` and its own `Timer` are what make it run the same each time.
- Slice 9 (`lane/liquids-09-previews`): what waited for frame buffers and the ui lane's widgets.
  - `Schematics`' previews. `SchematicPreviews.spec` replays `liquids-previews.json`: 48 schematics drawn sprite by sprite,
    with every buffer and matrix, and which previews are kept over 108 steps. A buffer's pixels are the host's, so
    `savePreview` draws and then errors. It found that a power node's links weren't drawn for a plan read from a file.
  - The consumers' tables, a payload stack's stats and a solid pump's bar. `ConsumeTables.spec` replays
    `liquids-tables.json`: every element after each of 158 steps.
  - `Control`'s question about a changed UI scale (`ControlQuestion.spec`), and `TechNode.getIcon` from its content's.
- Slice 11 (`lane/liquids-11-frame`): the drawing half of `core/Renderer`, `graphics/Pixelator` and `Control.createPlayer`.
  - `RendererFrame.spec` replays `liquids-frame.json`: 60 frames, with every step in its order, on its layer, and into its
    buffer. Upstream's own sorting `SpriteBatch` runs there, on an OpenGL that only notes. What the renderer has others
    draw are stand-ins on both sides, which tell when they are asked: each has a spec of its own.
  - `takeMapScreenshot` draws the map into a buffer and errors there: the pixels and the file are the host's.
  - Upstream's pixelated map picture ends a buffer it never began. The port does the same, and no vector shows it.
  - A frame whose camera was lost (NaN) has the lost projection, as upstream's does: the camera is found after it is read.
  - A lost sector is damaged by `SectorDamage` itself, in the lives of slice 8 too.
- Slice 12 (`lane/liquids-12-frame-speed`): the client's frame draws the same lists for less (M17). `lune run tools/frame 60`, the
  middle of three runs each on `train/1223-1500`, `Renderer.draw` in ms: the first frame 6.40 to 4.94, standing still 3.82
  to 2.66, the game running 5.54 to 4.17, the camera moving too 6.37 to 5.14.
  - What cost most and is gone: a color packed in five calls (`Color.toFloatBits` does a color in range in one step),
    getters and setters of the batch around every `Draw.color`, `mixcol`, `reset` and `alpha`, a weapon's place worked out
    twice with each sine looked up four times, and the same heal flash mixed seven times a unit (`UnitType.applyColor`).
  - The floor was the hitch: a chunk drawn anew took 6.5 ms, for a tile that changes or a camera that finds new ground. It
    takes 3: `Floor.drawEdges` reads its neighbors once, and nothing is sorted for a tile without an edge.
  - How to prove a change: hash every command of a run of frames before and after (kind, source, blend, shader, layer and
    each float's bits), over a still, a running, a moving and a zooming camera. The specs hold the rest to Java.
  - How to find what costs: stub one function at a time and time the frame without it. Wrapping every function to time it
    doubles the frame, and it blames the small ones.
  - Of 575 mutants of the changed functions 161 were left: single roundings that a later step rounds again, or equivalent
    ones (a color sent the long way round packs the same). Two kinds were real. The flash that is kept has a test since, in
    `UnitDraws.spec`, as the packed color has in `Color.spec`. The tints of a
    drowning mech's base and a drowning unit's outline never show, in upstream either: `Draw.color(white, Tmp.c1, t)`
    sets `Tmp.c1` to white before it mixes.
  - What is left is spread thin: a unit is 18 microseconds of 10 to 15 sprites, an effect's particles 2 each, and the draw
    list (the view lane's) about a millisecond.
- Slice 13 (`lane/liquids-13-frame-draws`): the draws that `tools/frame`'s game doesn't show.
  A field of full conveyors and conduits takes 3.68 ms a frame, from 4.36. One draw, in microseconds: a pump 19.5 to 0.4,
  a cryofluid mixer 43 to 4, a surge crucible 43 to 3, a conveyor with four items 2.8 to 2.0. Making an effect: 20 to 4.
  - `require` runs in full on each call, 19 microseconds in Lune, and draws ran it: a pump's, a heat crafter's, every
    liquid tile's, a repair beam's, a flying mech's, seven effects'. `Effect.add` ran it twice for each effect made. They
    keep the module now (`java/lazy`), and no draw runs `require` at all.
  - How to find those: in a copy of the tree, have every `(require :: any)(` inside a function report its line, then run
    a game with one of each block and unit, and each content's draw by itself.
  - A conveyor turned the same two vectors for each of its items: once is enough. `RegionPart` turns once for both sides.
  - Proof: a hash of every command that every block, unit, effect and bullet draws, in several states, before and after.
  - Tried, and no faster in Lune: `f32` inside the drawing modules, to have it inlined.
- Slice 14 (`lane/liquids-14-repeat`): textures that repeat, on Roblox (`TextureWrap.repeat` and `mirroredRepeat`).
  - A texture that wraps, asked for with anything but all of it, has one pool in `SpriteFrame` for its image. Each sprite
    hears its u, v, u2 and v2 when they change (`Backend.setPart`). On a part that is a `Texture`, on the screen a frame
    that clips with a tiled label in it. A sandstorm keeps its one part for 1,000 frames; before, it left one a frame.
  - Who asks for it: weather's noise, the clouds of a landing and a launch, `EnvRenderers`' air, a map's background and
    the schematics' background. `FloorBaker`, `Images` and `Flat` get regions of the atlas alone, which never repeat.
  - Mirrored repeat shows as plain repeat. Only a map's background asks for it, and none of upstream's maps has one.
  - Found by playing (`tools/play`): a schematic's preview had a white square in its corner. `Images` drew all of a buffer
    where a part was asked for, and in its own colors: it cuts and colors now, a logic display's images too. And a map's
    `backgroundTexture` never showed, since a client was told that it has no `sprites/space.png` (`Files.has`).
- `lane/liquids-06-services` has no pull request: it is `mindustry/service`, `FileTree` and `PerfCounter`, held to Java
  (`liquids-services.json`, 14 lives of a service), which turned out to be the mod lane's. That lane may take what it wants.

## Decisions

- `SolidPumpBuild` has two warmups, as in Java: its own field hides `PumpBuild`'s. Its own is `warmupField`, as in every
  building, so a probe or a processor that reads the field finds it. `PumpBuild`'s is `pumpWarmup`, which `warmup()` reads:
  it stays 0, as Java's does, and so does `totalProgress()`.
- `SolidPumpBuild.onProximityUpdate` calls `onProximityAdded` of its parent, as upstream does.
- In a parity world, place a block that dumps before its neighbours, by actions in one tick. Each neighbour then joins
  its `proximity` in the order placed. A map load, or a block placed last, orders it by Java's identity hashes.

## Next

1. The client's frame, as far as it pays (M17). `core/Control` is whole: the production lane gave it both inputs.

## Only Roblox Studio can show

- `PartBackend.OFFSET`: which way `OffsetStudsU` and `OffsetStudsV` move a `Texture`. A sandstorm that drifts against its
  sand, or a map's background that runs the wrong way as the camera moves, wants it at -1.
- That a `Texture`'s first image begins at the part's top left, and a tiled `ImageLabel`'s at the label's.
- That `TileSize`'s scale is of the label, and that a tiled label takes an `EditableImage`.

## Needs

- **bench**, **maps**, **payloads**: a tick still runs `require` in `BuildingComp.blockClass` (11 a tick in a game with one
  of each block), `Planet.angleAt` (6), `Weapon.bulletUnit` (4) and `Turret.predict` (2), at 19 microseconds each in Lune.
  `java/lazy` is the cure.
- **world**: the markers of `MapObjectives` run it too, three to a draw.
- A host's: the pixels of a frame buffer, for a schematic's preview in a file and a picture of the map.

## Open problems

None.
