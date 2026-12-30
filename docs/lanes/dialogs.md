# Lane: dialogs

What a dialog that opens over a world costs, and how it looks as it comes and goes. The database, the map of the planets and what a pane is
are in [hud.md](hud.md).

## What isn't done behind a dialog

- **The world** (`roblox/client/Behind`, asked by `Stage`): drawn once when the dialog has faded in, then twice a second, without effects and
  weather (`Reach.plain`). Nothing glides on and the camera stays between two of those. While a dialog fades in the world is drawn 4 times a
  second at most and glides on, so the frames are the dialog's. A world that is paused and has one player isn't drawn again at all. In the
  frame in which the dialog begins to go, all of it is there again.
- **The rest of the interface** (`Panes.cover`, `Panes.UNDER`): acted and drawn twice a second, or when something shows or hides. What comes or
  goes by an action of its own, as the loading screen does under a notice, has every frame until it's done.
- **A dialog under another one**: acted as ever, and neither drawn nor shown. `Screen`'s `shade` puts its black there by itself, so the picture is
  as dark as before and only the other's texts are gone from it.
- **A dialog that has shown the same for a second** waits 1/10 s between two looks (`DIALOG_STANDS`). A press or the pointer over it has it due at once.
- **A fade has 1/25 s a frame at most** (`Panes.FADES`): the first frame after a slow one was told of all of its time, and the dialog was there
  without a fade.

What decides is the dialog's own black (`Styles.black9`, `Styles.black`). One with another background covers nothing, and the world goes on.

## Measuring

`FRAME=1 MODE=campaign SECTOR=serpulo-86 WINDOW=1366x768 sh tools/play/run.sh tools/play/dialogs.txt`, with `ONLY=research,paused` for some. It
prints the opening frames, and a frame at rest, under a moving pointer and scrolled, over a base of 700 buildings. This is Lune, interpreted,
without what Roblox does with it. Milliseconds a frame, the mean and what 95 in 100 are within, both run side by side on 2026-12-30:

| | rest, before | rest | pointer, before | pointer |
|---|---|---|---|---|
| Menu | 4.4 (8) | 2.9 (4) | 4.7 (9) | 3.6 (9) |
| Settings | 3.4 (7) | 2.6 (4) | 4.3 (7) | 3.4 (6) |
| Research, all of it open | 3.5 (6) | 2.6 (5) | 4.7 (7) | 3.9 (7) |
| Database | 4.0 (6) | 3.0 (6) | 9.1 (12) | 7.9 (11) |
| A block's page | 3.8 (7) | 2.5 (4) | 6.8 (11) | 4.5 (6) |
| Schematics | 3.2 (7) | 2.6 (4) | 3.7 (7) | 2.9 (6) |
| Lost sector | 3.3 (7) | 2.2 (3) | 4.4 (9) | 2.3 (3) |
| Confirmation | 2.7 (7) | 1.3 (3) | 4.0 (8) | 1.6 (3) |

`dialogs.txt` opens the real map of the planets since the second pull request. Before, a client there was a guest, and what it measured as "Planets"
was the notice that the map is the owner's.

## Research moves as one

`ResearchDialog`'s tree is drawn once into a list of its own (`batch:slide`, `src/view/Slide`), and `ScreenSlide` shows that in a frame of its own.
Dragging moves the frame. The nodes are drawn anew only when something in them changes, when the zoom does, or when the tree has gone further
than the 128 pixels around the view that are drawn too. With `Panes.SLIDES` false each node moves by itself, and the picture is the same.

## The map of the planets while it is turned

`Scene` tells from the camera whether the map is turned or zoomed (`MOVES`, `STAYS`). Meanwhile, and for six pictures after:

- The lines between the sectors near the pointer have one color each. Some 300 of them were UIGradients that got new colors in each frame.
- The image of the filled sectors (`Fills`) has pixels twice as large: a quarter to fill and to hand to Roblox.

The first picture of a new atmosphere is a rough one, of 4 by 4 pixels, and the next frames draw it as it is. It took 44 ms in one frame.

Both run side by side as above, milliseconds a frame, the middle one and the longest. "Before" is main before the lane's first pull request (#774),
so a part of it is that one's:

| | before | now |
|---|---|---|
| The map opens | 39 (177) | 32 (104) |
| The map is turned | 48 (70) | 42 (81) |
| The map is zoomed | 47 (79) | 41 (72) |
| The map closes | 33 (47) | 28 (42) |
| Research is dragged | 5.1 (11) | 4.1 (9) |
| Research is zoomed | 6.2 (14) | 4.8 (10) |

Over two frames, a dragged research tells Roblox 25 things in place of 181, a turned map 2970 in place of 3290, none of them a gradient's where 560
were.

## Left

- The turned map: the sides of the sectors are some 500 turned frames and triangles, each told its place and often its color in each frame.
- The database: a pointer over it and scrolling cost 8 ms, and it opens in 16 ms and five frames of 10 to 17 after.
- The custom game's dialog takes 290 ms to open, research over the planets 150 ms the first time.
