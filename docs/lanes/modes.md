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
  everyone who was there. Sixteen players were only played for eight minutes so far.

## What isn't done yet

The numbers: how long rounds take, which turret holds which wave, and proposals for the modes' values. They come with the
next slice.
