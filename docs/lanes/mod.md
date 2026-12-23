# Lane: mod

See [LANES.md](../LANES.md).

## Done

- **mod-01 reflect.** What Java's reflection gives upstream's readers and writers of objects:
  - `tools/extract/VectorsMod.java` dumps every class's kind, superclass, fields (with element and key types and
    annotations), constants and public statics. `lune run tools/classes generate` turns that into
    `src/core/java/ClassData.luau`, which is never edited by hand. A spec fails if it is stale.
  - `src/core/java/Class.luau` is java.lang.Class and Field. It ties a class to the module that ports it by path, so
    a class another lane ports needs no registration.
  - Arc's `Json` reads and writes objects by their fields, held to Java by `mod-json.json`. `JsonIO` (saves lane) can
    build on it: a Luau subclass overrides `resolveClass`, `newInstance`, `readValueKeyed` and the rest.
  - `Throwable.of(caught)` turns what `pcall` caught into the exception Java would have thrown.

- **mod-02 assets.** `ClassMap`, `mod/data`'s assets and `DataAssetCache`, held to Java by
  `mod-assets.json`. The port has no file system, so files are `mod/data/MemoryFi`'s: a tree in memory with the methods
  of Fi that mod code calls. A host can set `Vars.assetCacheDirectory` to an object of its own with the same methods.

- **mod-03 parser.** `ContentParser`, `DataBundleLoader`, `MapLocales`, `TeamEntry`, `ErrorContent`, `Publishable`,
  `ContentType.contentClass`:
  - `mod-parser.json` holds the parser to Java. It is some 40 packs, each run on a copy of the base content, with the
    warnings, errors, listeners and every field that differs from what the constructor sets. To add a case, add a pack to
    `PACKS` in `VectorsMod.java`. An unquoted string in Hjson runs to the end of its line, so quote them.
  - `ContentParser.spec`'s `PENDING` names what still waits for another lane, and fails when that lands: take it out.
  - `VectorsMod.java` uses `ContentDump.java`, so run both:
    `RODUSTRY_OUT=<dir> sh tools/upstream-test.sh tools/extract/ContentDump.java tools/extract/VectorsMod.java`.

## Next

1. A dump of what each class's constructor sets, from Java, to hold the port's `new()` to: a pack's new content starts
   from those, and the content dump only shows upstream's own content. Known gaps: a turret's `drawer`, `MassDriver`'s
   bolt.
2. `DataPatcher`, `DataManager`, `ContentLoader.remove` and its mod names, `Content.isPatchContent`; then upstream's
   `PatcherTests` and `DataAssetTests`.
3. `net/` (`Administration`, votes and `NetServer`'s rules), `service/`, and the `core/` files no other lane owns.

## Needs

- For the arc lane: `Json`'s reading and writing of objects by their fields (its arc-03) is done, in mod-01 (#51), as is
  what `Reflect` would need: `src/core/java/Class.luau`. When arc-02's `Fi` lands, `MemoryFi` goes in favor of it.

- For the parser: `Objectives` (game), `ParticleEffect` and its kin (view), `FileMapGenerator` and `AsteroidGenerator`
  (maps), `SpawnGroup.read` with legacy unit names (game, saves), `Loadouts` and `Schematics`, the AI types (ai), the
  entity classes that a unit's `type` names (entities). Each is found by its module's path, so nothing here changes.

## Open problems

- A Luau number doesn't say whether Java's is an `Integer` or a `Float`. Where `Json` knows no type for one, Java writes
  `{class: java.lang.Integer, value: 1}` and the port writes `1`. It reads back as the same number.
- Java's `null` and a field the port doesn't set yet are both nil. So `ContentParser.checkNullFields` takes a nil for
  Java's null only where upstream's constructor leaves one (`ClassData`'s `nulls`), or the JSON gave null.
