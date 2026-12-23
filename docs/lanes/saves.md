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

## Next

1. `SaveVersion` and every version, then `SaveIO` and `MapIO`, with `SaveMeta` and `Map`.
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
- `world`: `ContentLoader.setTemporaryMapper`, and `World`'s loading calls, for `SaveVersion`.
- `arc`: `Json`'s field reflection (`readFields`, `writeFields`, `setElementType`), for `JsonIO`, `SaveMeta` and rules.
- `game`: the whole of `Rules`, for `JsonIO`.
- `ai`: `LogicAI`, `CommandAI`, `AssemblerAI` and `GroundAI`. `systems`: `LMarkerControl`. Both for `TypeIO`.

## Open problems

- `Effect.get(id)` finds none of the game's effects: `ContentData` keeps them out of `Effect.all`. `TypeIO.readEffect`
  reads `ContentData.effects()` instead.
