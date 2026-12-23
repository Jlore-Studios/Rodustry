# Lane: units

See [LANES.md](../LANES.md). Java's vectors for this lane come from `tools/extract/VectorsUnits.java`, into
`data/upstream/vectors/units-*.json`.

## Done

1. **`lane/units-01-weapons`: weapons at work.** `WeaponMount`, `UnitController` and `BuildPlan` in full. `Weapon`'s
   update, shoot, bullet, bulletRotation and handleBullet, and the five `type/weapons`' overrides. They stay partial for
   what other lanes own (Needs) and for drawing.
   - Proof: every unit type's own weapons fire for 90 ticks from a unit that moves at random, and 240 weapons of every
     kind, made from random fields, for 60 (`WeaponVectors.spec`). Each tick's mounts, bullets, effects, statuses, heals
     and draws from `Mathf.rand` are held to Java's to the bit. Plans of a fifth of the blocks are too.
   - 68 mutants fail their specs. One can't: `lastReload > half` as `>=`. The tick that lands on half flips the sides,
     so the side check already stops the next one.

## Decisions

- **Names that clash with a field** (CLAUDE.md, rule 3): `Weapon`'s protected `shoot` and `bullet` are `shootUnit` and
  `bulletUnit`. A controller's `unit(Unit)` is `setUnit(unit)`, and its `unit()` is the field `unit`. A bullet's
  `rotation(float)` and `rotation()` are called as `setRotation` and `getRotation`.
- **`instanceof` an entity interface** reads the entity's `components` table (`components.BulletComp == true`), as the
  entities lane's classes give it.
- **Sounds are nil** (LICENSES.md) and play nothing, but the random pitch Java draws for each is still drawn, so
  `Mathf.rand` stays in step with Java's.
- **A dumped weapon's `mountType`** is a lambda the dump can only mark: `UnitType.init` gives it its class's `newMount`.

## Next

2. `WeaponsComp` as a mixin, once the entity base (`lane/entities-01-base`) is green.
3. The abilities' unit behavior, then `UnitType`'s: create, spawn, the controllers, stances, payload queries, sense.
4. `Weather` with `WeatherState`, then drawing with the view lane's `Draw`.

## Needs

- **bullets:** `Units` (closestTarget, invalidateTarget, closest, findAllyTile) for the weapons' findTarget and
  checkTarget; `Predict.intercept` for predictTarget; `BulletType.create` in its 14-argument form (owner, shooter, team,
  x, y, angle, damage, velocityScl, lifetimeScl, data, mover, aimX, aimY, target); `setRotation` and `getRotation` on a
  bullet.
- **entities:** `Groups.bullet` for the point defense weapons' findTarget. `Effect.at` and `Effect.shake` still error, and
  every shot calls both; headless, Java's do nothing.
- **ai:** `MissileAI`: a missile's bullets take its shooter (`Weapon.bulletUnit`).

## Open problems

- Making a unit draws from `Mathf.rand` (`resupplyTime = Mathf.random(10f)`), so a vector must seed it after making one.
