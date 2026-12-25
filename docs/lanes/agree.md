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

`themes=dim` is a world of works with just about enough power, whose batteries are given a little now and then and run
empty: what goes on as if it had power shows there first. `themes=ruled,ruledmix` changes the rules between updates.
`processors=1` puts world processors into each world, which read its buildings, set their items, liquids, power, team and
switch, change the rules and put blocks: all in the middle of an update, among the other buildings' turns, where no order
reaches. `pads=1` with a `sector=` puts landing pads around its core and has other sectors send there what changes from time
to time. The last command above makes a parity scenario smaller whose digests differ when its buildings rest.
`tools/agree/init.luau` lists
the options. A crowd is made of the themes of `tools/parity/fuzz`, which hold every placeable block, joined; the orders
(`order.luau`) place, turn, configure, hurt, mend, remove, freeze, boost, fill, empty, cut, pick up and drop, change
teams, and bring units that walk, fly, mine, build, carry and shoot.

Options worth knowing: `save=150` saves and loads both sides on the way, `glance=9` saves the quick one alone, which must
change nothing, `eager=1` ends every rest by the clock after a few ticks (after that a building has to say only
once that it can rest, which shows when one says so too soon), `fresh=1` holds whom units and turrets find to asking afresh, and `from=build/before` has
the plain side be another checkout (`tools/before.sh`), which shows a change that both sides share.

`lune run tools/agree/stale 1..20` looks for one kind of fault by itself: whoever reads a building at rest, or a turret's
unit, without having it settled first. It takes away what the rest has left old and writes down who asks for it, so it
finds the reader even if nothing came of it. `scenario=parity/scenarios` goes over the committed scenarios. It needs no
second game to compare with, so it is the first thing to run after a change to who rests.

Until this tool's third pull request every player in a crowd was gone after the first update: the server takes whoever has no
connection for gone. So no run before that one says anything of what players do by hand (shooting, building, mining,
taking over a turret, carrying blocks), but for what they hold down from the start. They have a connection that sends
nothing now, and a spec counts them.

Three of the hidden maps differed in `sleepTime`, how long a belt has been empty: one in BeltFlow's lists keeps its count
when an overdrive projector reaches it, where upstream's goes back to 0. Its rest ends before the boost does, which puts
that right, so it falls asleep in the same tick: tried in 144 worlds whose ticks were laid so that the two ends meet. The
tool passes over that count while the boost lasts, and only then.

What the tool can't see: something done wrong on both sides. `idleFor` runs on the quick side alone, so a side effect in
it shows here, where `tools/bases --check` can't see it. A mistake in the port that both sides share takes Java
(`tools/parity/fuzz`).

## What was found

| What a player would have seen | Why | Mended in |
|---|---|---|
| A turret with two kinds of ammunition, one of which has less left than a shot takes, shoots the other kind sooner than in Mindustry, and is filled up differently | `hasAmmo()` puts such a kind behind the others, and AimRest asked it at the end of an update, where upstream asks in the next | `AimRest.after` (#660) |
| A processor that reads `@rotation`, `@shootX`, `@shootY` or `@progress` of a turret reads old numbers while the turret aims | `sense` didn't settle one that rests | `Turret.sense` (#660) |
| Turrets beside a shield projector aim behind the unit it pushes out | A turret at rest takes its target to be where it was as the buildings' updates began, and nobody told it of the push | `BaseShield` (#660) |
| A phase conduit whose other end is built again stays without power for seconds, and so does a phase conveyor | It rested on the update in which it found its other end, whose efficiency still goes by the one before | `ItemBridge.idleFor` (#662) |
| A drill whose water ends in a trickle goes on at its boosted speed, and a generator without its liquid, until the item is done | An empty tank was taken for one that was never filled, but the efficiency was still of the last drops | `Idle`'s `takes` (#668) |
| A factory at rest goes by what units cost, and by which are banned, one update after a world processor says so | Only the next pass over the buildings asked for rules that changed | `SetRuleI` wakes who rests, as for the light (lane/agree-07-rules, with `processors=1`) |
| Turrets behind a tractor beam in the order of their updates aim up to a fortieth of a tile beside a player's unit that it pulls | The beam moves such a unit in its own update (`impulseNet`), and nobody told those that rest while they aim at it | `PhysicsComp.impulseNet` (lane/agree-09-pulled) |
| A turret lets go of a target dummy that is set to its own team one update late | The dummy gives its unit the team in its own update, and told nobody | `TargetDummy` (lane/agree-09-pulled) |
| The power bar of a factory without a plan, and a processor that reads it, stay at what it would get without an overdrive that has just reached it | It needs nothing at any speed, so its graph saw no change and didn't work its estimate out again | `PowerGraph.rescale` (lane/agree-10-boosted) |

Each has a spec that failed before.

## Differences that are none

- Of a weapon that doesn't turn, `targetRotation`: `Ranks.luau` writes it only when the weapon shoots, and nothing else
  reads it.
- `optionalEfficiency` of a force projector with less coolant than an update takes: it goes by how long its last update was.
  Nobody reads it before the next update writes it anew, also after a load. It is a byte of a save, so the hash differs.
- `warmup()` and `progress()` of a turret at rest, and `range()` of a force projector: only drawing calls them, and a
  processor's sensors settle the building first.
- `potentialEfficiency` of a crafter that is full and short of a liquid: it goes by how long an update is, and it is only
  asked whether it is 0.
- With `from=` a checkout from before #530, `legs[].joint` (`ignore=*.legs[].joint.x,*.legs[].joint.y`). Its
  `tools/parity/lib.luau` must be today's: copy it there. One from before `Turret.reserveUnit` numbers what it makes
  otherwise, so nothing can be compared with that.
- "Duplicate entity ID in save" is upstream's own: a unit read out of a payload gets an id that a later one of the save
  may have, and Java gives that a new one, too.

## What was run

Orders at random in all but the first and the last, ticks an update that change from 1 to 4 (`length=uneven`) unless it
says otherwise, and no difference left but those above.

| What | How much |
|---|---|
| `tools/parity/fuzz all 7001 2` against Java, resting and awake | 92 worlds: one differed when it rested (the first fault) |
| `crowd=1..70 across=2 more=300` | 69 worlds of 600 updates: 11, 34 and 50 differed (the first four faults) |
| the same with `eager=1`, `save=150`, `fresh=1` | seeds 101 to 146 but for 116 to 130: 103 and 106 differed (the fifth) |
| the same at 1, 2 and (once) 3 ticks an update | seeds 151 to 159 |
| #664 (`WorkFlow`), merged with the fixes | 102 worlds, 134,000 ticks: the same |
| #664 with `themes=dim`, power that comes and goes | 55 worlds of 600 updates: the same |
| `from=build/old`, main as it was at #530, a day of faster code before | 30 worlds of 300 updates: the same but for where legs bend, which a server leaves out |
| `themes=ruled,ruledmix` | 13 worlds of 300 updates: the same |
| `processors=1` | 13 worlds: one differed (the sixth fault). With its fix 92 worlds of 300 to 400 updates: the same |
| `sector=frozenForest pads=1`, seeds 1 to 9, some saved and some with `eager=1` | 900 to 1200 updates each: the same |
| `tools/agree/stale` over the parity scenarios but for 18 on maps, and 30 crowds | one reader: missiles, by their turret's aim (mended in #681) |
| #681 with this tool, `processors=1` and turrets | 24 worlds: the same, and two of them differed before |
| `processors=1` with blasts, floors, ores and new units | 109 worlds: two differed, by the second turn that #681 mends |
| crowds with a player who stays, 2000..2060 and 2100..2130 | 92 worlds of 500 updates: the same |
| `crowd=1000..1060 eager=1 save=130`, `crowd=1100..1140 fresh=1 processors=1`, 600 updates | 102 worlds: the same |
| `crowd=1200..1215 across=3 more=600`, 1500 updates | 16 worlds: one differed (1214, the tractor beam). With its fix the same, and so are 26 more of `themes=turrets,turrets2,units,power` |
| `tools/parity/fuzz all 8101 1` and `ruled ruledmix twice cases each 8201 5` against Java, resting and awake | 87 worlds: the same |
| `crowd=1400..1460 more=400 themes=control,turrets,units,support,beams`, 600 updates | 61 worlds: one differed (1459, the overdriven factory). With its fix the same |
| `tools/agree/stale` with a player who stays: 37 scenarios, 15 crowds | nobody |
| serpulo-27 with 300 orders | twice 400 updates |
| fungalPass, frozenForest, onset, atolls | 240 to 600 updates |
| every sector preset, built-in map and hidden map that has buildings, with waves, 500 uneven updates each (`serpulo/hidden/245` 200) | 111, 127, 133 and 245 of the hidden ones differed in numbers nobody goes by (see above); the rest are the same |
| groundZero, frozenForest, ruinousShores, windsweptIslands, 400 orders, uneven and at 1, 2 or 3 ticks | 3000 updates each: the same |

## What is next

- A dozen sectors for 3000 updates each with 400 orders, uneven and at 1, 2, 3 or 4 ticks (running). The sector `craters` is called `crateredBattleground` here.
