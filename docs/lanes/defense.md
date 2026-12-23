# Lane: defense

See [LANES.md](../LANES.md). It owns `world/blocks/defense` and `world/blocks/defense/turrets`.

## Done

`lane/defense-01-buildings`: the building classes of every block in `world/blocks/defense` but `BuildTurret`: walls,
shielded walls, thrusters, doors, automatic doors, mines, radars, menders, overdrive and regen projectors, shockwave
towers, base shields, force projectors and the target dummy.

- `tools/extract/VectorsDefense.java` drives each one in Java, tick by tick, into
  `data/upstream/vectors/defense-buildings.json`. `DefenseVectors.spec.luau` replays it on the port's own Building and
  compares every row bit for bit: state, effects, sounds, bullets made, bytes written, and `Mathf.rand` at the end.
- Parity scenarios `defense-support` and `defense-doors`, both pending. In a scratch copy with the pieces they wait for
  put in (below), both agreed with Java on every sample.

## Conventions and decisions

- Sounds are nil in the content, so a sound that a building plays is skipped when nil, but the random pitch upstream
  draws for it is still drawn.
- `RegenProjector` keeps the last update's id as two halves, since upstream's is a `long`.
- Drawing errors as "not yet ported (rendering)".
- `with(...)` in the vector spec stands in for a module another lane hasn't landed. While it is missing, the test asserts
  that the port says so. It uses the real module by itself once that lands.

## Next

1. `lane/defense-02-turrets`: `BaseTurret`, `ReloadTurret`, `Turret` and each kind of turret, then `BuildTurret`.
2. The turret parity scenarios (`turret-duo` and new ones), and a blast door that units open.
3. The blocks' drawing, once `view`'s `Drawf` and drawers are in.

## Needs

- systems: `Logic.updateEntities()` (a version is on `lane/power-02-proofs`), and `Vars.indexer` and `Vars.pathfinder` made where Java's `Vars.init()` makes them.
  No building updates in a world until then.
- distribution: `PowerSource`'s building (on its branch), for `defense-support`.
- bullets: `Units` (doors, menders' boosts), `Lightning` (surge walls), `BulletType.buildingDamage` and `shieldDamage`.
- game: `FogControl` (on `lane/game-03-universe`): a radar's scan errors without it.
- world: `TeamData.tree()`, for automatic doors.

## Open problems

None known. Mutating the building code leaves survivors only where the change can't show (`>` for `>=` on a random
float, a parent constructor that does nothing yet), in how often some effects show, and in what only a client does.
