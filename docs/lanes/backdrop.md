# Lane: backdrop

See [LANES.md](../LANES.md). A world that is only a background: the server's, behind a place's own menu (`roblox/client/Backdrop`,
[API.md](../API.md#a-world-behind-a-menu)), and one in play, behind a dialog (`roblox/client/Behind`).

## What isn't seen costs nothing

A place says with `look` how much of the world its pages leave to be seen, `"all"`, `"dimmed"` or `"none"`. It is a second attribute of the player,
`RodustrySeen`.

- **None.** The camera is turned away (`Stage.turnAway`): under the world, over the black that lies there. Every sprite stays where it is and as it is, so nothing is told or moved, and it is all
  back in the frame that turns the camera again. `Launcher` then has a frame of a few lines, `unseen`: what the server sends is taken in and the music goes on, but no tick of `Logic` is
  worked out. On the server nobody looks at that battle, so it rests, and both go on from where they stood. If others look at it, it has gone on in the meantime.
- **What is new to a client is made first**: nobody rests before the view that is asked for was drawn as a whole, and the server has a battle go on for somebody who sees none of it until they have seen it once.
- **Dimmed.** `Behind.dims`: a picture every 15 ticks, nothing glides between two, and the game's frames hold three ticks each (`Pace.least`).
- **A dialog whose black lets nothing through** (`Styles.fullDialog`: the map of the planets) has the camera turned away too, whatever lies over it. The game goes on, with its clock, its sounds and its notices, and what waits
  for a picture (`Turns`) has its turn twice a second as before. The other dialogs let a tenth of the light through, so the world stays under them.
- **What waits to be another sprite was in the camera's view.** `PartBackend` parks it 10,000 studs under the world, and a camera that looks down sees that far: behind the floor, but Roblox has to find that out for each. It now lies
  100,000 studs aside as well (`Space.ASIDE`), and so do the floor's images that wait. What that is worth has to be seen in Studio.
- **A backdrop asked each belt for its sound**, for loops at volume 0: 2,800 calls a frame of 18,600. Nobody asks any more (`Backdrop.quiet`).

Counted with `lune run tools/states show`, a battle of the show (`campaign`) 600 ticks in, on average a frame:

| | seen, before | seen | dimmed, before | dimmed | none, before | none |
|---|---|---|---|---|---|---|
| calls | 18,646 | 15,819 | 20,325 | 4,867 | 25,935 | 500 |
| sprites that stand | 1,004 | 1,004 | 994 | 1,000 | 1,270 | 0 |
| moved | 191 | 191 | 220 | 35 | 388 | 0 |
| resized | 69 | 69 | 57 | 10 | 147 | 0 |
| recolored | 103 | 103 | 116 | 21 | 202 | 0 |
| re-imaged | 21 | 21 | 27 | 7 | 37 | 0 |

Before, a client did as much behind any page. The three columns differ there because the battle goes on from one to the next.

## The next battle is made ready ahead

`server:prepare(player, view)` is a third attribute of the player, `RodustryNext`. The client makes that place's picture beside the one that is seen, as large as it will be (`roblox/client/Ready`, `Stage.prepare`), and says to the
server when it is whole (the event `whole`). A `look` without a `prepare` goes the same way, and the old picture stays meanwhile.

- **A piece in each frame that rests**, for a picture comes every second one: a chunk of the floor, or some squares of blocks, or a chunk's cached blocks, then the list, then 100 sprites at a time (`Ready.COMES`). A piece has slices
  of 4 ms (`Breaks.small`).
- **Two views stand in one world** (`WorldView.beside`): each has its sprites and its floor's images, 12 chunks each, and they share what is only made once, the canvases among it. The one that was left is let go of, 60 sprites in each
  frame that rests (`Stage.GOES`), and only then is the next place made. It stood until then at first, for the next place to be made with, and cost 1.5 ms of each frame though nobody saw it: Roblox
  sorts whatever images stand in the world. All of it in one frame took 50 to 75 ms.
- **What stands at the next place is live** (`Horizon.beside`), so that its belts have their items, and the server steps both battles.
- **Nothing beside a view is made ahead** for a camera that never flies (`FloorRenderer.stays`, `WorldView.stays`).
- **The change** is the camera's turn from the one to the other, under the sheet that comes and goes in 0.11 s each. The two can't fade into each other: Roblox has one camera, and a thousand sprites that each fade cost more than the battle.
- **Two places that touch** (within ten tiles) have the sheet as before, for the one's sprites would be seen in the other.

Counted in the tests' Roblox, 1366 by 768, from `campaign`, the frame that does the most from the `look` on:

| | before | prepared | not prepared |
|---|---|---|---|
| calls, to `hex` | 798,424 | 48,988 | 99,123 |
| calls, to `towers` | 841,031 | 60,162 | |

An ordinary picture there has 45,000 to 60,000. While a place is made ready the most is 99,125, for a chunk of the floor, and before it was 815 new objects in one frame and is some 200. On one computer the longest frame from the `look` to
`hex` on was 145 ms and is 32, or 38 without `prepare`.

## What nobody misses in a battle that is only watched

`tools/frame` with `STANDS=1` says who has the sprites of a battle of the show, 1,281 of them in `campaign` and 1,527 in `hex`, and what is told of them. The largest that a viewer has no use for, and what was done about it:

- **Pictures.** Some three fifths of the calls are made to draw the world, 30 times a second. It is drawn every four ticks (`Backdrop.DRAWN`, `Slow.least`), and what goes and the camera glide on in each frame between as ever. What changes in its
  place (a drill, a belt's items, a flame) does so 15 times a second. Three ticks save two thirds as much, and six a third more. Four is a
  guess at what still looks even: that has to be seen in Studio.
- **Corners.** 191 sprites, the second most of all, are the corner that says whose a building is: each that isn't the viewer's own has one, and a viewer has none. `Block.drawTeamOverlay` is upstream's switch for it.
- **Effects.** 109 to 240 sprites, half of them the trails of artillery. `Load.least` is half, so of those that lie on each other there is one (`src/view/Sparing`), and turrets look for a better target every second. Level 1 would save 2 % more.
- **Turrets that are only heard.** Each within 400 units was live, and shot. Nobody hears one here (`Horizon.EARSHOT`).

What was counted and stays: items on belts (some 180 sprites, of which 12 are moved in a frame), power lines (57), the layers of turrets (some 160, which move only as they turn), units and their shadows (47).

| a frame, on average | campaign, before | campaign | hex, before | hex |
|---|---|---|---|---|
| calls | 15,807 | 9,793 | 17,387 | 11,023 |
| sprites that stand | 1,004 | 772 | 1,181 | 942 |
| moved | 169 | 121 | 231 | 182 |
| resized | 69 | 29 | 116 | 55 |
| recolored | 95 | 54 | 106 | 69 |
| re-imaged | 21 | 7 | 30 | 12 |

One by one, in `campaign`, calls and sprites: a picture every four ticks 10,897 and 1,021, no corners 14,632 and 813, the effects of a client that is wholly late 14,726 and 941. A look at a place with nothing in it, 10,452 calls, has 6,541.

A picture is drawn when a place that was made ready is turned to, and has what four ticks brought: the most calls in a frame of that change are 56,468 to `hex` and 69,670 to `towers`.

## The floor is there when the first battle is seen

About one start in fourteen the floor under the first battle was black. The sheet went 60 of the game's frames after the world had come, whether the floor's images were there or not. Those are baked from pages of sprites that Roblox has
to load first, so a slow start showed the battle on black. The sheet now waits until the picture is whole (`Stage.whole`), for 20 seconds at the most (`Backdrop.PATIENCE`). With pages that are held back, the tests' client showed a battle with
no chunk of floor at all before, and none now.

## Next

- Whether 0.11 s each way through the menu's color is as good to look at as a real fade has to be seen in Studio (`Backdrop.DIPS`), and what 100 new sprites a piece cost there (`Ready.COMES`).
- Whether the black floor is gone in Studio, over some forty starts. If a start still has one, and it stays, it isn't this: then see whether `CreateDataModelContentAsync` gave content that shows nothing (`FloorBaker`'s `settle`).
- Whether drills, belts' items and flames look even at 15 pictures a second in Studio. `Slow.least = 0` in the client has them as in play, and 3 is between.
- A client whose look is at a place with nothing in it still has 6,600 calls a frame, for the battles that rest on the server.
