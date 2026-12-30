# Lane: crowdtick

See [LANES.md](../LANES.md). A server in a fight of 300 units, everything interpreted. What was done before it: [crowdserver.md](crowdserver.md), [unitcost.md](unitcost.md),
[parallel.md](parallel.md), [crowds.md](crowds.md).

## 1. Even updates on a server that can't keep up (`lane/fast-crowdtick-01-beats`)

`roblox/server/Beats` decides on each Heartbeat how many ticks are run. Before, a server that needed 20 ms for a tick ran whatever was due, all the time: some 45 updates a second of one tick or two, and
it was busy without a pause. Now it has 30 updates of two ticks.

- **What the game allows**: upstream's server takes the time since its last frame as `Time.delta`, up to 4 (`Vars.maxDeltaServer`), and `World.step(ticks, length)` had that already. An update of two ticks costs little more than one of one.
- **Into it**: for a second (two looks of half a second) the Heartbeats came over 1.05 ticks apart, and the updates alone took 0.8 of a tick or more. Both, so that neither one long tick, nor a save beside the game
  (`Game.tick` says how long that was), nor another script of the place does it. At once to 2 ticks, or 3 if an update takes over 0.95 of two.
- **Out of it**: once an update takes less than 0.75 of a shorter one's time for 2 seconds. If that was wrong within 10 seconds, the next try comes after 4, 8 and so on up to 64.
- `server:status().length` says how long updates are now.
- Snapshots go by the world's time, every 12 ticks, so they are as even as the updates.

**What isn't known: when Roblox's next Heartbeat comes after a long one.** Either at once, or when it would have come anyway. The specs (`tests/roblox/Beats.spec`) play both. The whole Runner on a simulated clock, ticks of 20 and
26 ms give or take 15 in 100, 4 ms more in every sixth and 18 more in one of twenty, for 8 seconds; the client's own code has 12 units that go straight on and is asked in each of 60 frames a second how far each went:

| | updates a second | the server is busy, in 100 | how far a unit's way in a frame is from its mean, in 100 | frames in which it is over a quarter off, in 100 |
|---|---|---|---|---|
| 20 ms, on the clock: before | 45.6 | 98 | 13.1 | 8.4 |
| now | 29.6 | 64 | 5.8 | 0 |
| 26 ms, on the clock: before | 35.8 | 99 | 14.3 | 8.6 |
| now | 29.5 | 81 | 6.1 | 0 |
| 20 ms, at once: before | 45.6 | 98 | 13.1 | 8.4 |
| now | 26.5 | 57 | 13.2 | 7.2 |
| 26 ms, at once: before | 35.8 | 99 | 14.3 | 8.6 |
| now | 25.8 | 71 | 13.3 | 8.1 |
| a server that keeps up | 60 | 30 | 4.5 | 0 |

So the server has room in any case, and what a client sees is nearly as even as from a fast one if Heartbeats keep to their clock. If they don't, it is as before: snapshots then come 220 ms apart, and clients, which are told 200, wait for the rest.

In Studio, on the server, this says which it is, by a stop of 20 ms in every second Heartbeat. Two numbers near 20 and 13 mean on the clock, 20 and 17 at once:

```lua
local n, sums = 0, { 0, 0 }
game:GetService("RunService").Heartbeat:Connect(function(seconds)
	n += 1
	sums[n % 2 + 1] += seconds
	if n % 2 == 0 then
		local till = os.clock() + 0.02
		while os.clock() < till do end
	end
	if n == 600 then
		print(sums[2] / 300 * 1000, sums[1] / 300 * 1000)
	end
end)
```

## 2. A crowd that decides less often, off unless a place turns it on (`lane/fast-crowdtick-02-crowd`)

**Where a tick of 300 units goes** (`UNITS=300 sh bench/native-falls.sh crowd 100 spent`, 27.2 ms, 2,110,000 instructions, some 7,000 a unit): what controls the units 9.5 to 10.2, `Ranks` by itself 2.5 to 2.9, weapons 1.7,
bullets that fly 2.2 and that hit 1.9, who pushes whom 2.4, statistics and the teams' trees 1.3, buildings 1.4, snapshots 0.5. It is as flat as [crowdserver.md](crowdserver.md) left it: by itself no other function has 5 in 100.
So nothing exact was found that is worth a pull request, and these were looked at and not built:

- **The teams' trees filled once for all**: all of filling them is 0.76 ms, and the pushing and the bullets use squares, not trees, already.
- **`UnitSquares.still`**: 40,000 instructions, 2 in 100 of them, but 0.23 ms, 0.8 in 100 of the time.
- **Units that nobody can meet**: in this fight there are none, and one that only walks costs little but its way.
- **Numbers in flat arrays**: a snapshot, a save, a content pack and each class read and write a unit's fields, so an array would be a second copy to keep right.

**`Ranks.crowd`** is what takes a large part away, and changes the game. `Server.start({ crowd = 200 })` sets it; it is `math.huge` otherwise, and then one comparison for each unit is all there is of it.

- With so many units, a `GroundAI`, a `FlyingAI` and a `CommandAI` without a stance or an order of its own decide in every second update, by their id and `state.updateId`. That is why it is the same again with the same seed.
- One that decides has twice the `Time.delta`, so it turns and speeds up for two. `Predict.during` has the tick's own, for a target's way is that of one tick.
- In between it gets back what drag took off its speed (`goesX`), so it neither slows down nor loses a blow that pushed it.
- **It takes 0.852, 0.853 and 0.861 of the time** (`UNITS=300 CROWD=100 lune run bench/pair build/before crowd --ticks 80`, the middle ratio of three runs: means of 23.3, 23.8, 22.4 ms before and 20.0, 20.5, 19.3 now), and 1,822,000 instructions of 2,110,000.
  With the option off 1.015 and 0.983, the same hash, and 2,111,000 instructions.
- **How else the game is**: a way that nobody is in takes as long, to 2 in 1000. Six battles of 120 against 120, seeds 1 to 6: half had fallen after 508, 543, 504, 543, 564 and 585 ticks, and with it after 510, 546, 491, 517, 554 and 592.
  After 1,500 ticks 10, 15, 12, 11, 9 and 13 of the one side stood and 29, 43, 39, 53, 60 and 44 of the other; with it 11, 14, 15, 13, 13 and 18, and 33, 42, 40, 46, 56 and 35.
