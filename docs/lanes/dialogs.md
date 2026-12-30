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

## Left

- Research: dragging sets the place of each of its sprites in each frame (some 120 writes, 9 ms). It should move as one layer.
- The database: a pointer over it and scrolling cost 8 ms, and it opens in 16 ms and five frames of 10 to 17 after.
- The custom game's dialog takes 290 ms to open, research over the planets 150 ms the first time.
