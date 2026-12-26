# Lane: rougheffects

See [LANES.md](../LANES.md). Effects, bullets, trails, fires, puddles, lights, weather, shadows and sounds on a client that is late: what may be left out, shared, rounded or late, since on 2026-12-26 the owner allowed what
nobody misses to be lossy. What tells of danger (a bullet, a unit, a building, a warning) stays there and in its place.

It builds on [sparks.md](sparks.md) (an effect is one cell of a sheet), [light.md](light.md) and [recipes.md](recipes.md).

## How it is measured

- The scenes: `tools/play/fight.txt`, `tools/crowds/wave.txt`, `tools/bases/fight.txt` (sector 27), and `tools/play/armies.txt`, which is new: two armies of 100 each.
- `TRIAL=tools/frame/trials/noeffects.txt sh tools/frame/pair.sh build/before <scene>` plays a script more in the new one of the two clients, right before what is measured: so a thing can be turned off in one of them, which says what it costs at most.
