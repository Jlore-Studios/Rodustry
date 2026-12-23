# Lane: saves

See [LANES.md](../LANES.md).

## Done

- `tools/extract/run.sh` runs every `Vectors*.java`. This lane's vectors are in `tools/extract/VectorsSaves.java`.
- `Zlib.deflate` writes the bytes Java's Deflater does at every level (its header names the one case left). So a save,
  a map or a schematic can be compared with Java's whole, compressed.
- The container: `SaveFileReader` (regions, chunks, legacy chunks, string maps, `customChunk`), `SaveOptions`,
  `SaveReadState`, `MapException`. `LegacyIO` is partial: `readServers` waits for the UI's `JoinDialog.Server`.
- An exception the container wraps is a `Throwable` with its cause. `Throwable.of` makes one of a raised string.
- `TypeIO`: every method. Its calls match Java's in `save-types.json`; `save-menus.json` has a menu's limits, and
  `save-clients.json` what a client makes of units' snapshots. A client needs `Vars.netClient` (`isEntityUsed`,
  `addRemovedEntity`) and `Vars.player`: with no player, a unit that nobody controls counts as the player's own, in Java
  too. Strings in a `ByteBuffer` are `writeStringByteBuffer`'s, with `src/core/java/ByteBuffer.luau`. Two modules hold what
  Luau can't tell apart:
  - `src/core/java/JavaNumber.luau`: a plain int is an Integer. `TypeIO.readObject` returns a Long, a Float and a
    Double boxed, so a value that was read is written back the same.
  - `src/core/java/JavaArray.luau`: an array's element type, and its length if it holds nulls. A byte[] is a `buffer`.

- `JsonIO`, and what reads and writes through it: `Rules.copy`, `TeamRules`, `SpawnGroup.read`, `Attributes`,
  `MapMarkers.read` and `write`, `TypeIO`'s rules, objectives and markers, and `Maps`' filters and waves (`Maps` is
  partial: no list of maps). `save-json.json` holds Java's answers. For other lanes:
  - `JsonIO.write(object, class?)` takes the class of an array, which Luau can't tell.
  - Tags and serializers take a `Class.forName(...)` while a module loads. A class table makes `Class` load every ported
    module, which hangs if one of them is still loading.
  - A number read with no type to say what it is (a tag `c:3`) is a boxed Float, as Java's is.
- `ContentLoader.setTemporaryMapper` takes, by type, `{ n = length, [id + 1] = content }`.

## Next

`SaveVersion` and every version, `SaveIO`, `MapIO`, `SaveMeta`, `Map`, `Maps` and `game/Saves` are the `production` lane's
now, on `lane/production-06-saves`. `Schematic` and `Schematics` went to `liquids`.

1. `lane/saves-05-editor-data`: `mindustry/editor/data`, and what the editor has besides dialogs (`MapObjectivesCanvas`,
   what `MapEditor` and `EditorRenderer` lack). It starts from `lane/ui-11-displays`, and each screen is a `Case` of the
   ui lane's `VectorsUiScreens`.
2. `NetworkIO`'s worlds, on top of `lane/production-06-saves`.
3. Once that is in `main`, M4's last check with `production`: every built-in map loads, and a save round-trips byte for
   byte.

## Needs

- `arc`: `ui/dialogs/BaseDialog`. `ui`: `FileChooser`, `HandCursorListener`, and `UI`'s `showConfirm`, `showInfo`,
  `showInfoFade`, `showErrorMessage`, `showException`, `showTextInput` and `loadAnd`. `editor/data` calls them all.
- `production`: `MapIO` and `Map`, for `MapEditor.beginEdit(map)` and `NetworkIO`.
- `ui`: `JoinDialog.Server`, for `LegacyIO.readServers`.
- Any lane whose buildings have a config:
  - `config()` returns arrays through `JavaArray.of("Point2", ...)`: an empty one has no type otherwise, and
    `writeObject` errors on it.
  - A config or a value read from a save can be a boxed `JavaNumber`. Read it with `JavaNumber.toDouble`, and ask
    `JavaNumber.instanceOf` where Java asks `instanceof Number`.
  - Where Java calls `TypeIO.writeObject` with a `double` (`LogicBlock`), call `TypeIO.writeObjectDouble`.

## Open problems

- `Effect.get(id)` finds none of the game's effects: `ContentData` keeps them out of `Effect.all`. `TypeIO.readEffect`
  reads `ContentData.effects()` instead.
- Java writes the class of a number whose type nothing says, even one the game set itself (`{class: java.lang.Integer,
  value: 1}`). `JsonIO` writes it for a boxed number only, and a plain one bare.
