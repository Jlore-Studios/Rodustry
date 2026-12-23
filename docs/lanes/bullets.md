# Lane: bullets

See [LANES.md](../LANES.md). Java's side of every spec here is `tools/extract/VectorsBullets.java`, which boots the game
headless and writes `data/upstream/vectors/bullets-<name>.json`.

## Done

- **Slice 1, `lane/bullets-01-status`** (contains `lane/entities-01-base`): StatusComp, ShieldComp, StatusEffect's
  runtime half, the base effects' reactions, `Damage.applyArmor`. Random sequences of effects, damage, floors and
  updates on a dagger, its whole state compared to the bit after each step.

## Next

1. Area damage: Predict, Units, Damage, Fires, Puddles, FireComp, PuddleComp and their entities, then CellLiquid's
   spread.
2. BulletComp, the Bullet entity, BulletType's runtime (create, update, hit, frags, homing), Lightning.
3. The bullet subclasses' behavior and `content/Bullets`.

## Needs

- `entities`: UnitComp and the unit assemblies. Until then the specs put the comps on a small test unit.
- `view`: what a client's effects and sounds do.

## Decisions

- `Vars.headless` stays false by default, as upstream's. The simulation is a server's, so whatever runs a world sets it.
  On a headless server `Effect.at`, `create` and `shake` do nothing. On a client they error until `view` ports them. Their
  arguments are evaluated either way, since some draw random numbers.
- A pooled `StatusEntry` keeps its multipliers when it is freed: upstream's isn't Poolable, so nothing resets it.
- `ShieldComp.damage(amount, withEffect)` goes to HealthComp's, since upstream's replaces only `damage(amount)`.

## Mutants that change nothing

`StatusComp`: the Seq's starting capacity, `size > 0` before a loop over the entries, `time < 10` (10 / 10 is 1), the
color's alpha past 1, the value (not the key) in `abstract`, and `statusSpeed`'s inner roundings (dividing by 8 is
exact). `ShieldComp`: `shieldAlpha < 0` at 0, and the shield's comparison when it breaks, since it is always 0 there.
`StatusEffect`: the rounding of a product by -1 or 0.5.

## In a cloud container

Maven Central sometimes answers 404 for a jar that exists, and Gradle remembers it. If the Java tests can't resolve one,
fetch it with curl into a local Maven folder and name that folder in an init script under `~/.gradle/init.d`. Don't use
`--refresh-dependencies`: it asks for everything again.
