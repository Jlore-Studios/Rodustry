# The agree lane

About fifty lanes made the game fast in three days: buildings that rest and are caught up with, flat lists, one loop
for units, kept ways and aims. Each held its own work to the game before it. This lane holds all of it together to the
same game with every shortcut off, field by field, and mends what differs.

## The tool

`lune run tools/agree <what>` plays a world twice, once as the server does and once with every building, unit and bullet
updated in full, gives both the same orders, and compares all that their tiles, buildings, units, bullets, power
graphs, teams, rules and random numbers have. The first difference names its building and its field.

    lune run tools/agree crowd=1..20                   # worlds made up from seeds 1 to 20
    lune run tools/agree map=ancientCaldera minutes=3  # a built-in map
    lune run tools/agree sector=groundZero length=uneven

`tools/agree/init.luau` lists the options.

## What was run

- `crowd=1..12 across=1 updates=300`: the same.

## Decisions

- Of a weapon that doesn't turn, `targetRotation` is left out: `Ranks.luau` writes it only when the weapon shoots, and
  nothing else reads it.
