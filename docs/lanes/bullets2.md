# Lane: bullets2

See [LANES.md](../LANES.md). Bullets on a server: how they fly, whom and what they hit, damage in circles and lines, lightning, lasers, shields, fires.
The same hits in the same order, by the hashes. What turrets and units look for is the lane `targets`'.

## Measuring

```sh
. tools/env.sh && sh tools/before.sh origin/main
lune run tools/bullets fight                              # what bullets cost in a tick, native as on a server. hex, tower and serpulo too
lune run tools/bullets tools/bullets/heavy counts         # with how often each part runs, which makes the times longer
UNITS=300 TURRETS=400 lune run tools/bullets bench/crowd  # some 500 bullets in the air
lune run bench/pair build/before hex                      # against another checkout, tick by tick. --swap 1 for every second run
lune run bench/pair build/before tools/bullets/heavy      # any scene by its path
lune run tests/run core/entities/Flight core/entities/Bullet EntityCollisions EntityGroup Abilities AbilityVectors Shots
```

`tools/bullets/heavy` is what the bench has none of: large turrets with lasers, arcs, flak and artillery, force projectors, and 26 units with shields of their own.

## Where it went, before

Of a tick on a server, 2026-12-24, native, a container's ms:

| | a tick | bullets | they fly | they hit units | their share |
|---|---|---|---|---|---|
| `fight` | 11.2 | 120 | 0.70 | 0.64 | 12 % |
| `hex` | 21.4 | 375, 531 at most | 1.58 | 1.21 | 13.6 |
| `tower` | 3.9 | 61 | 0.27 | 0.22 | 13 |
| `serpulo` | 22.2 | 50 | 0.29 | 0.21 | 2.4 |
| `crowd`, 800 units | 66 | 559 | 2.85 | 3.13 | 9.4 |

What they look at in a tick, and what comes of it:

| | ask trees of units, before | now | find somebody | hits | look at tiles, before | now |
|---|---|---|---|---|---|---|
| `fight` | 116 | 26.8 | 17 | 9.4 | 107 | 0.2 |
| `hex` | 118, 15 trees each | 7.7 | 4.7 | 2.1 | 304 | 4.6 |
| `tower` | 30 | 5.7 | 3.2 | | | |
| `crowd`, 800 units | 516 | 74.6 | 47 | 21 | 526 | |

A bullet in empty air flew for 1.0 µs, and now for 0.5 (interpreted 2.1 and 1.16).

## Slice 1

- **`src/core/entities/Flight.luau`**: `Groups.bullet:update()` in one loop. A type whose `update` can do nothing isn't asked, and tiles are only looked at for a building that
  isn't passed over. `EntityGroup.fly` is where it hangs; an update with a filter (a client's) goes the old way. What a type does is found out anew in every tick, since a content patch
  may change it, and nothing is kept after the tick.
- **`src/core/entities/UnitSquares.luau`**: for a pass over the bullets every unit's box is put into squares of 32 units. A bullet whose box meets nobody's asks no tree. It takes the place of the
  marks of 64 units that `EntityCollisions` had, which gave up after three hits. After a hit all units are looked at again, since a hit may move them.
- **`LateTree.shield`**: a unit's shield looks at the bullets themselves for one that it can take, and asks the tree only if there are two or more, whose order counts. Before, 26 shields asked
  for 0.9 ms a tick, 8 in 100 of `heavy`.
- **`Intersector.isInRegularPolygon`** says by two circles what needs no corners.

All are held to the way without them by `tests/core/entities/Flight.spec.luau`, on random worlds, to the bit. Of 25 mutations of their conditions all but one fail it, and that
one changes nothing: the shield's own consumer asks for `absorbable` again.

`bench/pair`, interpreted, three runs of each in turn, a container. The hashes are the same. First against the code that has the lane `targets`' first slice (#574) in it, `train/1224-q`, which
is what this gains now. The long ticks are the middle run's, ms:

| | of the time before, three runs | middle | 95 in 100 within | 99 within | middle, against main before #574 |
|---|---|---|---|---|---|
| `hex` | 0.966, 0.968, 0.976 | 0.968 | 69.2, now 65.0 | 79.0, now 77.7 | 0.940 |
| `fight` | 0.965, 0.982, 0.998 | 0.982 | 29.5, now 28.6 | 37.6, now 37.4 | 0.973 |
| `tower` | 0.966, 1.002, 1.031 | 1.002 | 12.2, now 13.3 | 15.1, now 15.0 | 0.979 |
| `crowd`, 300 units, 400 turrets, some 500 bullets | 0.926, 0.942, 0.963 | 0.942 | 83.0, now 79.6 | 89.8, now 88.0 | 0.945 |
| `heavy` | 0.941, 0.946, 0.956 | 0.946 | 38.8, now 36.7 | 43.5, now 39.2 | 0.939 |

`tower`'s runs are 6 to 8 in 100 apart, so nothing can be said of it. In `hex` #574 saves a part of the same: with 5 teams or more its `Squares` say which teams' trees a bullet has to ask.
`UnitSquares` still comes first, since it goes by the units' boxes and `Squares` by squares of 64 units with a margin. With fewer teams there are no `Squares`.

**`Squares.moved`** (docs/lanes/targets.md) is for who writes a unit's place or size. `Flight` writes only bullets', which are in no team's tree. `LateTree.fill` puts everybody back at once.

## What was looked at, and left

- **Lines and lasers** (`Damage.collideLine`): 0.25 ms in `heavy`, 2.2 in 100, for 1.7 of them. Nearly all is what they hit. **Continuous lasers** 1.5, **lightning** 0.8, in `hex` 0.5.
- **Force projectors**: 13 µs each, 0.9 in 100 with 8 of them, 1.0 in `serpulo` with 11. The shields' way gains 0.3, and `tests/defensereplay.luau` gives them a group that has only `intersect`.
- **Shields again**: what is left, 0.8 ms in `heavy`, is a third the look (60 ns for a bullet and a shield), a third the hits (each shield over a bullet takes it, as in Java) and a third the one tree that is still filled.
- **Point defense**: 4 segments 0.06 ms.
- **Homing**: 26 µs for a missile and tick, nearly all in `Units.closestTarget`: 1.5 in 100 of `fight`, 0.9 of `hex`, 3 to 4 of `heavy`. It is for `targets`.
- **`Damage.tileDamage`**: 0.13 ms a circle, 0.5 in 100 of `hex`, 0.4 of `tower`. `Damage.luau` isn't native (the lane `native`).
- **Making a bullet**: 3 µs, and 10 to 35 in a real tick with what `add` runs. 1.7 to 2 in 100 of `fight` and `hex`, 3.9 of `heavy`, where it is lasers and lightning that hit as they are made.
- **The note of the bullets' tree** (`LateTree.note`): 0.4 to 1.0. It is needed as soon as one shield, projector or point defense asks.
- **Fires and puddles**: at most 1.6 in 100, with many wave turrets.
- **A crowd of 800**: 21 hits a tick, and after each every unit is looked at again, which eats most of what the squares gain. A count of moves in `PosComp.set` won't do, since a hit may write `x` and `y`
  itself, as `EntityCollisions.spec` does.

## Next

Nothing of this part is known to be worth 3 in 100 any more. What a bullet's hit runs, and homing, are the largest.
