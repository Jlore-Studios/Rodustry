# Lane: factories

See [LANES.md](../LANES.md). A base of a player's own, with its conveyors full. In such a base nearly nothing rests, so what an update costs is what
counts. [bases.md](bases.md) is about what rests, [costs.md](costs.md) about every other kind's update, [speed.md](speed.md) about a client's drawing.

## The target

16 ms for a server's tick and 8 ms for a client's frame, interpreted, as in Studio, with 3,000 conveyors, 300 drills and 200 crafters. Nobody has
measured this base in Studio yet. 113 ms there were 120 pulses here ([bases.md](bases.md)), so a server has some 17 pulses for its tick.

## Measuring

`bench/scenarios/factory.luau` is the base: three cores with four mines each, and twenty halls in which a belt feeds crafters through routers and
another takes away what they make, through sorters, gates, junctions and bridges. Every fourth hall is blocked at its end.

```sh
lune run bench factory --as none          # a server's tick, interpreted
lune run bench kinds factory --as none    # by kind of building, and what rests
lune run bench check factory --as none    # each update that is passed over, held to what is made up for it
sh tools/factories/client.sh              # a client's frames: BY=kind, BY=function, FPS=15 as in tools/bases/client.sh
```

- The client looks at the halls, and nothing is still on its screen. It needs `upstream/` and `sh tools/sprites/run.sh`. `MODE=factory` is that world for any
  script of `tools/play`.
- A container's speed changes by a half within minutes. Compare in one process, tick by tick in turn, or by pulses.

## The baseline

A server's tick, interpreted: 8.3 to 9.1 ms, **3.9 to 4.9 pulses of the 17**. So a server is within its target before anything is made faster: that base is a
quarter of what it may cost. Of some 7 ms of updates:

| Kind | updates a tick | ms | us each |
|---|---|---|---|
| titanium-conveyor | 1,250 | 2.7 | 2.1 |
| conveyor | 950 | 1.9 | 2.0 |
| pneumatic-drill | 130 | 0.7 | 5.4 |
| duct | 150 | 0.3 | 2.2 |
| router | 100 | 0.3 | 2.8 |
| armored-conveyor | 180 | 0.4 | 2.3 |

Most crafters rest between two crafts.

A client's frame, with 60 a second: 31 ms, the middle one 26.5. By Studio's 113 ms for 265 here that is some 13 ms, and 8 are wanted.

| | ms a frame here |
|---|---|
| `Logic.update` | 14.9, of which 14.4 the buildings |
| `Control.update` | 5.4, nearly all of it the ambient sounds' (`SoundControl.updateLoops`), which the lane `bases` has made faster |
| `Stage.game` | 5.6 |
| `Screen.frame` | 2.7 |

So the conveyors' update is the most of both.
