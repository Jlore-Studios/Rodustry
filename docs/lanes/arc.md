# Lane: arc

See [LANES.md](../LANES.md).

## Done

- **arc-01, util and the application.** `Core`, `Application`, `ApplicationListener`, `ApplicationCore`,
  `MockApplication`; `Time`'s clocks, `Timer`, `Timekeeper`, `Ratekeeper`, `TaskQueue`; `OS`, `Threads`; `I18NBundle`,
  `TextFormatter`, `PropertiesUtils`; `CommandHandler`, `Scaling`. In `src/core/java`: the readers and writers, `Locale`,
  `NumberFormat`, `MessageFormat`, `ExecutorService`.
- **arc-02, files and settings.** `Files`, `Fi` (all but `writePng`), `ZipFi`, `MockFiles`, `Settings`, `MockSettings`,
  `Streams.copyString`. In `src/core/java`: `File`, `FileSystem`, the file streams, `OutputStreamWriter`, `ZipFile`,
  `HashMap`; `Zlib` and `InflaterInputStream` now give what comes before a damaged part, and refuse the codes zlib does.

- **arc-03, input and `Graphics`.** All of `arc/input`, `Input`, `MockInput`, `MockGraphics`, `Angles.mouseAngle`, and
  `Graphics` but for the cursors made from a `Pixmap`.

Decisions other lanes meet:

- **The clock.** `Time.millis()` and `Time.nanos()` tell simulated time, what `Time.updateGlobal()` has counted at 60
  ticks a second, so replays agree. A host calls `Time.updateGlobal()` every frame as well as `Time.update()`
  (`Application.defaultUpdate` does), and may call `Time.setMillis(epoch)` once, as it starts. Both are plain numbers
  and start thirty days past 0.
- **Core.** `Core.app`, `Core.settings`, `Core.atlas` and the rest are nil until a host or a test sets them. Read them as
  `Core.x` each time. `Core.bundle` is an empty bundle until then, as Java's.
- **An application** is a class whose metatable is `Application`, with `getListeners`, `getType`, `post` and `exit`. The
  api lane's host makes the real one. A listener's metatable is `ApplicationListener`, or it copies the defaults.
- **Threads.** An executor runs a task where it's submitted, and its Future is done. `Threads.thread` and `daemon` error:
  a loop on a thread needs a place in the main loop.
- **Timer** posts tasks through `Core.app` as its listeners update, so nothing runs without an application that keeps its
  listeners (`MockApplication` doesn't).
- **Files.** `java/File` works on `FileSystem.current`, a table of eight functions, in memory until a host sets its own.
  A host's bundled assets are its `resource(path)`: what a classpath or an internal `Fi` finds. A test that writes files
  sets `FileSystem.current = FileSystem.memory()` and puts the old one back.
  Java leaves a folder's order to the disk. In memory it's by name, so a copy or a move of a folder that fails partway
  always stops at the same file: the error names that one, and the children before it are left copied. A host's own file
  system should list by name too. The vectors' Java lists by name as well (`ByName` in `VectorsArc.java`).
- **Settings.** `Core.settings` is nil until a host or a test sets `Settings.new()` or `MockSettings.new()`. A plain
  number keeps the type its setting has; a new one is an Integer, a Long if it doesn't fit, or a Float if it isn't whole.
  To pick, use `putInt`, `putFloat`, or `put` with a `JavaNumber`.
- **Input and Graphics** are abstract classes: a host inherits `Input` and `Graphics`, and their headers list what it
  defines. It sends its events to `Core.input:getInputMultiplexer()` and calls `getKeyboard():postUpdate()` after each
  frame. Event times are on `Time.nanos()`'s clock. A `KeyCode`'s own name is `name` and its display name `value`; the
  constant `end` is `KeyCode["end"]`. `Graphics.clear` calls the host's `clearBuffer(r, g, b, a)`, which isn't upstream's.
- **HashMap** is for the few of upstream's whose order shows. Everything else keeps a table or an `ObjectMap`.
- **OS** is a Linux server with one core until a host calls `OS.setProps`.

## Next

1. arc-04, audio as ids, assets. (The mod lane has done `Json`'s fields; `Reflect` is left to settle.)
2. Leftovers: `Strings`' capital sigma, an exact `parseFloat` for `Jval`, a `Reader` or a `Fi` as `Json`'s and `Jval`'s
   input (after the mod lane's `Json` lands).
3. arc-05, `scene` and `util/viewport`: port what logic uses, and settle the rest with the ui lane.

## Needs

- `Pixmap` (view), for `Graphics.newCursor`, and `PixmapIO`, for `Fi.writePng`.

## Open problems

- `ConstructBlock` (blocks) still errors on `Time.millis`, which there now is. `Host.frame` (api) can run
  `Core.app`'s posted tasks, which it calls not yet ported.
- These can now use `Core.graphics`, which they call not yet ported: `EntityGroup.fixedUpdate` and `Logic`'s `state.tick`.
- These can now use `Core.settings`, which they call not yet ported: `TechTree`, `Logic.manualSave`, `Planet`, `Sector`,
  `UnitType` and `LegacyIO`.
- A `HashMap` with nine keys in one bucket of a table of 64 or more errors: Java turns it into a tree there.
