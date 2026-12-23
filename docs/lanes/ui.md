# Lane: ui

See [LANES.md](../LANES.md).

## Decisions

- **View-models.** A dialog or fragment with logic of its own (what is shown, in what order, what a click does) gets
  that logic as a pure module at upstream's path, `src/core/ui/...`, tested under Lune. The Instance code that shows it
  goes in `roblox/`. A file that is only layout is `replaced`, by the `roblox/` module that gives the player its
  function.
- **Vectors.** `tools/extract/VectorsUi.java` holds the lane's. Run it alone with
  `RODUSTRY_OUT=<folder> sh tools/upstream-test.sh tools/extract/VectorsUi.java` (about 10 seconds). `inGame` boots a
  headless game with content. Upstream's scene elements run there too, given a scene, styles and an empty font: see
  `waveGraph()`.
- **Remotes.** Nothing stands in for the generated `Call` yet. Code that sends errors "not yet ported (Call.x)".

## Done

- Slice 1, `lane/ui-01-layout-dsl`: `ui/layout` (the tech tree's layouts), `ui/builder` but for `UiTreeBuilder`,
  `UiStyleLookup` and `UiHotReload`, `PlaceMode`, and `Character.isWhitespace`.
  - Mutants of `BranchTreeLayout` that survive are equivalent: an `f32` around a halving that is rounded again, or around
    a sum added to a leaf's zero mode; the `and` that also threads a leaf whose thread is nil, which 2,000 random trees
    don't tell apart; and the first level's starting size, which is always written over.

- Slice 2, `lane/ui-02-placement`: `input/Placement`, and `editor/WaveGraph` as the first view-model: `layout()` returns
  what upstream's `draw` draws, held to upstream's own graph drawn into a recording batch.
  - A block's `changePlacementPath` and `handlePlacementLine` can now call `Placement` (they error "not yet ported
    (Placement)"): `ItemBridge`, `DirectionBridge`, `Conveyor`, `Duct`, `Conduit`, `BeamNode`, `PowerNode`,
    `LightBlock`. Their lanes wire them. `tests/core/input/Placement.spec.luau` has each call.
  - The wave graph's spec adds a stand-in 70th unit until `BuildTurret` (`defense`) makes `turret-unit-build-tower`.
  - Mutants that survive are equivalent: larger scratch arrays and `infCost`, a cost every path has, swaps of equal ends,
    the graph's first values, what lies off its box, and an `f32` whose loss is under the drawing tolerance.

- Slice 3, `lane/ui-03-renderer`: the Roblox layer's base.
  - `client/render`: `SpriteFrame` shows a `src/view/DrawList` through a `Backend` and tells it only what changed.
    `Levels` turns the drawing order into heights, `Shapes` quads into rectangles and wedges. `PartBackend` is the
    backend of flat parts, `CameraRig` the camera, `ChunkGrid` and `FloorBaker` the baked floor. `Assets` gives a
    sprite's image by its name in the manifest (`view`'s `tools/sprites`, not there yet).
  - `client/Stage` ties them to `Core.batch`, `Core.camera` and `Core.atlas`. `DemoScene` draws shapes until `view` has
    the world's renderer: then delete it and draw that.
  - `server/Runner` (60 ticks a second on Heartbeat, 5 at most to catch up), `shared/Remotes` and both `Link`s (intents
    limited per player, snapshots in pieces an unreliable event can carry), `server/TextFilter` (text that can't be
    filtered is hidden).
  - `tests/roblox/host.luau` runs a module of `roblox/` under Lune with real datatypes and Instances. A class or
    property Roblox lacks is an error there. Use it for the screens too.
  - Mutants that survive are equivalent (first values, ties, a comparison's equal case) or a limit's exact number.

- Slice 4, `lane/ui-04-editor`: the map editor's core. `OperationStack`, `DrawOperation`, `EditorTile`, `EditorTool`,
  `MapEditor`, `EditorRenderer`, and the packed `TileOp` and `TileOpData` that upstream generates (`src/core/gen`).
  - `EditorTool.key` is a KeyCode's name until `arc`'s `KeyCode` is in. `MapEditor` lacks what needs `MapIO`, `Map` and
    pixmaps: `beginEdit(map)`, `beginEdit(pixmap)`, `createMap` and `load`'s callers.
  - `EditorRenderer` keeps a chunk as a list of sprites, which takes `EditorSpriteCache`'s place. Its `draw` waits for
    the world's renderer (`view`).
  - With no `Vars.renderer`, a tile's change to the renderer is skipped on a headless game and errors elsewhere.
  - Writes in upstream that tell the renderer now do: `Tile.recache`, `recacheWall`, `setFloor`, `Building.recache`.
  - `tests/editing.luau` is a game to edit in, for the editor's specs. The recorder drives upstream's editor with the same
    strokes, and both hash the whole map after each.
  - `RODUSTRY_EDITOR_DUMP=<file>` makes the recorder write the maps' text, to find what a differing hash hides.

## Next

- The Roblox layer: input to intents (needs `src/net`, the `api` lane), then the screens.
- The editor's dialogs as view-models: `MapView`, `MapResizeDialog`, `MapGenerateDialog`, `WaveInfoDialog`,
  `BannedContentDialog`, then the rest.
- The view-models: `ResearchDialog`, `HintsFragment`, `PlacementFragment`, `ChatFragment` (needs `systems`' `Iconc`), `Menus`.

## Needs

- `saves`: `MapIO` and `Map`, for `MapEditor.beginEdit(map)` and a map's preview colors (`colorFor`).
- `view`: the world's renderer, for `EditorRenderer.draw` and `Vars.renderer`.
- `arc`: `KeyCode` and `KeyBind` for `Binding` and `EditorTool`, `I18NBundle` for `IntFormat` and the dialogs' text.

## Only Roblox Studio can show

- `PartBackend.FACE_TURN`: which way up an image lies on a part's top face. The docs don't say.
- That an `ImageRectSize` below 0 mirrors an image. `Decal.UVScale` may do it without a SurfaceGui, but its docs are
  empty.
- That `LEVEL_HEIGHT` keeps clear parts in order under a camera 1 degree wide.
- `DrawImageTransformed` turns clockwise in degrees, about the image's middle (`FloorBaker`).
- The unreliable event's limit (`Pieces.MOST_BYTES`).

## Open problems

- `JsonReader`'s private `isWhitespace` takes U+2007 and misses U+205F, unlike Java's. `Character.isWhitespace` (now
  held to Java for every char) can replace it: the `arc` lane's file.
