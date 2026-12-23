# Lane: bullets

See [LANES.md](../LANES.md). Java's side of every spec here is `tools/extract/VectorsBullets.java`, which boots the game
headless and writes `data/upstream/vectors/bullets-<name>.json`.

## Done

- **Slice 1, `lane/bullets-01-status`** (contains `lane/entities-01-base`): StatusComp, ShieldComp, StatusEffect's
  runtime half, the base effects' reactions, `Damage.applyArmor`. Random sequences of effects, damage, floors and
  updates on a dagger, its whole state compared to the bit after each step.
- **Slice 2, `lane/bullets-02-damage`** (contains slice 1, `lane/game-01-rules` and `lane/entities-02-async`): Predict,
  Units, Damage (all but what a bullet does along a line), Fires, Puddles, their comps and entities, CellLiquid's spread,
  `Liquid.willBoil` and `TeamData.tree()`. Random worlds of units and buildings are damaged and searched, and random
  liquids poured and fires lit, with everything compared to the bit after each step.
- **Slice 3, `lane/bullets-03-bullets`** (contains slice 2): BulletComp and the Bullet entity, `BulletType`'s runtime
  (`create`, `update`, `hit`, frags, homing, splash), `MultiBulletType`, `Lightning`, and what a bullet does along a line in
  `Damage`. Random bullet types are shot at random worlds and stepped, and every bullet, unit, building and the random
  source are compared to the bit after each step (`bullets-flight`, `bullets-lines`).
- **Slice 4, `lane/bullets-04-kinds`** (contains slice 3): what each kind of bullet does. 17 kinds are shot at random
  worlds with random fields, and the effects they ask for are logged on both sides, so where and in what order each one
  shows is compared too (`bullets-kinds`). Its first row holds what every kind's constructor sets.
  `bullets-strikes` has one bullet on one shielded unit, and the damage and range a type says it has.
  In whole worlds: mass drivers and `liquid-reactions`, `reactor-thorium` and `reactor-neoplasia` in `parity/` agree.
- **Slice 5, `lane/bullets-05-drawing`** (contains slice 4): every `load`, `draw`, `drawTrail`, `drawParts` and `drawLight`
  of a bullet, a client's trails, what fires and puddles draw, and the effect a status shows. Java draws each kind at random
  ages, and `BulletDrawing.spec` holds each sprite's place, size, layer and color to it (`bullets-drawn`).
  It also adds `bullets-aimed` (a point among units, a rail through a row, liquids on fires) and `bullets-bolts` (a mass
  driver's bolt arriving, or bursting with its load), which the kinds' mutation run asked for.
- **Slice 6, `lane/bullets-06-units`** (contains slice 5): bullets that are units, and bullets that leave units behind.
  `bullets-spawns` flies 180 of them on real units, shot by a unit, a turret or no one. A server's `Call.unitSpawn`.
  Every search is on the game's own `BlockIndexer`. The entities lane ported `spawnUnit` at the same time (#193), line for
  line the same: one copy is left, with both lanes' specs.

## Next

Nothing is left: every file this lane owns is `tested`, no path of theirs errors as not yet ported, and all 132 parity
scenarios agree. A difference that a later scenario or a playtest finds in these files is this lane's to fix.

## Decisions

- `Vars.headless` stays false by default, as upstream's. The simulation is a server's, so whatever runs a world sets it.
  The `view` lane's `Effect` also makes nothing while `Vars.renderer` is nil. An effect's arguments are evaluated either
  way, since some draw random numbers.
- A pooled `StatusEntry` keeps its multipliers when it is freed: upstream's isn't Poolable, so nothing resets it.
- `ShieldComp.damage(amount, withEffect)` goes to HealthComp's, since upstream's replaces only `damage(amount)`.
- A module that can only be required on first use is kept in a local after it. Under Lune a `require` of a loaded module
  still takes about 0.2 ms, so one on a path that runs each tick is most of that path's time: keeping `Team`'s made a spec
  that steps worlds several times faster.
- `Damage.dynamicExplosion`'s overloads are told apart by whether the argument after `damage` is a boolean.
- `BulletType.create` is one method for upstream's nine: it tells them apart by how many arguments a call passes, so a call
  passes a trailing nil where Java's passes a null. The longest is `createFull`, which is what `MultiBulletType` overrides.
- `init()` and `init(bullet)`, `hit(b)` and `hit(b, x, y, frags)` are one method each. An override takes the optional
  arguments too. Upstream's `removed(bullet)` is `onRemoved`.
- `Lightning.lastSeed` is a field of the module, so a parity run or a spec can start its lightning where Java's did.
- A `MassDriverBolt` with frags or a splash never ends in upstream: `hit` calls `despawned`, which hits again. No bolt has
  either, and the port keeps it so.
- A freed entity takes its next ID as it is freed, so a spec that compares IDs starts with empty pools: flush them with
  `Groups.updatePooling()`, then `Pools.clear()`.
- What the base game has no liquid, block or unit for (a liquid with particles) is tested on a changed one, put back after.

## Mutants that change nothing

`StatusComp`: the Seq's starting capacity, `size > 0` before a loop over the entries, `time < 10` (10 / 10 is 1), the
color's alpha past 1, the value (not the key) in `abstract`, and `statusSpeed`'s inner roundings (dividing by 8 is
exact). `ShieldComp`: `shieldAlpha < 0` at 0, and the shield's comparison when it breaks, since it is always 0 there.
`StatusEffect`: the rounding of a product by -1 or 0.5.

`Predict`: the linear solution, which upstream's quad works out and never returns (kept as it is), and roundings of a
product by a power of 2. `Fires`, `Puddles`, `FireComp`, `PuddleComp`: `>` or `>=` at a threshold no liquid sits on, and
roundings of a half or an eighth. `Damage`: `>` or `<=` where both sides give the same number, and roundings of a half or
a quarter.

`Units`: roundings of a search's rectangle, which only has to be big enough, and `cdist` and `cpriority` before the first
unit is found. `Damage.tileDamage`: the clamp of a tile a hundred outside the world, and a step's direction when it doesn't
step.

`BulletComp`: the logic processor's sensed values round once or twice alike, and a raycast's step when it doesn't step.
`Damage.collideLine` and `linecast`: roundings of a segment's end.

The kinds of bullet: roundings whose product is exact or lands on the same float; `MassDriverBolt`'s loop from the second
item, since copper neither burns nor blasts; `LiquidBulletType`'s signs of the four neighbors, which are symmetric;
`PointBulletType`'s starting `cdist` and `RailBulletType`'s starting length past the first hit, which nothing reads. The
drawing: `ContinuousLaserBulletType`'s 1 past the fade, which is clamped to 1, `LaserBulletType`'s side angle by -1 or 1,
and roundings, since Java's draws are written with four decimals.

Bullets that are units: `EmpBulletType`'s roundings of whole numbers and of the healed share. `BulletType`'s roundings in
`estimateDPS` and of a frag's angle, of a place a unit is then set to, a `cachedDps` of 0 against -1, and a
`missileAccelTime` between 0 and 1, which no unit has. The rest of the drawing:
`BulletComp.draw`'s last `Draw.reset()`, which follows draws that reset, and a liquid's light at the edge of its alpha.

## In a cloud container

Maven Central sometimes answers 404 for a jar that exists, and Gradle remembers it. If the Java tests can't resolve one,
fetch it with curl into a local Maven folder and name that folder in an init script under `~/.gradle/init.d`. Don't use
`--refresh-dependencies`: it asks for everything again.
