# Lane: speed

See [LANES.md](../LANES.md). The client's frame: how long our script takes for one, how much Roblox is told in it, and making
both less. [bench.md](bench.md) is about the server's tick.

## The target

Measured in Studio on a desktop PC on 2026-12-23 (viewport 911 by 416, Tower Defense, a step out from the usual zoom, 113 to
121 units, 36 turrets, a few bullets), the client ran at 20 to 28 frames a second. The target is 60 there, and 30 on a mid-range
phone. With the Script Profiler at 1 kHz, whose own cost is in it, a frame had 32.5 ms of our script, and about 17 ms more of
Roblox's own rendering, which grows with the parts on the screen, their images and what is clear.

| Studio, with what it calls | ms a frame | Studio, its own time | ms a frame |
|---|---|---|---|
| all of our script | 32.5 | WorldRoot.BulkMoveTo | 3.3 |
| Stage.game | 19.6 | SpriteFrame.draw | 1.5 |
| WorldView.show | 12.6 | BasePart.Size | 1.3 |
| Renderer.update | 7.0 | Levels.place | 1.3 |
| EntityGroup.draw | 4.8 | SpriteFrame.show | 1.2 |
| SpriteFrame.show, world and interface | 15.4 | Num.f32 | 0.8 |
| PartBackend.move | 4.1 | PartBackend.move | 0.7 |
| Logic.update | 5.7 | DrawList.draw | 0.5 |
| Screen.frame | 5.4 | SpriteFrame.tint, quad | 0.4 each |
| UI.update | 2.5 | DrawList.record | 0.35 |

So the aim is 8 ms of script a frame in that scene first, in Studio's measure, and then a phone's budget: half the speed, 33 ms a
frame.

## Measuring

```sh
. tools/env.sh
FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt
```

It takes under a minute, and needs what `tools/play` needs (`upstream/` and `sh tools/sprites/run.sh`). `tools/play/fight.txt` is
the scene. Any script of `tools/play` can call `measure(name, frames)`.

- **Interpreted.** Roblox runs native code on servers and on Android only, and `lune run` compiles everything to native. So
  `tools/frame/client.luau` loads the client with the bench's loader, at optimization level 2 without native code. `KIND=server` is
  a phone with Android: native where a file says `--!native`.
- `BY=function` puts a clock around every function, and takes off what the clocks cost, as well as that can be told. It says where
  to look. Whether something is faster is for the stages to say, which the plain run prints. `BY=memory` counts kB made instead,
  and `ROWS=100` prints more of them.
- **The yardstick.** A container's speed changes by a third within minutes. So after each frame the same small work is timed, and
  the middle frame is also given in yardsticks. It does not carry over between machines: the same code took 35.2 on the
  container that the baseline is from and 27.3 on a Windows PC. **Compare before and after on one machine only**, best in turn:
  before, after, before, after. The line about ms in Studio is scaled to that one container, and means nothing on another machine.
  The counts, and the stages' shares of a frame, do carry over. Run nothing else meanwhile.
- **What Roblox was told** is counted, not timed: Roblox's objects are light stand-ins (`tools/frame/standins.luau`). In Studio a
  part moved cost about 2.5 µs and a part sized about 2.6 µs. The counts are the same in each run.

### The same picture

`tools/play` is deterministic: the same script gives the same bytes. So a change that must not change the picture is held to that:

```sh
MODE=towerDefense WINDOW=911x416 WORK=$PWD/build/before sh tools/play/run.sh tools/play/fight.txt $PWD/build/before.png
# make the change, then the same with "after"
for i in 1 2 3; do cmp build/before/shown$i.json build/after/shown$i.json; done
```

It takes three: `before.png`, `before-a.png` and `before-b.png`. `shown1.json` in the WORK folder is every object on the screen
with its place, before a browser draws it. Where they differ, look at the pictures: two sprites on levels of their own that don't touch, for example, are no difference to the eye.

## The baseline

The fight, on a container's Xeon: 121 units, 36 turrets, 12 of them shooting, 0 to 19 bullets at a time. 1,698 commands of the
world's draw list become 1,478 sprites, and 604 of the interface's 505.

| With what it calls | ms a frame here |
|---|---|
| a frame (the middle one: 39.0, 35.2 yardsticks, 32.5 ms in Studio) | 44.0 |
| Logic.update | 9.9 |
| Stage.game | 23.7 |
| Renderer.update | 10.2 |
| EntityGroup.draw | 7.8 |
| WorldView.show | 13.5 |
| Screen.frame | 8.7 |
| UI.update | 4.8 |
| SpriteFrame.show, world and interface | 17.2 |
| PartBackend.move | 2.7 |

Roblox was told, a frame: 1,346 parts moved, 522 parts sized, 140 parts colored, and on the interface 157 labels colored, 151 given
another part of their image and 121 sized and placed.

## Done

1. `lane/speed-01-fight`: the scene, the way to measure it, and this baseline.
   - `tools/play` keeps the packed sprite pages in `build/play/images` between runs, which saves 10 s each. They are made again
     when the sprites or the code that packs them change.

## Setting up

Where Maven Central refuses the container with 429, Gradle can take its mirror: an init script in `~/.gradle/init.d` that puts
`https://maven-central.storage-download.googleapis.com/maven2/` first. A 404 it got meanwhile is remembered for a day, in
`~/.gradle/caches/modules-2/metadata-*`.
