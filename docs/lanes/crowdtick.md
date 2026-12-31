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
