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

## A block's building class

Java declares a block's building as an inner class (`Conveyor.ConveyorBuild`), and `Block.initBuilding` finds it by
reflection. Here:

- **Where.** In the block's own module, below the block: `Conveyor.ConveyorBuild`, under its Java name. The module
  names it once more as `Conveyor.buildClass`, which is what `Block` looks for.
- **What.** A class table whose metatable is its parent building class: `Building`, or another block's
  (`Turret.TurretBuild`). It holds only what the Java class declares; the rest is inherited.
- **Fields.** `construct(self, block)` calls the parent's `construct`, then sets the class's fields. Set every field
  Java declares, also one with no initializer (`0`, `false`), since a missing one reads as nil arithmetic later. The
  parameter `block` is Java's outer instance, for initializers that use it. `self.block` isn't set until `create`.
- **The outer block.** In a method, a bare name Java finds in the outer class (`speed`) is `self.block.speed`.
- **How Block makes it.** `block:newBuilding()` takes the first `buildClass` up the block's class chain, or `Building`
  if there is none, and runs its `construct`. A class whose Java version declares a building that isn't ported errors,
  `not yet ported (ConveyorBuild)`, and never falls back to its parent's. `src/core/world/BuildClasses.luau` knows
  which do; porting a building doesn't change that list.
- **Calls.** `self:method()` for a call Java dispatches, `Parent.method(self)` for `super.method()`. Never call
  `BuildingComp.method(self)` from a building: it would skip an override.
- **Names.** Methods keep their Java names. A field that shares its name with a method takes the `Field` suffix:
  `timer(index, ticks)` reads `timerField`, and a class's own `warmup`, `progress`, `totalProgress`, `heat` or
  `efficiencyScale` field beside the method is `warmupField` and so on. A getter that only returns its field
  (`team()`, `health()`, `dead()`, `timeScale()`) is a read of the field.
- **`instanceof`.** `Building.instanceOf(other, Conveyor.ConveyorBuild)`. For an interface `I` (`HeatBlock`, `Ranged`,
  `ControlBlock`), the class sets `XBuild[I] = true`, keyed by the interface's module, and the test is
  `build[I] == true`. It copies the interface's default methods as usual.
- **Saves.** `write(write)`, `read(read, revision)` and `version()` are overridden per class, the parent's called first
  where Java calls `super`.

```luau
local ExampleBlock = setmetatable({}, Block)
ExampleBlock.__index = ExampleBlock
-- construct and new, as in every block: self.speed = f32(0.5)

-- Java's ExampleBlock.ExampleBuild.
local ExampleBuild = setmetatable({}, Building)
ExampleBuild.__index = ExampleBuild
ExampleBlock.ExampleBuild = ExampleBuild
ExampleBlock.buildClass = ExampleBuild

function ExampleBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
end

function ExampleBuild.updateTile(self: any)
	self.progressField = f32(self.progressField + f32(self:edelta() * self.block.speed))
	if self.items:total() > 0 and self:timer(self.block.timerDump, self.block.dumpTime) then
		self:dump()
	end
end

function ExampleBuild.acceptItem(self: any, _source: any, item: any): boolean
	return self.items:get(item) < self:getMaximumAccepted(item)
end

function ExampleBuild.progress(self: any): number
	return self.progressField
end
```

### What Building gives it

The fields are `BuildingComp.Fields`: `tile`, `block`, `team`, `x`, `y`, `rotation`, `health`, `maxHealth`, `dead`,
`enabled`, `items`, `liquids`, `power`, `proximity` (a Seq), `cdump`, `efficiency`, `optionalEfficiency`,
`potentialEfficiency`, `timeScale` and the rest under their Java names. `create` makes `items`, `liquids` and `power`
if the block has them; otherwise they are nil.

- **Update.** `update()` runs once a tick. It counts the time scale down, runs `updateConsumption()`, then
  `updateTile()` if the building is enabled or its block has no `noUpdateDisabled`. Override `updateTile`, not `update`.
- **Consumers.** `updateConsumption()` asks `shouldConsume()` and `productionValid()`, then the block's consumers, and
  sets the three efficiencies before `updateTile` runs. Read `self.efficiency`, or `self:edelta()` for work done per
  tick. `consume()` triggers the consumers at the end of a cycle.
- **Items.** A source asks `acceptItem(source, item)`, then calls `handleItem(source, item)`. Units use `acceptStack`,
  `handleStack` and `removeStack`. A building sends with `offload(item)`, `put(item)`, `dump(item?)`,
  `dumpAccumulate(item?)` and `moveForward(item)`; `canDump(to, item)` can refuse a neighbor.
- **Liquids.** `acceptLiquid(source, liquid)`, then `handleLiquid(source, liquid, amount)`. Sending is
  `dumpLiquid(liquid, scaling?, outputDir?)`, `moveLiquid(next, liquid)` and `moveLiquidForward(leaks, liquid)`.
- **Power.** The graph reads `getPowerProduction()`, and a consumer's satisfaction reaches the building through its
  efficiency. `getPowerConnections(out)` and `conductsTo(other)` decide what it joins.
- **Payloads.** `acceptPayload(source, payload)`, `handlePayload(source, payload)`, `getPayload()`, `takePayload()`,
  `movePayload(payload)` and `dumpPayload(payload)`.
- **Proximity and life.** `created`, `placed`, `playerPlaced(config)`, `onProximityAdded`, `onProximityUpdate`,
  `onProximityRemoved`, `onRemoved`, `onDestroyed`, `afterDestroyed`, `pickedUp`, `dropped`, `overwrote(previous)`.
- **Overload names.** `damage(amount, withEffect?)`, `damageTeam(team, amount)` and `damageBullet(bullet, team, amount)`.
  `sense(LAccess)` and `senseContent(content)`; `control` and `controlObject`; `setProp`, `setPropObject` and
  `setPropContent`. `relativeTo` takes a tile, a building or `x, y`, and `nearby` a rotation or `dx, dy`.

**What is there today:** `Building`'s fields, `create`, `init`, `add`, `remove`, the save methods, `timer`, `delta`,
`edelta`, `allowUpdate`, `getPowerProduction`, `getPayloads` and the power-graph methods. The other methods named here
are fixed names whose bodies land in the world lane's next slice. Until then, calling one fails as a missing method, and
`update()` runs none of the above.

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
