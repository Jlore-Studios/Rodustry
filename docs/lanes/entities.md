# Lane: entities

See [LANES.md](../LANES.md) and [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md), which is the design this lane follows.

## Done

- **Slice 1, `lane/entities-01-base`:** the assembler (`EntityProcess`, `EntityIO`), `Groups`, `EntityGroup`,
  `EntityCollisions`, and the comps that don't need a unit type: Entity, Pos, Vel, Hitbox, Physics, Rot, Draw, Damage,
  Owner, Shielder, Child, Timed, TimedKill, Items, Sync, Health, Timer, EffectState. Classes: `EffectState`, `PosTeam`,
  `PowerGraphUpdater`.
  Java's side is `tools/extract/VectorsEntities.java`. `lune run tools/entity-comps check` says whether
  `data/entities/comps.json` is what upstream declares.
- **Slice 2, `lane/entities-02-async`:** `async/` whole. Processes run in `AsyncCore.begin()`, without threads.
  `getAvoidance()` is a buffer of i32. Physics' random directions are seeded by the layer's number.

## Next

1. The unit comps this lane owns (Unit, Builder, Miner, Mech, Legs, Tank, Crawl, Segment, Payload, BlockUnit, the
   movement and tether comps), then the unit assemblies and `EntityMapping`.
2. PlayerComp, DecalComp, WorldLabelComp, LaunchCoreComp and their classes.

Things to know when writing them:

- The generated update order for units is velocity first, then comps by name. `data/entities/classes.json` has it for
  every class. A unit's class needs ShieldComp and StatusComp (`bullets`) and WeaponsComp (`units`).
- `UnitComp.set(UnitType, ...)` shares its name with PosComp's `set`, so it needs its own (`setUnitType`). `heal(amount)`
  in UnitComp replaces nothing: it runs after HealthComp's, and must ignore a `heal()` without an amount.
- Bullet's `reset` leaves `team`, since its initializer is an object. Fire's draws its random fields in name order.

## Needs

- `saves`: TypeIO, for `read`, `write`, `readSync` and `writeSync` in `EntityIO`.
- `world`: `Tile.setBlock`, `setFloor` and `changed`, so specs can build a world through them (`tests/entities.luau`
  sets the fields meanwhile), and the Building methods that comps call.
- `view`: `EntityGroup.draw` and `fixedUpdate` need a camera and frames.
- `mod`: `Vars.netClient`, for what a client does when a synced entity is removed.

## Open problems

- For `liquids`: `ConsumeItems.spec`'s ConsumeItemExplode test fails after some other specs when only part of the suite
  runs (`main` does it too), because a spec before it leaves state behind. In CI's order it passes.
- The 70th unit, BuildTurret's, is made with the units: `ContentLoader.spec`'s unit count settles with it.
- `Vars.headless` is false, though the port's simulation is a server's. Whoever ports `Effect.create` and `at`
  decides it with `view`.
