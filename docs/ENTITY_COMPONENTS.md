# Entity components: how Mindustry's generated entities become Luau modules

The M4/M9 design decision for the entity component system. Read this before porting any entity or component.

Mindustry generates its entity classes from `entities/comp/*Comp.java` with an annotation processor
(`annotations/.../entity/EntityProcess.java`, plus `EntityIO.java` for I/O). Luau has no annotation processing and
no Java here runs it, so the port does at translation time what the processor does at build time, by these rules.
Nothing below changes Java's semantics; it only fixes where each piece lives.

## What the processor does (the contract this note mirrors)

- A `*Comp` interface with `@Component` lists fields and default methods. The processor generates a `*c`
  interface with getters and setters for every public non-static non-private field without `@Import`, plus the
  comp's methods. Fields keep their initializers and transience.
- `@Component(base = true)` also generates a base class holding every public field of the comp and its
  dependencies, and implementing their interfaces. A comp whose own `@EntityDef` names its interface needs no
  separate base: the generated class becomes the base itself (e.g. `BuildingComp` is the `Building` entity).
- An `@EntityDef` lists the `*c` interfaces of one entity (a base unit type like `Unitc`, or a content field like
  `UnitTypes.mace`). The processor generates one class per def with the union of the comps' fields and the merged
  methods of all comps, resolved exactly so (EntityProcess, method merge):
  - one implementation wins as written;
  - several implementations with any `@Replace`, or several non-void ones, keep exactly one: the highest
    `@MethodPriority` first, then `@Replace`, then the most dependencies; a tie is a porting error, as Java errors;
  - several void implementations with no `@Replace` all run, in `@MethodPriority` order then comp-name order;
  - `@InternalImpl` is skipped; a single abstract or native method must be implemented;
  - `add` and `remove` also maintain every group index; `read`, `write`, `readSync`, `writeSync`,
    `readSyncManual`, `writeSyncManual`, `interpolate`, `snapSync` and `snapInterpolation` get their bodies from
    `EntityIO`, over the entity's fields.
- I/O (`EntityIO`) writes a short revision, then every non-transient non-static non-final field that lacks
  `@NoSync` (sync) or `@NoSerialize` (saves), in name order; reading branches on the stored revision and throws on
  an unknown one. The exact revision tables are committed upstream, so the port never guesses them:
  `annotations/src/main/resources/revisions/<Entity>/<n>.json` (field name, Java type, size) and
  `annotations/src/main/resources/classids.properties` (entity name to save id).
- Groups (`EntityGroup`), pooling (`Pools`), the update loop and `EntityMapping` are simulation machinery.

## Where each piece lives in Luau

- Every `entities/comp/XComp.java` becomes `src/core/entities/comp/XComp.luau`, one module per file: the comp's
  fields as a `fields` table of defaults, and its methods as functions taking the entity first. `@Import` fields
  hold no storage of their own; they read the listed comp's field. `@ReadOnly` fields get no setter.
  `@SyncField` and `@SyncLocal` interpolation fields, `readSync`/`writeSync` and the snap/interpolate methods wait
  for M9 (plan section 16 skips net-transport; the sync logic itself ports then). `genio = false` entities keep
  their hand-written `writeBase`/`readBase`/`writeAll`/`readAll`/`write`/`read` verbatim (e.g. `BuildingComp`).
- Every entity class becomes one module under `src/core/entities/`: `Building`, `Unit`, `Bullet`, `Player`,
  `EffectState`, `Puddle`, `Fire`, `Decal`, `WorldLabel`, `PowerGraphUpdater`, `LaunchCore`, `LaunchPayload`.
  Per-type unit classes with the same comp set share one module: all plain-`Unitc` types are `Unit`,
  all-`Unitc`-plus-`Mechc` types are `UnitMech`, and so on, one module per distinct `@EntityDef` comp set; the
  `UnitType` on each instance says which content it is. This collapses classes Java generates identically (same
  comps, same methods, same I/O) without changing any behavior; pooling still separates by type.
- An entity module lists its comp mixins explicitly, in dependency order, and writes each merged method out: the
  winning implementation, or every void implementation chained in priority then comp-name order. A comment on each
  merged method names the winning comp (and the losers, when there were several). Ties are porting errors.
- Entity I/O reads its field list from `data/upstream/entity-io.json`, extracted from the upstream revision files
  and `classids.properties` by `tools/entity-io.luau` (a Lune script, run by hand like `tools/extract`; the
  extracted file is committed, as the vectors are). A spec replays every upstream revision file against the
  extraction, so a stale extraction fails. `read`/`write` follow the newest revision exactly, including the short
  revision prefix and the unknown-revision error; save bytes stay identical.
- `Groups`, `EntityGroup`, pooling and the update loop are M9 with the unit sim. M4 entities construct from a
  block or type, attach to tiles, and read and write; `add`/`remove` maintain only what M4's world needs.

## Headers and the tracker

- A mixin module's header cites its comp file, as usual. An entity module cites its `@EntityDef`-bearing comp
  (e.g. `BuildingComp.java` for `Building`) and lists the other comps it assembles in a comment below the header.
- The tracker records every `*Comp.java` file against its mixin module, with the usual statuses, and lists
  the entity assemblies the mixin ships in under `also` (e.g. the `BuildingComp` entry names
  `src/core/entities/Building.luau`). Generated interfaces (`*c`) get no entries (pure build artifacts). An
  entity module's header cites its `@EntityDef`-bearing comp and lists the assembled comps in a comment below.

## Staging

- Step 3 (this note, now): the decision above. Nothing is ported yet.
- Step 4, first slice: `tools/entity-io.luau` with its spec and the committed extraction, and the `Building` base
  with tile attach/detach, `read`/`write` against its revision, and the content filters saves use. That slice
  unblocks saves; it ports no AI, no groups, no pooling, no sync.
- Step 4, rest: the content classes, the world, and the map and save formats, which build on the first slice.
- M9: the rest of the entities and their behavior methods, then groups, pooling, the update loop and sync,
  following this same note.

## What this note does not decide

- Anonymous per-block building subclasses (flagged by the content dump, PLAN M2) are ported per case in M4, as
  named subclasses next to their blocks; nothing here changes that.
- `PosTeamDef` and the other non-comp annotations are read per file at port time; they need no model decision.
