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

## Next

- The Roblox layer: the renderer's backend for `src/view/DrawList`, the camera, the runner, remotes, input, then screens.
- The editor's tools (`OperationStack`, `DrawOperation`, `EditorTool`, `EditorTile`, `MapEditor`), once Tile's writes are in.
- The view-models: `ResearchDialog`, `HintsFragment`, `PlacementFragment`, `ChatFragment` (needs `systems`' `Iconc`), `Menus`.

## Needs

- `world`: `Tile`'s and `World`'s writes (`setBlock`, `setFloor`, `getLinkedTiles`), for the editor.
- `arc`: `KeyCode` and `KeyBind` for `Binding` and `EditorTool`, `I18NBundle` for `IntFormat` and the dialogs' text.

## Open problems

- `JsonReader`'s private `isWhitespace` takes U+2007 and misses U+205F, unlike Java's. `Character.isWhitespace` (now
  held to Java for every char) can replace it: the `arc` lane's file.
