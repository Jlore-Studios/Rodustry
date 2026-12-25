# Rodustry: instructions for agents

Rodustry ports Mindustry (Java) to Luau for Roblox. This repository is public and GPL-3.0. [docs/PLAN.md](docs/PLAN.md)
is the plan: the ground rules and the milestones M0 to M17, in order. [HANDOFF.md](HANDOFF.md) says where the work
stands: read it first, and keep it current.

## Rules

1. **License.** Every Luau file starts with `--!strict` (other `--!` directives may follow), then its header.
   A file translated from upstream:
   `-- Rodustry: derived from Mindustry <upstream path> at v160.8 (GPL-3.0, Anuke and contributors).`
   `-- Translated to Luau by Jlore Studios, <YYYY-MM-DD>. Changes: <one line>.`
   An Arc file says `derived from Arc <path> at 7445105cd2 (Apache-2.0, Anuke and contributors).` instead.
   An original file: `-- Rodustry: original file (GPL-3.0).` `tests/Headers.spec.luau` enforces all of this.
   If the upstream file carries its own copyright notice (some Arc files do: libGDX's, TimSort's), copy that notice
   verbatim under these two lines. Never commit upstream source. It lives in `upstream/`, fetched by
   `tools/fetch-upstream.sh`. [LICENSES.md](LICENSES.md) says which upstream assets may be used. Of the
   sounds and the music only the files whose entry in `data/sounds/terms.json` says yes, and no audio file is ever committed.
2. **Purity.** `src/core`, `src/view`, `src/net` and `src/api` never touch Roblox, the clock or an unseeded random
   source. That means no `game`, `workspace`, `script`, `Instance`, `Enum`, `task`, `tick`, `time`, `delay`, `os.time`,
   `os.clock`, `DateTime`, `wait`, `math.random` or `Random`. Randomness goes through the ported `Rand`, seeded from
   world state. Three checks enforce it: `tests/Purity.spec.luau`, selene's plain-Luau std, and luau-lsp's standard
   platform. The scan bans these names as identifiers, so a local or a parameter can't take one (Time.run's `delay`
   is `delayTicks`). A field can (`state.tick`, `{ tick = 0 }`, `{ tick: number }`). The same seed and the same
   intents must give the same state hash.
3. **Translate, don't redesign.** Keep upstream's names and structure, one Luau module per Java file, at the path
   upstream's gives it, so a reader can diff a module against its Java file. `core/src/mindustry/core/Logic.java` is
   `src/core/core/Logic.luau`. `arc-core/src/arc/util/Time.java` is `src/core/arc/util/Time.luau`. An upstream test,
   `tests/src/test/java/ApplicationTests.java`, is `tests/upstream/mindustry/ApplicationTests.spec.luau`, with each
   test under its Java name. The tracker checks these paths. Java semantics to watch (helpers in `src/core/java/`):
   - `float` is 32-bit and Luau's numbers are doubles. Arc's math (`Mathf` and its kin) rounds every float step with
     `Num.f32`, and its specs hold it to Java's results bit for bit. Elsewhere, `Num.f32` rounds where a test shows
     upstream's rounding matters, and parity compares with tolerances. Java's `(int)` cast of a float is `Num.toInt`,
     and `Math.min` and `Math.max` of floats are `Num.min` and `Num.max` (NaN and -0 behave as Java's do).
   - Integer `/` and `%` truncate toward zero, where Luau's `//` and `%` floor. Use `Num.idiv` and `Num.imod`.
   - `int` wraps at 32 bits. Use `Num.int32`. A `long` is two unsigned 32-bit halves, passed as `hi, lo`: `Long`.
   - Overloads that differ only in argument types get distinct names: the float one keeps upstream's, the int one
     takes an `Int` suffix (`Rand.random` and `Rand.randomInt`), a long one `Long` and a boolean one `Bool`. A double
     overload is the float one. Overloads that differ in arity are optional arguments. Overloads by an object's class
     (a Vec2, any other Position) are one method that tells them apart as it runs (Vec2's header says how). Where
     the types are an object's or a function's, the renamed one takes its parameter's Java type as a suffix
     (`Seq.remove(T)` and `Seq.removeBoolf`, `Seq.removeInt` for `remove(int)`), and a parameter of a generic type
     `T` always gets its own name, since a `T` can be a function or a collection. The module's header lists its
     renames. A Java method named for a Luau keyword (`and`, `or`, `not`, `end`, `repeat`, `until`, `then`, `in`)
     takes its parameter's type as a suffix the same way (`Bits.andBits`), and one without a parameter a trailing
     underscore (`SnapshotSeq.end_`).
   - A method can't share its name with a field in a Luau table. In a content class the field keeps its name, which
     the content dump uses, and the method takes `get` or `is` (`Liquid.getBarColor` for `barColor()`,
     `UnlockableContent.isUnlocked` for `unlocked()`). Elsewhere the field takes a `Field` suffix
     (`OrderedMap.keysField`).
   - `equals`, `hashCode`, `toString` and `compareTo` on a value of any type are `Obj`'s: Java's rules for strings,
     numbers and booleans, and the class's own method or identity for the rest.
   - A Java `Iterable` iterates as `for _, item in x`: its `__iter` yields the item second (`Seq` yields its index
     first). `x instanceof Seq` is `Seq.instanceOf(x)`; a subclass's metatable is its parent class.
   - A Java array is a Luau array, from 1: Java's `a[i]` is `a[i + 1]`, and every index a method takes or returns stays
     Java's, from 0. A varargs parameter (`T...`) is a Luau array too: a call that passes separate values wraps them,
     `addAll({a, b, c})`. Only methods that exist to make an array or a collection of their arguments (`Seq.with`,
     `Structs.arr`) take Luau varargs.
   - A functional interface (`Cons`, `Floatc2`) is a Luau function. An interface's default methods live in its module,
     and a class that implements it copies the ones it doesn't define (`Vec2.angleTo = Position.angleTo`).
   - Java has no trouble with classes that use each other. A Luau module can't require one that is still loading, so
     the one that needs the other only inside a method requires it there, on first use (Vec2's `Angles`). A method that
     runs often keeps the module in a local (`Planet`'s `Sector()`): in Lune each `require` takes 15 µs or more, even of
     a module that is loaded.
   - An enum is a frozen table of `JavaEnum.value(name, ordinal)` constants. Never iterate it with `pairs()`: use
     `JavaEnum.values`.
   - A class is a table that is its instances' metatable (`Foo.new`, `Foo.method(self: Foo)`). An event class is
     also how `Events` keys its listeners. Statics are module fields: `Vars.state`, `Time.delta`.
   - Java is 0-based. Keep 0-based indices in anything saved, sent or packed.
   - Never let behavior depend on `pairs()` order.
4. **Numbers.** Every rules number comes from upstream content (`data/upstream/`) or a named constant in a config
   module.
5. **Tests are the definition of done.** A milestone is done when its ported upstream tests, its specs and its parity
   scenarios pass in CI. Never skip, weaken or delete a test to get green.
6. **Requires** are relative strings (`require("./Mathf")`), which Lune and Roblox both resolve. In an `init.luau`,
   `./` means the folder's parent; use `@self/child` for the folder's own children. The Roblox layer may require by
   Instance when it reaches into `ReplicatedStorage`.
7. **Style.** `--!strict` everywhere. `--!native` on hot modules once a benchmark shows it helps. No per-tick table
   allocation in hot loops: use buffers. The pure layers take no third-party dependencies.

## Commands

```sh
sh tools/install-tools.sh && . tools/env.sh     # the pinned toolchain (rokit.toml) on PATH
sh tools/fetch-upstream.sh                       # Mindustry v160.8 and Arc into upstream/
lune run tests/run [Name ...] [--jobs 4]         # the tests, --jobs that many processes at once (CI: test)
stylua --check src roblox tests tools bench            # CI: format
selene src tests tools bench && (cd roblox && selene .)   # CI: lint
luau-lsp analyze --platform standard src         # CI: types, for the pure layers
rojo sourcemap demo.project.json -o sourcemap.json && luau-lsp analyze --platform roblox \
  --definitions=@roblox=.tools/globalTypes.d.luau --sourcemap sourcemap.json roblox   # CI: types, for roblox/
rojo build demo.project.json -o build/RodustryDemo.rbxl                                # CI: build
lune run bench                                   # CI: bench. A tick's time and the worlds' hashes (bench/README.md)
lune run tools/tracker check                     # CI: tracker (needs upstream/); `report` after editing port/status.json
lune run tools/parity check                      # the port against parity/expected/ (also in tests/run)
sh tools/parity/run.sh                           # CI: parity. Java's digests into parity/expected/, then check (JDK 21)
sh tools/extract/run.sh                          # CI: content. The content dump into data/upstream/content (JDK 21)
lune run tools/content generate                  # the dump as Luau data modules, src/core/content/data (after extract)
lune run tools/content parity                    # the content check (also in tests/run), its pending list in port/
```

`tools/upstream-test.sh` runs Rodustry's Java classes inside upstream's own tests module. The extractor, the test
vectors (`tools/extract/Vectors.java`, into `data/upstream/vectors/`) and the parity runner use it. Maven Central
sometimes refuses a burst of downloads with 429; the script retries those.

Read JSON with numbers in it through `tools/json.luau`, not Lune's `serde`. serde can read a double one unit in the
last place off, and the specs compare Java's numbers to the bit.

In a cloud container, `cd roblox && selene .` can fail: selene downloads Roblox's API dump with its own TLS roots,
and a container's proxy certificate isn't among them. CI's runners have no such proxy, so CI runs that lint. Give it
the dump that the branch `selene-roblox-std` keeps, once in a container, and it lints there too:

```sh
mkdir -p ~/.cache/selene
curl -fsSL https://raw.githubusercontent.com/Jlore-Studios/Rodustry/selene-roblox-std/roblox.yml -o ~/.cache/selene/roblox.yml
(cd roblox && selene .)
```

## The tracker

`port/status.json` lists every in-scope upstream file with a status. In scope are Mindustry's `core/src/mindustry`, its
tests, `tests/src/test/java`, and its dedicated server, `server/src`, and Arc's `arc-core/src/arc`, its tests,
`arc-core/test`, its g3d extension, `extensions/g3d/src/arc` (a core dependency: `Sector`'s `Plane` lives there), its
flabel extension, `extensions/flabel/src/arc` (`GameOverDialog`'s labels), and its headless backend,
`backends/backend-headless`, which the server runs on (both go to `src/api`). The statuses:

- `todo`
- `partial`: started. It has a `luau`, whose header's `Changes:` says "partial: <what it has>", and the module marks
  what it lacks "Not yet ported".
- `ported`: has a `luau`.
- `tested`: has a `luau` and `tests`.
- `replaced`: has a `by`.
- `skip`: has one of the reasons in `tools/tracker/lib.luau`.

A partial port must error on a path it can't take yet (Logic's `notPorted`), never quietly diverge. When you change a
file's port, set its entry in the same change, then run `lune run tools/tracker report` to regenerate
`PORT_STATUS.md`. Part 1 is done when nothing is `todo` or `partial`.

## Working

- One milestone, or one slice of one, per pull request into `main`. Merge only when every check is green. Turn on
  auto-merge once it's ready.
- Commit each step as it goes green. Push at checkpoints: a cloud container's unpushed work dies with it.
- Before you stop, or when the usage limit is near: finish the step in hand, push, and update HANDOFF.md (what's
  done, what's next, open problems).
- Ask the person only for: a license question the audit (M1) can't settle, a blocked network host, repository
  settings, or a Hex PvP or Tower Defense design choice docs/PLAN.md doesn't make.
