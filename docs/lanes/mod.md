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
  - Bytes, sockets, streams and server lists are skipped as `net-transport`.
  - `Pattern` errors as not yet ported on `\p` with Unicode properties, `\X`, `\N`, `\G` and the flags `u`, `U`, `x`.

- **Slice 6, the server** (`lane/mod-06-server`): remote calls, `Net`'s rules, `NetServer`, the chat of `NetClient`,
  `NetworkIO`'s assets, `Version`:
  - `net-calls.json` is what upstream's annotation processor made of every `@Remote` method: who may call it, whether it
    runs here too, to whom it goes. `lune run tools/calls generate` turns it into `src/core/gen/CallData.luau`, which is
    never edited by hand.
  - `src/core/gen/Remote.luau` does what the generated `Call` and packets do, from that data. `Call.luau` ends in
    `Remote.wrap(Call)`: a call that has no function of its own there runs its class's method, found by path, and one
    whose class isn't ported errors. A lane that ports a `@Remote` method needs to add nothing to `Call.luau`. A spec
    that wants to see a call instead replaces it in `Remote.runs`.
  - A packet is a table, `{ call = "sendMessage", message = ... }`, with the fields of Java's. Of a call with overloads, an
    overload after the first says `overload = 2`. A host's connection gets it in `send(packet, reliable)` and turns it
    into a remote; what arrives goes to `Net.handleServerReceived` or `handleClientReceived`, which check it as Java does.
    A stream arrives whole, as bytes, in `sendStream(kind, bytes)`.
  - `net-server.json` is eight random scripts on Java's own `NetServer`, some 6,800 steps: clients connect, join, chat,
    vote, ask for admin actions and leave. `NetServer.spec` replays them and compares every packet, event and log line.
    To add a case, add to `SAID`, `VOTES` or the operations in `VectorsNet.java`, and look at how often it occurs.
  - After a change to `VectorsNet.java`, compare its output under other hashes too, as for `VectorsMod.java`.
  - `NetServer.Player` is `gen/Player` once that is ported; a spec puts its stand-in there.

- **Slice 7, achievements and small files** (`lane/mod-07-services`): `service/`, `FileTree`, `PerfCounter`,
  `WorldReloader`, `ModListing` (partial: it waits for `ModsDialog`):
  - `GameService` keeps nothing, as upstream's own does. A host extends it to keep what a player earns (`isAchieved`,
    `completeAchievement`, `getStat`, `setStat`), puts it in `Vars.service` and calls `init()`. Until then `GameService.current()` is upstream's own. Its player is
    `Vars.player`. Without one, only the rules that ask for a player earn nothing.
  - `service.json` (`VectorsService.java`) is 16 random games on Java's own service, 11,200 steps with real blocks and
    sectors. An achievement that only comes of several things in a row has a scene in `aScene`.
  - `PerfCounter.nanos` is for a host to put a clock in. The core has none, so a counter reads 0 until then.

- **Slice 8, the client** (`lane/mod-08-client`): all of `NetClient`, `NetServer.clientSnapshot` and `Net.showError`.
  - `tools/extract/VectorsClient.java` runs 12 random scripts of 300 steps on Java's own `NetClient`, whose interface,
    connection and input only write down what they are asked (`net-client.json`), and 8 of 250 on what a server makes of
    a client's snapshots, with real units on a real world (`net-client-snapshots.json`). To add an operation, add it to
    `next()` and `act()`, and to `ops` in the spec.
  - `NetClient.randomBytes` is the host's to give. A client's usid proves to a server that it is the admin it says it is,
    so one made of the simulation's own randomness, which others could work out, won't do: without it, joining a server
    for the first time errors.
  - `NetClient`'s header lists what a host's `Vars.ui`, `Vars.platform` and `Vars.control.input` need.
  - A spec that ends with units in the world clears `Groups` before `keep` takes `Vars.content` away.

- **Slice 9, a pack's images** (`lane/mod-09-packs`): `DataImagePacker`, all of `DataManager`, and what the parser and the
  patcher still left to other lanes (a unit's example unit, schematics, icons, sounds and music by file name):
  - `tools/extract/VectorsImages.java` holds them to Java: `images-packer.json` is 12 random runs of 24 steps on a
    `DataImagePacker` with real pixels, `images-content.json` the sprites of a pack's new content, `images-values.json`
    what the parser reads by name on a client. `tests/images.luau` makes the same test images as the Java side.
  - Upstream's `unload` leaves its regions in `Core.atlas`, and so does the port.
  - `SoundControl.findMusic` finds a mod's music file, so `SoundControl` is now whole.

- **Slice 10, the mods** (`lane/mod-10-mods`): all of `Mods` for mods that are data, and `ContentLoader`'s mod errors:
  - It is what upstream's own `Mods` does with `Vars.skipModCode` true, so Java runs the same case. A mod with classes or
    scripts loads without them. `Mods`' header lists what only code needs, which isn't here.
  - `Vars.init()` makes `Vars.mods` and loads it from `Vars.modDirectory` where the host has settings with a data
    directory, and makes `Vars.tree` if the host hasn't. A host then calls `Vars.mods:loadContent()` between
    `createBaseContent()` and `content:init()`, and on a client `Vars.mods:loadAsync()` once the atlas is there.
  - `tools/extract/VectorsMods.java` (with `VectorsImages.java`): `mods-runs.json` is 48 random data directories, each 16
    steps of loading, importing, removing, switching on and off and saving; `mods-sprites.json` is `loadAsync` with an
    atlas of made-up pages, compared to the pixel; `mods-colors.json` is `loadColors`.
  - `tools/extract/VectorsModsDialogs.java` (with `VectorsUiStyles.java` and `VectorsUiScreens.java`):
    `mods-dialogs.json` is what a client is told of errors and missing dependencies, as whole trees and drawing.
  - Java lists two pieces of one mod with errors in the order of their identity hashes, so a vector has one per mod.
  - `GenericModTest` and `ModTestAllure` download a mod of a third party, whose repository is gone. `ModPack.spec` asserts
    the same of a pack of our own.
  - `UnlockableContent.instanceOf(x)` is `Content`'s and true of any content: use `Obj.instanceOf(x, UnlockableContent)`.
    `Log`'s `@` prints an enum constant as `[]`: pass its `name`.
  - A module that listens as it loads (`Mods` now does) must be in `api/Host`'s list, and a spec's `Events.clear()` gives
    such listeners back (`tests/globals.luau`).

- **Slice 11, the mods' dialogs** (`lane/mod-11-mod-browser`): `ModsDialog`, `ModBrowserDialog`, all of `ModListing`, and nulls
  in arrays:
  - `tools/extract/VectorsModBrowser.java` runs upstream's own dialogs with a made-up GitHub (`mods-browser.json`): whole
    trees, drawing, requests, toasts and what is imported. `ModsDialog.spec` and `ModBrowserDialog.spec` share
    the cases, by `tests/modsdialogs.luau`.
  - A Luau array that holds a Java array with nulls has `n`, its length (as `table.pack`). One without `n` has none.
    `UnitType.targetFlags` is the only one of upstream's content. `DataPatcher` reads and writes them (`lengthOf`,
    `setAt`), and `ContentData`, `FlyingAI` and the content check know them.

- **Slice 12, content packs of the API** (`lane/mod-12-packs`): `src/api/Packs`, `src/view/PackSprites` and
  [API.md](../API.md)'s "Packs":
  - A pack is a JSON text and not a Luau table: patches are done in order and content is numbered in order, and `pairs()` has
    none. So a pack gives the same game on every machine.
  - It becomes upstream's own data assets (`ContentAsset`, `PatchAsset`), which `NetworkIO` already sends with a world and
    a save already keeps. Nothing new goes over the wire.
  - Upstream loads a map whose assets have errors and lists them. `createWorld` refuses, since there is no editor to show
    them in. What upstream only warns of, `world:packs()` tells.
  - The planets are checked twice: a pack for other planets isn't loaded, and upstream drops a patch whose
    `requiredPlanets` lacks the rules' planet. For that the option `planets` now sets `rules.planet`: the one planet, or
    the sun for several, as upstream's rules dialog does for all of them.

- **Slice 13, faster specs** (`lane/mod-13-specs`): `ModsDialog.spec` made the game's content for each of its 67 cases, which
  took most of its time. `tests/modsdialogs.luau` makes it once and gives each case a copy, and there are two specs, one
  per dialog. A spec that needs the content in many tests does well to keep what `Vars.init()` and `createBaseContent()`
  made, as `savefiles.inGame` does: `Vars.init()` again would forget the stances.
  - **A slip in it, `b6928de9`:** renaming a local of `Drill.getDrillTime` with a sed expression turned its `/` into `//`,
    so a drill with a multiplier lost its fraction. The replacement ran on that one line of that one file: the commit
    changes no other code. The drill's spec didn't notice because its only multiplied time was 400 / 2, which is whole
    either way, and because I hadn't run it: the filter I gave `tests/run` matched only the purity spec. The drill and
    the beam drill now have a multiplier that doesn't divide the time evenly, which fails with `//`. After a
    replacement by pattern, read the diff, and check the "N specs" line for the specs meant.

- **Slice 14, what a new instance has** (`lane/mod-14-defaults`): `VectorsModDefaults.java` makes one of each class a pack can
  name (379 of them, by a constructor of no arguments or of a name), and writes its fields, and what `init()` and
  `postInit()` change of them. `Defaults.spec` holds the port to all of it; its KNOWN lists what may differ, and why.
  - `tools/content/parity.luau` compares the class of an object in a field too, here and in the content check, and
    finds a field that gave its name to a method (`targetField`) by itself.
  - Found and fixed: a plan of a `UnitFactory` or a `UnitAssembler` without a time had none, not 0; a pack's
    `PayloadMassDriver` had no transfer effect and would have failed as it fired.
  - `Effect.all` is one list, as upstream's: the dump's effects, then what inits and packs make. Before, a pack's effect
    had the id of one of the game's, so `TypeIO.readEffect` gave another effect. `registerCreatedEffect` is gone.
    `Host` drops a pack's effects with its game, so every machine gives the next pack's the same ids.
  - HANDOFF.md's open problem about a constructor that makes other content is settled by this: `MassDriver` makes its
    bolt, and what the base content's constructors make is dropped for the dump's when `ContentData.finish` ends.
- **Slice 15, a second reading** (`lane/mod-15-second-reading`): every Java file of the lane read again next to its module,
  with `core/NetServer`, `NetClient`, `FileTree`, `PerfCounter` and `Version`. What differed, each now fixed and tested:
  - `ContentParser`: a unit with a `template` and no `type` lost its template's constructor (a missile's unit was a plain
    one). `VectorsMod` now writes the classes of the unit, its controller and its AI. A path of only slashes, and an
    object or a field that isn't there, fail with Java's messages.
  - `ContentParser.spec` checks the other way round too: a field of a pack's new content that Java doesn't list as changed
    has to be what the port's constructor gives it.
  - `Mods`: a mod's internal name was lowered as ASCII only (`Äther МОД`). `VectorsMods` has such a name now. A mod file
    without a name fails to import with Java's message.
  - `Net.connect` and `NetServer.openServer` take an `IOException` of any class, and no other exception. `Net` has
    `handleException`, for a provider to call. `Throwable.isIOException` knows the classes of `java.net` and
    `java.nio.channels`.
  - `Administration.isAdmin` without a usid is false. It was true for an admin who has none saved, where Java throws.
- **Found on train/1223-1700, for other lanes** (each fails there without slice 14;
  `lane/units-15-second-reading` has newer versions of all three specs):
  - `Damage.spec`, "an explosion has its limits" and the random worlds: `Damage.dynamicExplosion` now makes fireballs with
    `Call.createBullet`, and the spec counts them in `Bullets.fireball.createNet` (world, entities).
  - `WeaponVectors.spec`: `Weapon.update` turns a continuous weapon's bullet with `rotation(angle)`, and the spec's
    `Probe` has `rotation` as a number (units, entities).
  - `ApplicationTests`' `allPayloadBlockTest`, when it runs after `DefenseVectors.spec` in one process: that spec puts its
    own `UnitCargoLoader.unitTetherBlockSpawned` in, and `Call` seems to keep the first one it finds (defense).

## Next

Nothing of its own is left on the lane's list, and its files have been read twice against Java. What is under Needs waits
for other lanes.

## For api

What slice 12 changed in `src/api`:

- `Packs.luau` is new. `init.luau` has `readPack` and the types `PackInfo`, `Pack` and `Sprite`.
- `World.luau`: the option `packs`, the method `packs()`, and in `start` the packs load right after `host:reset`, before
  the rules are set, with `rules.planet` set before them. `allowPlanets` takes planets, not names.
- `Host.leave` unloads `Vars.state.data`, or the content would keep a pack's changes after the world.
- To join it with `lane/api-14-presets`: `startMap` takes all of the above. A mode's rounds need more, since each one
  begins with `logic:reset()`, which unloads the packs: call `Packs.load(options.packs)` again after it, before the mode
  makes its map. `Packs.load` makes new assets each time, so that is all. Until then refuse `packs` for those modes, as
  `map` and `planets` are.

## For the server (bullets)

There are two kinds of pack. `roblox/server/Packs` has the Roblox assets that show content there already is. The API's have
new content, and changes, as data. They meet in the sprites. There is one `ContentFilter`, the server's
(`roblox/server/ContentFilter`): the API's packs only ask whether a world allows one of the pack's planets, once, as it
starts, and sort nothing by a sprite's name.

To have an API pack in a world:

- `Rounds` returns `packs = { text, ... }` with a round's options. Where the texts come from is the place's to say: a
  `StringValue` or a ModuleScript that returns one. `Rodustry.readPack(text)` checks one as the server starts, so that a bad
  pack is left out there and doesn't stop a round.
- What `world:packs()` lists fits `server/Packs`' `Pack` as it is (`name`, `planets`, `sprites`), so its list can go behind
  the same remote, for as long as the world lasts. It holds only what the world's planets allow. Give `ContentFilter.new()`
  a new start in a world with packs: it lists the content's names once, and `dp-` ones come and go.
- On the client, `PackSprites.add(Core.atlas, pack.sprites)` beside `assets:add(pack.sprites)`, and the function it returns
  as the world goes. The content finds its sprites even if they come after the world.
- A pack's texts (`localizedName`, `description`) are the place's own. If players may write packs, those go through
  `Texts` before `createWorld`, since the world's bytes go to everyone.

## Needs

- For `Http`, from the entities lane: Java's `getContentLength()` is -1 for a length over the largest int, or one that isn't
  decimal digits. The port's `tonumber(length) or -1` takes `0x10` and `1e3`.

- For a host (api lane): it makes `Vars.net` with a provider, `Vars.netServer` and `Vars.logic`, sets `Version`, and gives
  the settings upstream's defaults (`Vars.loadSettings`: `blocksync` is true), or no block snapshots go out. On a
  client it makes `Vars.netClient` too, and gives `NetClient.randomBytes`.

## Open problems

- A Luau number doesn't say whether Java's is an `Integer` or a `Float`. Where `Json` knows no type for one, Java writes
  `{class: java.lang.Integer, value: 1}` and the port writes `1`. It reads back as the same number. A whole number that a
  float doesn't hold (a time in milliseconds) writes its class as Java does, or it would read back as another number.
- Java's `null` and a field the port doesn't set yet are both nil. So `ContentParser.checkNullFields` takes a nil for
  Java's null only where upstream's constructor leaves one (`ClassData`'s `nulls`), or the JSON gave null.
