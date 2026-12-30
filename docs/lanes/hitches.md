# Lane: hitches

See [LANES.md](../LANES.md). Single slow frames in a world. What a "piece" is, and the tools, are in [spikes.md](spikes.md): one of Roblox's frames has its share of
6 ms and at most one piece more, so the longest piece is what a player feels.

```sh
. tools/env.sh
sh tools/frame/spikes.sh grow        # a map whose area grows, in the first sector
sh tools/frame/spikes.sh sector      # a core lands there, its first ten seconds, a wave, something unlocked, the sector captured
sh tools/frame/spikes.sh states      # conveyors, a schematic, a blast, a unit, a wave, categories, chat, a join, zoom, another team
ONLY=blast,line sh tools/frame/spikes.sh states      # some of those. What was built before is missing then: compare only like with like
```

Each takes under a minute. Times are an interpreted client's in a container, in ms, one run each. They change by a third from run to run.

## Slice 1: a map grows over some frames (`lane/hitches-01-spread`)

A map whose area grows (an objective's `mapArea` flag, `Call.setMapArea`, a processor's `setrule`) drew its 65,536 tiles of darkness in the frame that heard of it.
Upstream does that on the GPU's side of a frame that has time for it. `src/core/graphics/Spread` is what a host sets (`Spread.run`): it calls a step of the work until this
frame had enough, 2 ms for all who spread something (`roblox/client/Spreading`). Without a host nothing is spread, so the headless server and the tests do as upstream.

- **The darkness** (`BlockRenderer.updateDarkness`, `Sweep`): bands of 4 tiles go outward from the edge of the old area, first those the camera sees, then the rest. A
  band is drawn as it will stay, over what was there, so the light spreads from the edge and nothing goes dark in between. A second growth meanwhile starts from what both have. Another
  world is drawn at once.
- **The fog** (`FogRenderer`): what a team has seen, where the player comes to see that team's, is there at once on the screen, and row by row beyond it. So are many
  things seen in one frame.
- **The floor ahead of the camera** (`FloorRenderer.cacheAhead`): a chunk that isn't seen yet goes on a column at a time for as long as the frame has time. It was six columns a frame, however long
  those took, and looked through the chunk's 1,000 tiles before that at once. It waits while the darkness needs the time.

| the longest piece, ms | before | now |
|---|---|---|
| the map's area grows | 47.9 | 2.5 |
| the floor ahead, in the first ten seconds | 4.3 | 2.6 |

The whole map is done after some 26 of the game's frames, and what is on the screen after 3.

The minimap (`MinimapRenderer.later`) was spread before. `FogControl` stays as upstream has it: the rules read what it finds in the same tick, and the
circles of 700 buildings at once took it 1.4 ms with a radius of 10 tiles, 2.7 with 20 and 5.4 with 40.

## The ten worst frames, after slice 1

The longest piece of each state. Where they were measured on both sides the difference to `main` is within what two runs of one side differ by, but for those of the table above.

| | when | ms | on what |
|---|---|---|---|
| 1 | a core lands | 22.6 | `WorldView.show`: the first picture of a world, all sprites in view new |
| 2 | a `setRules` packet | 18.3 | `TypeIO.readRules`: the rules' JSON is parsed and each field set. Rare: an attack map after its waves, or somebody who changes the rules |
| 3 | the first seconds of a sector | 14.1 | `SpriteFrame.show` of the interface: labels that are shown for the first time |
| 4 | a schematic of 300 blocks, all there in one frame | 12.6 | `WorldView.show`: 935 new sprites |
| 5 | the database is opened | some 12 | `DatabaseDialog.fill` makes a hundred images in a frame, or several times. For the lane `dialogs` |
| 6 | a flight over a base of more than 700 buildings | 8.2 | `WorldView.show` |
| 7 | a block category is picked for the first time | 4.2 to 8.3 | `Panes.draw`: tables and labels are laid out |
| 8 | a player joins | 6.5 to 7.9 | `SpriteFrame.show` of the interface |
| 9 | all the way out and in | 4.9 to 6.2 | `FloorBaker.paint` and `SpriteFrame.show` |
| 10 | something is unlocked, or a wave comes | 3 to 5 | listeners of the event, `Panes.draw` |

No worse than 3 ms: 60 conveyors at once, a blast with 50 buildings, a factory's first unit, a chat message, a sector captured (1.6).

The first dialogs of a game were measured with the profiler, which about doubles a time; the row says half.
