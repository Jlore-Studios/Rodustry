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

## Slice 2: what begins all at once (`lane/hitches-02-first`)

- **A schematic of 300 blocks, all there in one frame**, made 920 new sprites in that frame: 125 that stand in chunks and 795 that are drawn anew in each frame, turrets and the effects
  of being built. `WorldView.bursts`, 200 in the demo's client, is how many of the latter come at most in a frame, the lowest first, so here the last comes 3 of the world's pictures later. What
  stands in chunks doesn't wait, so no block leaves a hole, and neither does what covers a 16th of the view.
- **A packet with the rules or the objectives** can wait between its parts: its text read, parsed, and made into an object (`JsonIO.readSliced`). The world has the old ones until all is there.
- **Whatever was unlocked** had the closed tech tree check and lay out its 224 nodes, though it does so again as it is shown. With `ResearchDialog.rests`, a host's to set, only an open one does.

| the longest piece, ms | before | now |
|---|---|---|
| a schematic of 300 blocks | 12 to 18 | 6 to 7.5 |
| a `setRules` packet | 15 to 18 | 5 to 8 |
| something is unlocked, in its frame (after a wave too) | 3.3 to 5 | 1.4 to 1.8 |

## The ten worst frames, after slice 2

The longest piece of each state, from two to four runs. Where both sides were measured, all others differ from `main` by no more than two runs of one side do.

| | when | ms | on what |
|---|---|---|---|
| 1 | a core lands | 17 to 23 | the first picture of a world: its darkness, 1,249 rows of it, is painted at once, and the floor in view baked. One frame, before anybody plays |
| 2 | the database is opened | some 12 | `DatabaseDialog.fill` makes a hundred images in a frame, some frames long. For the lane `dialogs` |
| 3 | a block category is picked for the first time | 4 to 10 | `Panes.draw` lays out tables and labels, then `SpriteFrame.show` makes the new ones |
| 4 | a player joins | 6.5 to 10 | `SpriteFrame.show` of the interface: a pane's labels are new. Half of a text would look broken, so it isn't spread |
| 5 | a flight over a base of more than 700 buildings | 7 to 8 | `WorldView.show` moves what is drawn anew. The lane `spikes` has what was tried |
| 6 | a `setRules` packet | 5 to 8 | one part of it: the parse, or the object. Rare: an attack map after its waves, or somebody who changes the rules |
| 7 | all the way out and in | 5 to 8 | `FloorBaker.paint` and `SpriteFrame.show` |
| 8 | a schematic of 300 blocks | 6 to 7.5 | `WorldView.show`: the 125 that stand, and 200 of the others |
| 9 | the first second of a sector | 5 to 7 | `SpriteFrame.show`: the interface's triangles and labels change their colors as it fades in. 14 once |
| 10 | a chat message | 2 to 7 | `Panes.draw`: its label is laid out |

No worse than 4 ms: 60 conveyors at once, a blast with 50 buildings, a factory's first unit, a wave, another team, something unlocked, a sector captured.

The database was measured with the profiler, which about doubles a time; the row says half. A piece of the one frame in which Lune collects its garbage is longer by that.
