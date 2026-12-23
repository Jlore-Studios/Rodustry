# Lane: arc

See [LANES.md](../LANES.md).

## Done

- **arc-01, util and the application.** `Core`, `Application`, `ApplicationListener`, `ApplicationCore`,
  `MockApplication`; `Time`'s clocks, `Timer`, `Timekeeper`, `Ratekeeper`, `TaskQueue`; `OS`, `Threads`; `I18NBundle`,
  `TextFormatter`, `PropertiesUtils`; `CommandHandler`, `Scaling`. In `src/core/java`: the readers and writers, `Locale`,
  `NumberFormat`, `MessageFormat`, `ExecutorService`.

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
- **OS** is a Linux server with one core until a host calls `OS.setProps`.

## Next

1. arc-02, files and settings: `Fi`, `ZipFi`, `Files`, `MockFiles`, `Settings`, `MockSettings`; exact `parseFloat` for
   `Jval`; the capital sigma in `Strings`.
2. arc-03, `Json`'s reading and writing of objects by their fields, and `Reflect`. It needs each class's fields, names and
   types, in order; `Rules` and the objectives need it.
3. arc-04, input, `Graphics`, audio as ids, assets.
4. arc-05, `scene` and `util/viewport`: port what logic uses, and settle the rest with the ui lane.

## Needs

Nothing now.

## Open problems

- `ConstructBlock` (blocks) still errors on `Time.millis`, which there now is. `Host.frame` (api) can run
  `Core.app`'s posted tasks, which it calls not yet ported.
