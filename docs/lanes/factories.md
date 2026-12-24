# Lane: factories

See [LANES.md](../LANES.md). A base of a player's own, with its conveyors full. In such a base nearly nothing rests, so what an update costs is what
counts. [bases.md](bases.md) is about what rests, [costs.md](costs.md) about every other kind's update, [speed.md](speed.md) about a client's drawing. The lane [belts.md](belts.md) goes on from here.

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

## Conveyors that are passed over

`src/core/world/blocks/distribution/BeltRest.luau`, whose header says how it works. Of 2,385 updates of a conveyor in a tick of that base 1,260 moved each item by a
whole step and did nothing else, 475 changed nothing, 307 were of empty ones, and 167 passed an item on. All but some 500 are passed over now, and made up for
when somebody asks, by the same sums in the same order: every float is upstream's to the bit.

What is left:

| updates a tick | why |
|---|---|
| 170 | An item reaches the end. |
| 180 | Two items of a conveyor are exactly itemSpace apart, as in a line that has backed up and moves again. How far each goes hangs on how the one in front was rounded, and so on to the end of the line. Making up for that costs as much as the updates. |
| 60 | The same between the last item of a conveyor and the first of the one behind it. |
| 50 | One tick more and an item is at the end. |
| 40 | Items held up in other ways. |

How it fits in with `Idle.luau`:

- A conveyor isn't asked `idleFor`. It knows at the end of its update how long it can rest, and says so: `Idle.turn` and `Idle.rest`.
- One that waits rests until a wake, at any time scale, so a boost has none of them updated (`idle.forever`). The net under forgotten
  wakes (`tidy`) updates each that rests once in some 1,000 ticks: 3 or 4 conveyors a tick in `factory`.
- A building that relies on another whose turn is after its own sees that one a tick behind. If a tick is longer than the one before, that shows. So it says how
  long a tick it bears (`trusts`), and `Idle.begin` wakes it before a longer one. A server's ticks are all as long as each other.
- `EntityGroup.wakeMoved` calls `wakeLinked` of the building that is moved to another place, since it may lose its turn by that.
- One that stands still can be waited for (`Idle.accepting`). So drills that a full line blocks rest, too.

`tests/core/world/blocks/distribution/BeltRest.spec.luau` plays worlds of random belts with and without rest and compares every field. Put a mistake into any of
the rules and it fails; try that after a change there.

`side` and `giver` of a conveyor keep from where the last neighbor gave it something, until `onProximityUpdate`.

| | before | after |
|---|---|---|
| A server's tick in `factory` | 1 | 0.73 (0.72, 0.74, and 0.79, 0.66 with the other side made first), against main with #406 |
| The same in `serpulo` | 1 | 0.95 (0.95, 0.95, 0.93) |
| A client's frame | 31.1 ms, the middle one 26.5 | 25.8 ms, the middle one 21.3 |

## Ducts and routers that are passed over

A duct, a duct router, an overflow duct and a router rest as the other buildings do (docs/lanes/bases.md) while they are empty, or hold an item that nobody takes. What the
first three share is in `DuctRest.luau`. Upstream adds to the progress of an empty one and then sets it to 0; ours only sets it. `DuctRest.spec.luau` plays random worlds with
and without rest. `lune run bench/pair build/before ducts`, two pairs each with this checkout first and second:

| | before | after |
|---|---|---|
| `ducts` | 1 | 0.88, 0.90, 0.87, 0.74 |
| `factory`, with 176 ducts and 100 routers | 1 | 1.01, 0.95, 0.96, 0.96 |

Tried and dropped: **a duct whose item is on its way passes over the three updates that only move it on** (`Idle.rest`, as conveyors do). Two thirds of the updates
were gone, and a tick took 1.04 and 1.01 of the time: to rest, wake and make up costs what three updates of 1.8 µs do. A conveyor has more to gain, since its update is dearer and
its items take longer.

## Drawing belts

A window of 1920x1080 on `factory` shows 860 conveyors with 1,650 items. The world is drawn in every other frame, and had some 3,500 sprites then. Each cost
5 to 7 us on its way from `Draw.rect` over the draw list, its sorting, `SpriteFrame` and `Levels` to `PartBackend`.

- **A belt is told once** (`src/view/Board.luau`, `roblox/client/render/BoardParts.luau`). It never moves, it only turns through four pictures, and all belts of a
  kind turn together. `Draw.stand` puts it on the draw list's board. The client has a part for each belt and picture, with all parts of a picture in one array and
  their places in another. The next picture is then two calls of `BulkMoveTo`, whatever the number of belts. As many parts as before: each picture had a pool of them.
  - A belt that is clogged, turned off or boosted is in a group of its own kind (`kind`). One that has another color or a look, or is out of step, is drawn as a sprite.
  - All that stands is on one level, so it may not overlap. What is drawn later is over it.
  - One that is drawn after a flush in the middle of a frame is a sprite, too: it is over what was drawn before the flush. The game has no such flush so far.
  - The board is there only while `Stage` draws the world itself: not with `pixelate`, in a menu or in other lists.
- **An item's layer and sprite go in one call** (`Draw.rectAt`, `DrawList.drawAt`), its place is summed in vectors, and an upright sprite has a short way
  through `SpriteFrame.draw`.
- `DrawList.flush` sorts one array of numbers. It made a table for each layer, and kept it for ever: each place of an item is a layer of its own.
- Parts that go away do so in one `BulkMoveTo` (`hideAll`), not by a property each.

| | before | after |
|---|---|---|
| A client's frame, 1920x1080 | 1 | 0.90 (0.87 to 0.94 in 8 pairs) |
| The same, 911x416 | 1 | 0.97 (0.93, 0.97, 0.98) |
| `Part.CFrame` set one by one, a frame | 366 | 23 |
| Parts moved in bulk, a frame | 1,279 | 1,617 |

Pairs are made with `tools/frame/pair.sh` of the lane `fights`. Some end at once, since the ports it takes can be in use: run those again. Pictures of four moments are the same to the byte.

`BoardParts.spec.luau` shows the same random scenes with a board and without one and compares the parts. `BeltDraw.spec.luau` holds `ConveyorBuild.draw` to Java's
formula, float by float.

A frame of 1920x1080 takes 11 to 12 pulses with that, and some 8.5 are wanted. One of 911x416 takes 7.5: there the target is reached.

### What else a frame is made of

At 1920x1080, with the thing left out in a copy (see below). Nothing large is left in one place:

| Left out | A frame is shorter by |
|---|---|
| All buildings' updates | 21 to 24 % (the conveyors' alone 3 to 6 %) |
| Belts and the items on them | 26 % |
| Power lasers | 9 %. Keeping each link's geometry from frame to frame got 1.5 to 2 %, and was dropped: the rest is showing them, and their color pulses |
| The other sprites' parts | 9 %. Not checking the turn of those that stand upright would get some 1 % |
| The interface | 8 to 15 %. It is drawn in the frames in which the world isn't (`Turns.luau`). Half as often while nobody touches it would get some 5 %, which is for the lane `speed` to choose |
| The scan over resting buildings, settling belts to draw them | nothing measurable |

The same update takes about a third longer on a client than on a server: after a frame has been drawn, the buildings are no longer in the processor's cache.

### The items: tried, and not worth it

**Without any items a frame is 17 to 20 % shorter, and without any belts and items 26 %.** That is all there is to gain, and most of it can't be had: each item has to be
found its place, its level and its part. An item can't be put on a level by itself, since which of two that touch is in front goes by where they are, and in a
full line each lies over the one before.

#465 took the items past the draw list: each belt handed over a table for each of its items, a board sorted them as numbers, and a loop of their own put them on their
levels and moved only those that went anywhere. The pictures were the same. **It took 0.96 of the time** (0.91 to 1.00 in 7 pairs at 1920x1080, 0.96 at 911x416) for a second way
to draw what belts carry, which every later change would have had to keep equal to the first. So it was closed. What made it so little:

- 1,000 of 1,650 items in view move between two frames that are drawn. Another 100 stand still, but change their level.
- The cached buildings have layer 29.91, in the middle of the items' layers, so there is always something to put between them.

### How to find what is worth it

- **Leave a thing out in a copy of the code** (`tools/before.sh`) and compare the two in a pair: that is the most that can be gained. The profiler charges each call, so
  code of many small calls looks dearer than it is. It said 6 ms for the items, and taking its way out saved 1. It said 1.5 ms for settling the belts before
  they are drawn (`BeltRest.settle` in `ConveyorBuild.draw`), and leaving that out saves nothing that can be measured.
- **A frame that fails is only a warning.** `Stage` goes on, and a pair of such clients looks like any other. Play a script with `FRAME=1 sh tools/play/run.sh` first
  and look for `warned:`.
- A part may stay an eighth of a pixel off its place (`STILL` in `WorldView.luau`), so a picture can differ from one before a change in single pixels. With 0
  for it on both sides it must not.

## What is left to do

- Plastanium conveyors, duct bridges and separators have all their updates. In `factory` they are 0.2 of 4.6 ms, so it isn't worth much.
- The liquids' animation has 50 pictures, and `SpriteFrame` makes a part for each sprite and picture: 100 liquid sources come to 5,000 parts. A board
  could have one part for each instead, if changing a part's picture turns out to be cheap in Studio.
