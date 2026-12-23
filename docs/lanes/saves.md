# Lane: saves

See [LANES.md](../LANES.md).

## Done

- `tools/extract/run.sh` runs every `Vectors*.java`. This lane's vectors are in `tools/extract/VectorsSaves.java`.
- `Zlib.deflate` writes the bytes Java's Deflater does at every level (its header names the one case left). So a save,
  a map or a schematic can be compared with Java's whole, compressed.
- The container: `SaveFileReader` (regions, chunks, legacy chunks, string maps, `customChunk`), `SaveOptions`,
  `SaveReadState`, `MapException`. `LegacyIO` is partial: `readServers` waits for the UI's `JoinDialog.Server`.
- An exception the container wraps is a `Throwable` with its cause. `Throwable.of` makes one of a raised string.

## Next

1. `TypeIO`. Decisions:
   - Luau has one number type, and `writeObject` writes an Integer, a Long, a Float and a Double differently. A plain
     number that is an int32 is an Integer. `readObject` returns the others boxed (`src/core/java/JavaNumber.luau`), so
     a value that was read writes back the same.
   - A byte array is a `buffer`. Java's other arrays that `writeObject` takes carry a tag with their type
     (`src/core/java/JavaArray.luau`), since an empty one says nothing about its type.
2. `SaveVersion` and every version, then `SaveIO` and `MapIO`, with `SaveMeta` and `Map`.
3. `Schematic` and `Schematics`, `Maps`, `game/Saves`.
4. With `world`: every built-in map loads, and a save round-trips byte for byte.

## Needs

- `arc`: `Json`'s field reflection (`readFields`, `writeFields`, `setElementType`), for `JsonIO`, `SaveMeta` and rules.
- `game`: the whole of `Rules`, for `JsonIO`.
- `units`: `BuildPlan`, `WeaponMount`. `ai`: the unit controllers. `entities`: `Groups` and the unit entities. All for
  `TypeIO`.
- `world`: `ContentLoader.setTemporaryMapper`, and `World`'s loading calls, for `SaveVersion`.

## Open problems

None.
