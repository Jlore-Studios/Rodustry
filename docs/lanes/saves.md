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
  too. Strings in a `ByteBuffer` are `writeStringByteBuffer`'s, with `src/core/java/ByteBuffer.luau`. Two modules hold
  what Luau can't tell apart:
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

- The editor's data assets (`mindustry/editor/data`), whole, and `ui/FileChooser`. `VectorsSavesEditor.java` plays eight
  cases through `MapAssetsDialog` on the arc lane's harness (`VectorsArcDialogs.play`, `tests/dialogs.luau`), and
  `save-editor.json` holds the whole scene after each step, and what the interface was asked. For other lanes:
  - `dialogs.play(case, build, ops, vectors?)` takes another recorder's vectors. `build` sets what a case replaces
    (`Vars.ui`, `Core.files`), since `play` sets its own first. A recorder with large trees can write each element once,
    as this one does: a tree is `[i, children...]`, where `elements[i]` is the element.
  - `FileChooser.open({"png"}):submit(function(file) ... end)` asks through `Vars.platform:showFileChooser(params)`. A
    host answers with `params:handleChooseResult({ file })`, or has no chooser and calls
    `FileChooser.showFallbackFileChooser(params)`. The fields are `openField`, `extensionsField`, `titleField`,
    `fileName` and `allowMultiple`.
  - `src/core/java/ZipOutputStream.luau` writes the bytes Java's does, but for an entry's time, always 1980-01-01.
  - `Zlib` says what is wrong with a stream in zlib's words, which Java's exceptions pass on. `save-inflate.json` holds
    what Java's `Inflater` says of 700 damaged streams.
  - `TextureAtlas.mapRegion(name, region?)` is what upstream does to `getRegionMap()` itself.
  - An image shows as one that couldn't be packed until the mod lane's `DataImagePacker` gives it a region
    (`dp-<name>`). `MapImagesView` keeps that prefix itself till then.

## Next

`SaveVersion` and every version, `SaveIO`, `MapIO`, `SaveMeta`, `Map`, `Maps` and `game/Saves` are the `production`
lane's now, on `lane/production-06-saves`. `Schematic` and `Schematics` went to `liquids`. The editor's dialogs and
`MapObjectivesCanvas` are the `defense` lane's.

1. `lane/saves-07-worlds`, on top of `lane/production-06-saves`: what `MapEditor` lacks (`beginEdit(map)`,
   `beginEdit(pixmap)`, `createMap`), `NetworkIO`'s worlds and `EditorRenderer.draw`.
2. Once that is in `main`, M4's last check with `production`: every built-in map loads, and a save round-trips byte for
   byte.

## Needs

- `ui`: `UI`'s `showConfirm`, `showInfo`, `showInfoFade`, `showErrorMessage`, `showException`, `showTextInput` and
  `loadAnd`, which `editor/data` calls. Its spec has stand-ins for them.
- `ui`: `JoinDialog.Server`, for `LegacyIO.readServers`.
- `mod`: `DataImagePacker`, for an image's region.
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
- `AcceleratorLaunch.spec` ("accelerator launch 1.0" and "1.7", payloads' lane) depends on which specs ran before it in
  the same process: it fails in part 5 of 8 of `tests/run --jobs 2`, on train/1223-1030 as well, and passes alone and in
  CI's 16 parts. A lightning's position differs at tick 17.
- Java imports a zip's images on a thread pool, so the order of its errors is by chance there. The port goes in the zip's
  order, and the recorder gives the game one thread.
