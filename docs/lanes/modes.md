# Lane: modes

See [LANES.md](../LANES.md). Whole rounds of Hex PvP and Tower Defense, played from start to end: first what goes wrong in them,
then whether they are games. The modes themselves are described in [game.md](game.md) and [API.md](../API.md).

## The tools

```sh
lune run tools/rounds styles=good,sniper,new,idle seed=7 show=1
lune run tools/rounds mode=towerDefense styles=good,fair,new map=Spiral rounds=3 stir=1
lune run tools/rounds/hold duo=40:graphite map=Longshore
```

`tools/rounds/init.luau` lists the arguments. The same arguments play the same rounds, so a fault comes back by its line. A
round takes one to three minutes with `length=4`; with 16 players it takes much longer.

- `Player.luau` is a player's hands. It uses only what a client can send (`world:apply`): plans in line, items carried from
  the core, mining, shooting, commands to units.
- `Ground.luau` finds room for drills, conveyors, factories and power, and remembers what it has promised to whom.
- `Hex.luau` and `Tower.luau` decide. Each has `STYLES`, from `idle` and `new` to `good`, and some who do one thing only
  (`sniper`, `turtle`, `duo`, `ripple`).
- `Look.luau` is what may never be so. Hex PvP: a player without a core, cores that aren't their hexes, buildings where
  their team may not build, somebody out who still has something, places that don't follow from the hexes. Tower Defense:
  an enemy that stands still for 20 seconds or is off the path, a building on the path, a wave that isn't counted.
- `Round.luau` plays. With `stir=1` some come late, some lose their connection, and some of those come back.
- `hold.luau` measures a defence without players: turrets stand in the best places from the first wave on and never lack ammo.
- `tests/api/PlayedRounds.spec.luau` is the first minutes of a round of each.

## Faults found

`lane/modes-01-rounds`:

1. Tower Defense: a player who drew a line of more than 60 conveyors got the first 60, and the rest vanished from their line;
   the same for more than 20 blocks to take down. The server refused what was over the limit (`placeRate`, `breakRate`),
   and a client drops what is refused. Now it waits in the player's line and is built as the limit allows.
   `tests/roblox/WaitsInLine.spec.luau`, with a client.
2. Hex PvP: who lost a hex could go on with what they were building there, and had a turret in another's hex. A site without
   an owner is anyone's to finish. Those sites go with the hex now. `HexPvp.spec`.
3. Hex PvP: anyone could make a derelict block in another's hex their own: begin to take it down, then build it again. Such a
   building goes as soon as it is done. `HexPvp.spec`.
4. Hex PvP: a unit that left its factory in the very frame its player was out lived on without a player, and shot at everyone
   until the round's end. What is left after five seconds falls now. `HexPvp.spec`; seen with `seed=23` and eight players.

## Looked at and found right

Leave these as they are:

- A factory whose units nobody sends away stops after some three daggers: they stand in front of its door. Ours does what
  `UnitFactory`, `UnitBlock` and `Units` do in Java, compared line by line. (A parity scenario for it couldn't be run:
  the Java build's libraries can't be downloaded in the container.)
- Who is out of Hex PvP and watches is of the derelict team, and can neither become a derelict turret or unit nor shoot. They can
  write on a derelict message block, as anyone of a block's team can in upstream.
- Players' units can't close Tower Defense's path. Twelve daggers or four scepters that hold their position across it are
  walked past, and nothing of the wave stops. Nor does the push of 8 `wave` or 6 `tsunami` turrets with water.
- Enemies of Tower Defense pass by players' units without a shot, as the plan has it, so units alone hold the first waves.
- A connection that drops puts a player out of Hex PvP, and their hexes are free. The plan says so. In a round with `stir=1`
  the leader of nine hexes is gone that way, so measure how long rounds take without it.
- Who comes late to Hex PvP gets a free hex, and in the end stands before everyone who fell earlier. It follows from the
  plan's order of the places.
- Hand mining gives about 360 copper a minute, far more than a row of drills. The speed is upstream's.
- In more than 100 rounds, up to 16 players in Hex PvP and 12 in Tower Defense, with late players, lost connections and returns,
  `Look` found nothing but the faults above: every round that was played to its end ended rightly, the places followed from
  the hexes, and the next round had everyone who was there.
- Hex PvP with 16 players for two rounds (`seed=91`) and 8 for three (`seed=92`), one after the other with `stir=1`: some come late,
  some lose their connection and come back to watch. The rounds of 16 ended at 35:36 and 34:24, those of 8 at 16:00, 45:00 and 20:56.

## Hex PvP in numbers

Rounds as the mode is, played to their end with no connection lost (`lune run tools/rounds styles=... seed=...`). "Good" makes
daggers and maces with a better economy, "fair" daggers from one factory, "sniper" puts hails at its own edge, "turtle" never
attacks:

| Players | `seed` | Ended | Left at the end |
|---|---|---|---|
| good, sniper | 31 | 6:13 | good, 13 hexes |
| good, sniper | 21 | 9:46 | good, 28 |
| good, fair | 81 | 10:05 | good, 30 |
| good, good | 42 | 14:30 | one of them, 20 |
| good, turtle | 41 | 14:41 | good, 8 |
| good, dagger | 82 | 41:20 | dagger, 37 |
| sniper, turtle | 83 | 45:00, the timer | 2 hexes to 1 |
| good, sniper, turtle, horizon | 85 | 15:55 | good, 28 |
| good, dagger, fair, mace | 84 | 29:01 | good, 37 |
| good, dagger, fair, mace, sniper, turtle, horizon, new | 86 | 25:25 | fair, 35 |
| good, sniper, dagger, new, horizon, mace, turtle, fair | 23 | 32:55 | good, 36 |
| good, sniper, dagger, new, horizon, mace, turtle, fair, new, idle, crawler, nova, atrax, flare, fair, good | 24 | 45:00, the timer | fair, 30, a good and a turtle 1 each |

- **How long rounds take**: ten of twelve ended before the timer, with one player left: two players mostly within 15 minutes, four
  and eight within 16 to 33. The timer ended the round of two who make no units, and that of 16.
- **The first minutes** put some out: 7 of the 32 players in the rounds of 8 and 16 were gone before five minutes, the first after
  45 seconds. In the rounds of 2 and 4 nobody was. That is meant so (see "Decided").
- **They don't decide who wins.** In ten rounds one player led after five minutes: six of them won. In ten one led after ten
  minutes: seven won.
- **Free hexes are what one grows by.** The first six daggers are there after three to four minutes, and from then on a player
  without a rival near takes a hex every 15 seconds (`seed=21`: 7 hexes after 5 minutes, 20 after 8, 28 after 10), since nothing
  defends them.
- **The hex with the factory counts for more than many others.** With `seed=82` a player with 19 hexes lost that one after ten
  minutes, made no unit from then on, and was out half an hour later. The bots are bad at beginning anew, though.
- **A turtle can be taken**, but not by units that come one by one: ten duos and six hails shoot each as it comes. In the round of
  16 the last two hexes stood for 15 minutes against 30, whose player had one factory for daggers all that time.
- **The start has enough to build with**: drills on five ores, a press, two smelters, a factory and its power stand after two
  minutes. Then coal is short: a press and two smelters want more than the first hex gives, and the smelters stand still with
  their sand (`seed=41`).
- **Hails take the free hexes next door** for 120 copper in 40 seconds, but not those behind them: snipers never had more than 2.

## Tower Defense in numbers

What a wave is, as health with its shields and without armor, in thousands: wave 1 has 0.6, wave 10 5.2, wave 15 7.8, wave 20
4.5, wave 25 45.8, wave 30 29.6, wave 35 67, wave 40 104, wave 45 143, wave 50 167, wave 60 269. Most kinds come together in
wave 25, which has almost seven times what wave 24 has.
Wave 30 comes after 23 minutes, wave 50 after 38.

What a defence holds that always has ammo and power (`tools/rounds/hold`), as the waves cleared. "A minute" is what it shoots, or
the power it takes a second, on average. Two of them again with `coreSides` held the same waves.

| Turrets | Cost | Switchback | Spiral | Longshore | A minute |
|---|---|---|---|---|---|
| nothing | | 5 | | | |
| 10 duos, graphite | copper 350 | 21 | | | |
| 20 duos, graphite | copper 700 | 26 | | | |
| 40 duos, graphite | copper 1400 | 35 | 36 | 30 | 268 graphite, to wave 25 |
| 40 duos, graphite and water | copper 1400 | 39 | | | 611 graphite |
| 40 duos, silicon | copper 1400 | 30 | | | 504 silicon |
| 40 duos, copper | copper 1400 | 24 | | | |
| 100 duos, graphite | copper 3500 | 44 | | | 926 graphite |
| 20 hails | copper 800, graphite 340 | 30 | | | |
| 60 hails | copper 2400, graphite 1020 | 44 | | | 794 graphite |
| 14 arcs | copper 700, lead 700 | 23 | | | 312 power a second, to wave 15 |
| 40 arcs | copper 2000, lead 2000 | 28 | | | |
| 10 lancers | copper 600, lead 700, silicon 600, titanium 300 | 39 | | | 712 power a second, to wave 20 |
| 30 lancers | copper 1800, lead 2100, silicon 1800, titanium 900 | 50 | | | |
| 5 salvos, graphite | copper 500, graphite 400, titanium 250 | 30 | | | |
| 20 salvos, graphite | copper 2000, graphite 1600, titanium 1000 | 50 | | | 568 graphite |
| 5 ripples, graphite | copper 750, graphite 675, titanium 300 | 34 | | | |
| 15 ripples, graphite | copper 2250, graphite 2025, titanium 900 | 44 | 44 | 44 | 157 graphite |
| 10 cyclones, metaglass | copper 2000, titanium 1250, plastanium 800 | 45 | | | 313 metaglass |
| 12 fuses, titanium | copper 2700, graphite 2700, thorium 1200 | 50 | | | 44 titanium |

- No turret beats all else. For what they cost, lancers hold the most of those that a team can build early, and need no ammo;
  but ten of them take what 100 solar panels or 12 combustion generators give. Ripples get the most out of a piece of
  graphite. Arcs are the worst for their price.
- The start has enough to build with: its 1500 copper is 40 duos, which hold 30 waves and more on every map while they have
  graphite. It hasn't enough to shoot with. A map's whole coal gives 209 a minute with pneumatic drills on every tile, which is 104
  graphite, and its whole copper 624 (784 on Longshore).
- So what limits a team is copper, which it both builds with and shoots. In the twelve rounds of the first three rows below, the
  core had less than 100 copper in nine of ten minutes from the third on, with 1200 to 4600 lead unused at the end.

Rounds with players (`tools/rounds`), as waves cleared, played with `config=coreSides:true` (see the
proposals):

| Players | Switchback | Spiral | Longshore |
|---|---|---|---|
| 1, good | 16 | 11 | 18 |
| 1, with a belt of duos, then lancers | 18 | 18 | 10 |
| 4, or 12, of different styles | 22, or 24 | 24, or 26 | 20, or 24 |
| 4, good | | 21 | |
| 4 who feed their duos by belts | | | 18 |
| 12 who feed their duos by belts | | 28 | |

As the mode is, without it, and with other seeds: one good player got to 15 and 16, 12, and 16, four to 20, 20 and 12, and twelve
to 24, 18 and 24.

- **Wave 10** is held on each map, alone and together, by everyone who builds duos. Not by one player with nothing but
  hails (8), nor by the bots with nothing but arcs or lancers (5, as if nobody built: they don't get the power).
- **Wave 30** was held by nobody, alone or together. It comes after 23 minutes, and only the twelve with belts lived to see it.
  It takes 40 duos that never lack graphite, or 10 lancers with their power.
- **Wave 50** takes 30 lancers, 20 salvos or 12 fuses that never lack anything. No round came near it.
- Twelve players hold two to four waves more than four do.
- With one kind of turret, one player on Switchback got to 12 with duos, 12 with ripples and duos, 16 with salvos and duos; four on
  Longshore got to 12 with each, and with hails.

## Decided

- **A player's first core is open to attack from the start** (Hex PvP, the owner, 2026-12-24). A time in which nothing harms it was
  built and tried, and taken out again. Three hails for 120 copper at the edge of the next hex reach that core, and can have
  a player out within the first minute. That is part of the mode: don't propose a protection again.

## Options

`TowerConfig.coreSides` is new, and false unless a config gives it: the path ends at the core's edge, and doesn't go on around it.
Whether that becomes Tower Defense's own way is for the owner to say, and not decided yet.

## Proposals

Not changed, since how the modes play is the owner's to decide, or since they rest on the bots alone:

- **`coreSides` true in Tower Defense.** For it: the path's floor goes round the core, and of the 16 tiles beside it 5 are free on
  Switchback and 9 on the others, for the conveyors of five ores and every unloader. With the option it is 12 on each. The
  enemies stop before that edge, even a reign. The same nine seeds got further with it in five rounds, all three of four
  players among them, less far in two, and as far in two: one wave more on average. One round of each is little to go by.
  In waves cleared, without it and with it:

  | Players | Switchback | Spiral | Longshore |
  |---|---|---|---|
  | 1, good | 16, 16 | 11, 11 | 16, 18 |
  | 1, with belts and lancers | 15, 18 | 20, 18 | 12, 10 |
  | 4, of different styles | 20, 22 | 22, 24 | 15, 20 |

- **Wave 25** (`TowerConfig.waves`): let `spiroct` begin at 22 and `scepter` at 25, one wave later each, so that not all
  kinds come at once. Two rounds of twelve with that got one wave further, and no
  further, so it alone is no cure.
- **Waves by the number of players**: twelve players share one map's ore and hold two to four waves more than four
  do. Ore by the number of players would have to be tried with people. Only larger patches of copper did no good: with a
  radius two tiles larger, the same seeds got from 21 waves to 24, but from 18 to 14, 22 to 18 and 24 to 20, and once stayed at 20.
- **`placeRate` 120 and `breakRate` 60 in ten seconds**: 60 and 20 make a player wait half a minute for a line of 200 conveyors, and
  20 seconds to take down 60 of their own.
- **A few turrets in the hexes that nobody holds**: with six daggers a player takes one every 15 seconds, and had 28
  hexes after ten minutes (`seed=21`).
- **`rings` 2 for up to 12 players**: 19 hexes rather than 37, so that they meet before one of them has all that is free. Not
  played yet.
- **A minute to come back** after a lost connection in Hex PvP. The plan has whoever leaves be out at once, so that is the
  owner's to decide.

## What isn't done yet

- The bots never get past wave 28, and most carry their ammo by hand. That a team can hold wave 30 and 50 is known from `hold`
  only.
- In Hex PvP the bots don't build more factories as they grow, and don't manage a new one after they lose the first.
- Each line of the tables is one round. How much is chance isn't known.
