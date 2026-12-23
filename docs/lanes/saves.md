# Lane: saves

See [LANES.md](../LANES.md).

## Done

- `tools/extract/run.sh` runs every `Vectors*.java`. This lane's vectors are in `tools/extract/VectorsSaves.java`.
- `Zlib.deflate` writes the bytes Java's Deflater does at every level (its header names the one case left). So a save,
  a map or a schematic can be compared with Java's whole, compressed.
- The container: `SaveFileReader` (regions, chunks, legacy chunks, string maps, `customChunk`), `SaveOptions`,
  `SaveReadState`, `MapException`. `LegacyIO` is partial: `readServers` waits for the UI's `JoinDialog.Server`.
- An exception the container wraps is a `Throwable` with its cause. `Throwable.of` makes one of a raised string.
- `TypeIO`, partial: everything but what its header lists. 917 calls match Java's (`save-types.json`). Two modules hold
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

## Next

1. `SaveVersion` and every version, then `SaveIO` and `MapIO`, with `SaveMeta` and `Map`. `world`'s
   `lane/world-02-building-behavior` has Tile's writes and World's map load.
2. `Schematic` and `Schematics`, `Maps`, `game/Saves`.
3. With `world`: every built-in map loads, and a save round-trips byte for byte.
4. `TypeIO`'s missing paths, as the lanes below land.

## Needs

- `entities`: `Groups` and `EntityMapping`, for `TypeIO` to find a unit, a player or an entity by its id. `EntityIO` can
  call `TypeIO` now. It tells units, players and bullets by `components` (`UnitComp`, `PlayerComp`, `BulletComp`,
  `BlockUnitComp`).
- `world`, `power`, `systems` and any lane whose buildings have a config:
  - `config()` returns arrays through `JavaArray.of("Point2", ...)`: an empty one has no type otherwise, and
    `writeObject` errors on it.
  - A config or a value read from a save can be a boxed `JavaNumber`. Read it with `JavaNumber.toDouble`, and ask
    `JavaNumber.instanceOf` where Java asks `instanceof Number`.
  - Where Java calls `TypeIO.writeObject` with a `double` (`LogicBlock`), call `TypeIO.writeObjectDouble`.
- `view`: `PlanetParams` (`Rules.planetBackground`) and `SoundControl.findMusic` (`MusicContainer.get`).
- `ai`: `LogicAI`, `CommandAI`, `AssemblerAI` and `GroundAI`. `systems`: `LMarkerControl`. Both for `TypeIO`.

## Open problems

- `Effect.get(id)` finds none of the game's effects: `ContentData` keeps them out of `Effect.all`. `TypeIO.readEffect`
  reads `ContentData.effects()` instead.
- Java writes the class of a number whose type nothing says, even one the game set itself (`{class: java.lang.Integer,
  value: 1}`). `JsonIO` writes it for a boxed number only, and a plain one bare.
