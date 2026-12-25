# The agree lane

About fifty lanes made the game fast in three days: buildings that rest and are caught up with, flat lists, one loop
for units, kept ways and aims. Each held its own work to the game before it. This lane holds all of it together to the
same game with every shortcut off, field by field, and mends what differs. It makes nothing faster.

## The tool

`lune run tools/agree <what>` plays a world twice, once as the server does and once with every building, unit and bullet
updated in full and nothing that is kept trusted, gives both the same orders, and compares all that their tiles,
buildings, units, bullets, power graphs, teams, rules and random numbers have. The first difference names its building
and its field. Before anything is settled, both are asked every sensor a processor can read, so a field that is only
old while its building rests is found too.

    lune run tools/agree crowd=1..20 across=2 more=300 updates=600 length=uneven   # worlds made up from seeds
    lune run tools/agree map=ancientCaldera minutes=3                              # a built-in map
    lune run tools/agree sector=groundZero length=uneven waves=1                   # a sector, with its waves
    lune run tools/agree crowd=11 across=2 more=300 updates=600 shrink=build/a.json seconds=60
    lune run tools/agree small=build/a.json after=240 until=260                    # what shrink wrote, closely
    lune run tools/agree/scenario <scenario.json> <smaller.json> [seconds]

The last one makes a parity scenario smaller whose digests differ when its buildings rest. `tools/agree/init.luau` lists
the options. A crowd is made of the themes of `tools/parity/fuzz`, which hold every placeable block, joined; the orders
(`order.luau`) place, turn, configure, hurt, mend, remove, freeze, boost, fill, empty, cut, pick up and drop, change
teams, and bring units that walk, fly, mine, build, carry and shoot.

What the tool can't see: something done wrong on both sides. `idleFor` runs on the quick side alone, so a side effect in
it shows here, where `tools/bases --check` can't see it. A mistake in the port that both sides share takes Java
(`tools/parity/fuzz`).

## What was found

| What a player would have seen | Why | Mended in |
|---|---|---|
| A turret with two kinds of ammunition, one of which has less left than a shot takes, shoots the other kind sooner than in Mindustry, and is filled up differently | `hasAmmo()` puts such a kind behind the others, and AimRest asked it at the end of an update, where upstream asks in the next | `AimRest.after` |
| A processor that reads `@rotation`, `@shootX`, `@shootY` or `@progress` of a turret reads old numbers while the turret aims | `sense` didn't settle one that rests | `Turret.sense` |
| Turrets beside a shield projector aim behind the unit it pushes out | A turret at rest takes its target to be where it was as the buildings' updates began, and nobody told it of the push | `BaseShield` |
| A phase conduit whose other end is built again stays without power for seconds, and so does a phase conveyor | It rested on the update in which it found its other end, whose efficiency still goes by the one before | `ItemBridge.idleFor` |

Each has a spec that failed before.

## Differences that are none

- Of a weapon that doesn't turn, `targetRotation`: `Ranks.luau` writes it only when the weapon shoots, and nothing else
  reads it.
- `potentialEfficiency` of a turret for liquids that rests while boosted: only its turning reads it, which wakes it.
- `warmup()` of a turret at rest: only drawing reads it.

## What was run

The list is of the tool as it is now, without a difference left, unless one is named.

