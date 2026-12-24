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
- In some 20 rounds, up to 8 players in Hex PvP and 12 in Tower Defense, with late players, lost connections and returns,
  `Look` found nothing but the faults above: every round ended, the places followed from the hexes, and the next round had
  everyone who was there. Sixteen players were played for 20 minutes, which take seven
  here.

## Hex PvP in numbers

Whole rounds, without lost connections, with `spacing` 44 and 3 rings unless said. "Good" makes daggers and maces, sniper puts
hails at its own edge, turtle never attacks:

| Players | Newcomers safe | Ended | How |
|---|---|---|---|
| good, sniper | no | 9:49, 22:12, 45:00, 6:18 | three times one was left, once the timer |
| good, turtle | no | 9:51 | the turtle fell |
| good, good | no | 19:01 | one had 22 hexes |
| good, good, `spacing` 60 | no | 20:02 | one had 21 |
| good, fair | 5 minutes | 9:56 | one had 30 hexes |
| good, dagger | 5 minutes | 11:41 | |
| sniper, turtle | 5 minutes | 45:00 | 2 hexes to 1 |
| good, sniper, turtle, horizon | 5 minutes | 45:00 | 2, 1, 1 and 1 hexes |
| 16 of all styles | 5 minutes | stopped at 20:00 | 7 were left, and one had 21 hexes |

- **Rounds take 10 to 20 minutes** if somebody attacks with units, and the whole 45 if nobody does.
- **The first two minutes decide less than one would think.** Of 16 players two led after 5 minutes, and both were out by minute 15. In
  a round of six the leader of minute 5 had 2 hexes in minute 15, and another had 17.
- **Who takes free hexes wins.** The first six daggers are there after three to four minutes, and then one hex falls every 15
  seconds, since nothing defends them. An army grows with each, and no turtle stands against 40 daggers.
- **The start has enough to build with**: drills on five ores, a press, two smelters, a factory and its power stand after two
  minutes. Then silicon is the bottleneck: one patch of coal gives 60 to 90 of it a minute.
- **Hails take the free hexes next door** for 120 copper in 40 seconds, but not those behind them, so snipers end with 2 or 3.

## Tower Defense in numbers

What a wave is, as health with its shields and without armor, in thousands: wave 1 has 0.6, wave 10 5.2, wave 15 7.8, wave 20
4.5, wave 25 45.8, wave 30 29.6, wave 35 67, wave 40 104, wave 45 143, wave 50 167, wave 60 269. Most kinds come together in
wave 25, which has almost seven times what wave 24 has. So a defence that is a little too weak falls in 25, 31, 35, 40 or 45.
Wave 30 comes after 23 minutes, wave 50 after 38.

What a defence holds that always has ammo and power (`tools/rounds/hold`), as the waves cleared. "A minute" is what it shoots, or
the power it takes a second, on average.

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
- So what limits a team is copper, which it both builds with and shoots. In most rounds the core had less than 60 copper from
  the third minute to the end, with 2000 lead and 1000 titanium unused.

Rounds with players (`tools/rounds`), as waves cleared:

| Players | Switchback | Spiral | Longshore |
|---|---|---|---|
| nobody builds | 5 | | |
| 1, before the path was changed | 15, 16 | 12 | 16 |
| 1, with belts and lancers | 18 | 18 | 10 |
| 4, mixed | 20, 20, 22 | 22 | 18, 20 |
| 12, mixed | 24 | 24 | 24 |
| 12 who all feed their duos by belts | | 28 | |

- Wave 10 is held by everyone who builds, alone and together, on each map.
- Wave 30 wasn't reached by any of the bots, alone or together. It takes 40 duos that never lack graphite, or 10 lancers with
  their power, so people who feed their turrets by belts can.
- Wave 50 takes 30 lancers, 20 salvos or 12 fuses. That is within reach of a team in 38 minutes, hardly of one player.
- All three rounds of twelve ended with the same wave, 25, on three maps.
- With one kind of turret only, one player got to 13 with duos, 8 with hails, 12 with ripples and 16 with salvos and duos; four got to 16, 12, 12
  and 12. (Arcs and lancers alone starved for power: the bots can't build enough of it.)

## Changed

`lane/modes-02-numbers`, both where the plan sets nothing:

- `HexConfig.newcomerTicks`, new, 5 minutes: nothing harms the core in the hex a player begins with. Before, a player was out after
  46 seconds (8 players, `seed=23`), since a hail's range of 29 tiles reaches the next hex's core over the wall, and three
  hails cost 120 copper. Who came late beside an army was as helpless.
  It would also take a `spacing` of 64 rather than 44 to be out of a hail's reach, which doubles the map's tiles.
- `TowerConfig.coreSides`, new, true: the path ends at the core's edge. Before, its floor went round the core, and 5 of the 16
  tiles beside the core were free on Switchback, 9 on the others. That was too little for the conveyors of five ores, let alone
  unloaders. Now it is 12 on each. The enemies stop before that edge, even a reign.

The bench's `hex` and `tower` turn both off, so their worlds and hashes are what they were.

## Proposals

Not changed, since they are a matter of taste or rest on the bots alone. For whoever tunes the modes:

- **More copper on Tower Defense's maps** (`TowerMaps`): a radius of 5 and 6 for the two patches rather than 3 and 4. Four players on
  Spiral then cleared 24 waves, not 21. Copper is what everyone runs out of.
- **Wave 25** (`TowerConfig.waves`): let `spiroct` begin at 22 and `scepter` at 25, one wave later each, so that not all
  kinds come at once. In two rounds of twelve that gave one wave more in one, and none in the other.
- **Waves by the number of players**: twelve players hold two to four waves more than four do, since all share one
  map's ore. More ore for more players would help more than weaker waves.
- **`placeRate` 120 and `breakRate` 60 in ten seconds**: 60 and 20 make a player wait half a minute for a line of 200 conveyors, and
  20 seconds to take down 60 of their own.
- **A few turrets in the hexes that nobody holds**: with six daggers a player takes one every 15 seconds, and had 27 hexes eight
  minutes after the first. It decides a round more than any fight does.
- **`rings` 2 for up to 12 players**: 19 hexes rather than 37, so that they meet before one of them has all that is free.
- **A minute to come back** after a lost connection in Hex PvP. The plan has whoever leaves be out at once, so that is the
  owner's to decide.

## What isn't done yet

- The bots never get past wave 28, and most carry their ammo by hand. That a team can hold wave 30 and 50 is known from `hold`
  only.
- Sixteen players were not played to a round's end.
