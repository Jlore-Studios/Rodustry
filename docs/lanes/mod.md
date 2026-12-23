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
  `mod-assets.json`. Files are Arc's `Fi`, in memory unless a host sets `FileSystem.current`.

- **mod-03 parser.** `ContentParser`, `DataBundleLoader`, `MapLocales`, `TeamEntry`, `ErrorContent`, `Publishable`,
  `ContentType.contentClass`:
  - `mod-parser.json` holds the parser to Java. It is some 40 packs, each run on a copy of the base content, with the
    warnings, errors, listeners and every field that differs from what the constructor sets. To add a case, add a pack to
    `PACKS` in `VectorsMod.java`. An unquoted string in Hjson runs to the end of its line, so quote them.
  - `ContentParser.spec`'s `PENDING` names what still waits for another lane, and fails when that lands: take it out.
  - `VectorsMod.java` uses `ContentDump.java`, so run both:
    `RODUSTRY_OUT=<dir> sh tools/upstream-test.sh tools/extract/ContentDump.java tools/extract/VectorsMod.java`.

- **mod-04 patcher.** `DataPatcher`, `DataManager` (`GameState.data`), the data classes of `Mods`, `ContentLoader`'s
  `remove`, `removeLast` and mod names, upstream's `PatcherTests` and `DataAssetTests`:
  - `mod-patches.json` holds the patcher to Java: some 40 cases, each applied to the base game and unapplied, with the
    warnings, what changed, and what upstream itself leaves changed. To add one, add it to `PATCHES`. The base game is
    made new before them, since the parser's packs edit it.
  - `tests/patches.luau` starts a headless game for a spec and puts back what is global: attributes, tech trees, the
    atlas, entities, the patcher's parser. The tech trees are statics nothing clears, and a pack's `parent` is found by
    name, so without it a node lands in the first tree the process made.
  - A map keyed by content is in the order of identity hashes, which one machine repeats and another doesn't. After a
    change to `VectorsMod.java`, compare its output under other hashes too: run it with
    `JAVA_TOOL_OPTIONS="-XX:+UnlockExperimentalVMOptions -XX:hashCode=0"`, then 2 and 3.
  - "Not yet ported" passes through every catch in the patcher, so it is never a warning on the patch.

- **Slice 5, the server's administration** (`lane/mod-05-net`): `Administration`, `NetConnection`, `Packets` (the reasons
  and the connect packets' fields), `ValidateException`, and `java/Pattern`, which is java.util.regex for name bans.
  - `tools/extract/VectorsNet.java` runs a random script of 3,200 operations on Java's `Administration` under four
    configs; `Administration.spec` replays it. `tests/players.luau` has the stand-in players and connections.
  - A packet is a table, `{ call = "sendMessage", ... }`, that `gen/Call.luau` gives a connection's `send`. A host turns
    it into a remote. Bytes, sockets, streams and server lists are skipped as `net-transport`.
  - `Pattern` errors as not yet ported on `\p` with Unicode properties, `\X`, `\N`, `\G` and the flags `u`, `U`, `x`.

## Next

1. A dump of what each class's constructor sets, from Java, to hold the port's `new()` to: a pack's new content starts
   from those, and the content dump only shows upstream's own content. Known gaps: a turret's `drawer`, `MassDriver`'s
   bolt.
2. `NetServer`'s rules (connecting, commands, votes, snapshots, admin requests), then `WorldReloader`, `NetworkIO`,
   `service/`, and the `core/` files no other lane owns.

## Needs

- For the patcher, from the units lane: `UnitType.init`'s example unit. Until it sets `sample`, patching one of the 21
  units it makes naval or gives legs errors (`NEEDS_SAMPLE` in `DataPatcher`). From the entities lane: `LegsUnit`,
  `MechUnit` and `TankUnit`, for the two checks `PatcherTests.unitType` and `DataAssetTests.basicUnit` still leave out:
  each asserts the error it gets now, so it fails when they land.

- For `DataManager`, from the view lane: what `DataImagePacker` draws with (`PixmapIO`, `MultiPacker`). Sounds wait for
  their license.

- For the parser: `Objectives` (game), `ParticleEffect` and its kin (view), `FileMapGenerator` and `AsteroidGenerator`
  (maps), `SpawnGroup.read` with legacy unit names (game, saves), `Loadouts` and `Schematics`, the AI types (ai), the
  entity classes that a unit's `type` names (entities). Each is found by its module's path, so nothing here changes.

- For `net/`, from the entities lane: `Player`. Until it lands, the specs use `tests/players.luau`'s.

## Open problems

- A Luau number doesn't say whether Java's is an `Integer` or a `Float`. Where `Json` knows no type for one, Java writes
  `{class: java.lang.Integer, value: 1}` and the port writes `1`. It reads back as the same number. A whole number that a
  float doesn't hold (a time in milliseconds) writes its class as Java does, or it would read back as another number.
- Java's `null` and a field the port doesn't set yet are both nil. So `ContentParser.checkNullFields` takes a nil for
  Java's null only where upstream's constructor leaves one (`ClassData`'s `nulls`), or the JSON gave null.
