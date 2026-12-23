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
  - `Throwable.ofQualified(caught)` turns what `pcall` caught into the exception Java would have thrown, by its full
    name; `Throwable.of` keeps the name as it was raised.

- **mod-02 assets.** `ClassMap`, `mod/data`'s assets and `DataAssetCache`, held to Java by
  `mod-assets.json`. The port has no file system, so files are `mod/data/MemoryFi`'s: a tree in memory with the methods
  of Fi that mod code calls. A host can set `Vars.assetCacheDirectory` to an object of its own with the same methods.

## Next

1. `DataBundleLoader`.
2. `ContentParser`, with `ContentType.contentClass`, and a dump of each class's constructor defaults from Java to hold
   the port's `new()` to: a pack's new content starts from those, and the content dump only shows upstream's own.
3. `DataPatcher`, `DataManager`, `ContentLoader.remove` and its mod names, `Content.isPatchContent`; then upstream's
   `PatcherTests` and `DataAssetTests`.
4. `net/` (`Administration`, votes and `NetServer`'s rules), `service/`, `type/MapLocales`, `ErrorContent`, `TeamEntry`,
   `Publishable`, and the `core/` files no other lane owns.

## Needs

- For the arc lane: `Json`'s reading and writing of objects by their fields (its arc-03) is done, in mod-01 (#51), as is
  what `Reflect` would need: `src/core/java/Class.luau`. When arc-02's `Fi` lands, `MemoryFi` goes in favor of it.

## Open problems

- A Luau number doesn't say whether Java's is an `Integer` or a `Float`. Where `Json` knows no type for one, Java writes
  `{class: java.lang.Integer, value: 1}` and the port writes `1`. It reads back as the same number.
- Java's `null` and a field the port doesn't set yet are both nil, so `ContentParser.checkNullFields` can't trust a nil.
  The plan: compare with Java's own defaults (step 2's dump) and with what the parse set to null.
