# Lane: saves

See [LANES.md](../LANES.md). The production lane's session took this lane over on 2026-12-23, from
`lane/production-06-saves` on.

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
  `MapMarkers.read` and `write`, `TypeIO`'s rules, objectives and markers, and `Maps`' filters and waves. `save-json.json` holds Java's answers. For other lanes:
  - `JsonIO.write(object, class?)` takes the class of an array, which Luau can't tell.
  - Tags and serializers take a `Class.forName(...)` while a module loads. A class table makes `Class` load every ported
    module, which hangs if one of them is still loading.
  - A number read with no type to say what it is (a tag `c:3`) is a boxed Float, as Java's is.
- `ContentLoader.setTemporaryMapper` takes, by type, `{ n = length, [id + 1] = content }`.
- The save format: `SaveVersion`, `Save1` to `Save13` and the legacy readers, `SaveIO`, `SaveMeta`, `MapIO`, `Map`, `Maps`
  and the preview loaders. `tests/savefiles.luau` has what their specs share, a headless game with the content loaded
  and files of its own first of all. What proves them, each made by a method of `VectorsSaves.java`:

  | Vectors | Spec | What |
  | --- | --- | --- |
  | `save-files.json` | `BundledMaps1` to `8` (`tests/bundledmaps.luau`) | all 120 of upstream's maps and old saves: every region written after a load, after a second one, and once played |
  | `save-scenes.json`, `save-broken.json` | `SaveVersion` | 24 built worlds, and 160 damaged saves |
  | `save-versions.json` | `SaveVersions` | versions 3, 6 and 12, which no file is left of, and each reader on the others' files |
  | `save-steps.json` | `SaveIO` | saving and loading by file: backups, broken and missing files, playing a map |
  | `save-maps.json` | `Map` | what a map says of itself, and the order maps sort in |
  | `save-list.json` | `Maps` | the list of maps, the next one to play, imports and previews |
  | `save-previews.json` | `MapIO` | maps' pictures |
  | `save-slots.json` | `Saves` | a client's saves: slots, playtime, autosaving, pictures, importing, what a client keeps of itself, and which save is which sector's |

  Some checks take seconds a file, so the specs take a sample: a second load and a play of every eighth file
  (`AGAIN`, `PLAYED`), and the pictures of every seventh (`EVERY`). Set those to 1 to check every file, as was done when
  they were written.
- `game/Saves`. `Control` makes one, saves the game that is played as it closes, and saves a new one under its map's name
  and the date; `Logic.sectorCapture` saves the sector on a client. A host that knows the device's language and time zone
  sets `Saves.dateFormat` and `Saves.nameFormat`, which are English and UTC without one.
- An array with nulls in it has its length as `n` (`Json`), and `InputHandler.controlGroups` is one. `Saves.spec` stands in
  for the planets' generators, which would draw the planet anew.
- In saves, the port differs from Java in this only: a patch from before patches had names is named by its text and not
  at random, and `Reads` raises an `IOException` without a `RuntimeException` around it (`savefiles.plainCauses`).
  Content-keyed sets have another order in every run of Java, so the comparison sorts them.

## Next

1. `World.loadSector`, with the `world` lane. `MapIO`, `SaveIO` and `Maps` are ready for it.
2. `lane/saves-05-editor-data`: `mindustry/editor/data`, and what the editor has besides dialogs (`MapObjectivesCanvas`,
   what `MapEditor` and `EditorRenderer` lack). It starts from `lane/ui-11-displays`, and each screen is a `Case` of the
   ui lane's `VectorsUiScreens`.
3. `NetworkIO`'s worlds, on top of `lane/production-06-saves`.

`Schematic` and `Schematics` went to `liquids`.

## Needs

- A host: `Vars.init()` makes `Vars.maps` but doesn't load it, as it can't know whether there are files. Upstream's
  calls `maps.load()` last. A host calls `Vars.maps:load()` once `Core.files` finds `maps/default/`.
- `arc`: `ui/dialogs/BaseDialog`. `ui`: `FileChooser`, `HandCursorListener`, and `UI`'s `showConfirm`, `showInfo`,
  `showInfoFade`, `showErrorMessage`, `showException`, `showTextInput` and `loadAnd`. `editor/data` calls them all.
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
