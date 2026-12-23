# Lane: defense

See [LANES.md](../LANES.md). It owns `world/blocks/defense` and `world/blocks/defense/turrets`.

## Done

`lane/defense-01-buildings`: the building classes of every block in `world/blocks/defense` but `BuildTurret`: walls,
shielded walls, thrusters, doors, automatic doors, mines, radars, menders, overdrive and regen projectors, shockwave
towers, base shields, force projectors and the target dummy.

- `tools/extract/VectorsDefense.java` drives each one in Java, tick by tick, into
  `data/upstream/vectors/defense-buildings.json`. `DefenseVectors.spec.luau` replays it on the port's own Building and
  compares every row bit for bit: state, effects, sounds, bullets made, bytes written, and `Mathf.rand` at the end.
- Parity scenarios `defense-support` and `defense-doors`, both pending on what other lanes bring (Needs). In a scratch
  copy with those pieces put in, both agreed with Java on every sample.

`lane/defense-02-turrets`: the building classes of `BaseTurret`, `ReloadTurret`, `Turret`, `ItemTurret`, `LiquidTurret`
and `PowerTurret`, and which unit each turret and bullet prefers (`Blocks.sorts`, `BulletType.unitSort`).

- `tools/extract/VectorsDefenseTurrets.java` drives turrets against foes that move around them, into
  `data/upstream/vectors/defense-turrets.json`. `turrets/TurretVectors.spec.luau` replays it, on the port's own `Units`,
  `Predict` and `Fires`.
- `tests/defensereplay.luau` holds the probes both specs share, and `tests/turretreplay.luau` the turrets': the gunner
  that stands in for a turret's unit, the foes, the rows of state.

`lane/defense-03-beams`: the building classes of `LaserTurret`, `ContinuousTurret`, `ContinuousLiquidTurret`,
`PayloadAmmoTurret`, `PointDefenseTurret`, `TractorBeamTurret` and `BuildTurret`. Every block of the lane has its
building now.

- `tools/extract/VectorsDefenseBeams.java` drives them, into `data/upstream/vectors/defense-beams.json`, and
  `turrets/BeamVectors.spec.luau` replays it. `BuildTurret` runs on the port's own `Build` and `Units`, with a stand-in
  for the unit that builds.
- What mutating these files leaves alive in `BuildTurret`: marking it a `ControlBlock`, clearing what it follows a second
  time, and giving its unit a place and a team that it already has.

## Conventions and decisions

- Sounds are nil in the content, so a sound that a building plays is skipped when nil, but the random pitch upstream
  draws for it is still drawn.
- `RegenProjector` keeps the last update's id as two halves, since upstream's is a `long`.
- Drawing errors as "not yet ported (rendering)".
- `PayloadAmmoTurret` fires its payloads in the order of a Java map keyed by address, so a run's order is its own. The
  vectors set the order on both sides.
- `with(...)` in the vector spec stands in for a module another lane hasn't landed. While it is missing, the test asserts
  that the port says so. It uses the real module by itself once that lands.
- The dump marks every `UnitSorts` function alike, so `Blocks.sorts` sets the ones that aren't `closest`, by hand from
  `Blocks.java`. The vectors hold every turret's and bullet's to Java's.

## Next

1. The blocks' drawing, with `view`'s `Drawf` and drawers.
2. Take `pending` off the turret parity scenarios as units land, and write a blast door that units open.
3. `BuildTurret`'s unit type is written on `lane/entities-04-unitcomp`. When it lands, keep that branch's `init` and
   `afterPatch` and this lane's building.

## Needs

- units: `UnitType.create`. A turret makes itself a unit (`UnitTypes.block`), so none can be built in a world until then,
  and every turret scenario waits for it. `BuildTurret` also needs `BuilderComp` on that unit.
- game: `FogControl` (on `lane/game-03-universe`): a radar's scan errors without it, and `defense-support` waits for it.
- pathfinding: `Vars.pathfinder` made where Java's `Vars.init()` makes it, for `defense-doors`.

## Open problems

None known. Mutating the building code leaves survivors only where the change can't show (`>` for `>=` on a random
float, a parent constructor that does nothing yet), in how often some effects show, and in what only a client does.

## Running the tests in a cloud container

`lune run tests/run --jobs 4` keeps four processes that each grow past 3 GB, and the container kills one. Run each spec
in a process of its own, four at a time (`lune run tests/run <name>` under `xargs -P 4`).
