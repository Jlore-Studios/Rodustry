# Lane: dialogs2

What the interface costs Roblox itself, dialog by dialog, in counts. It goes on from [dialogs.md](dialogs.md), [hud.md](hud.md) and
[roughscreen.md](roughscreen.md), which say how the interface is drawn and what one frame of the script takes.

## What counts

Roblox lays out a whole ScreenGui when one object in it is moved, sized, turned, shown or hidden, and what is hidden counts as much as what is seen
(measured in Studio, roughscreen.md). It also draws all of a gui anew once anything in it changes: "any change in any descendant of a Gui will
invalidate the entire Gui's appearance", as Roblox's staff wrote in 2019 (devforum, "Static UI Performance Improvements"). Nothing newer was found that
says otherwise, and nothing that says that a `CanvasGroup` or `CanvasPosition` is an exception.

So it isn't how much is told that counts there, but **how many objects stand in the guis that were told something**. One frame that moves still has
its whole gui laid out.

`tools/play/stands.txt` counts both (`GUIS=1 FRAME=1`), for each dialog: as it opens, at rest, under a moving pointer, scrolled and dragged. The
counts are the same on every computer.

## 1. Each dialog has a gui of its own

A layer (a ScreenGui, with the sprites in it) went from one dialog to the next, four spare ones by turns, so that letters were found made. What the
next one didn't need stayed in it, hidden, and a sprite only goes once 600 other pictures were shown, which a dialog that stands never does. After a
dozen dialogs one with 200 objects was in a gui of 1,800.

- **A dialog keeps its layer** for the next time (`Screen`'s `take`, `SPARES`). It is off meanwhile, which costs Roblox nothing. What upstream makes
  anew each time, as a question, has that of the last one with its title.
- **What a layer doesn't show any more goes** once it has stood for a second, 45 sprites a frame, but for 60 (`SpriteFrame.trim`): what a long list had
  above and below, or a page before this one.

Objects of the interface, 1366x768, each dialog opened after those above it, before and after:

| | most in one gui | laid out a frame, pointer | scrolled | dragged |
|---|---|---|---|---|
| Settings | 310, 182 | | | |
| Research | 429, 244 | | 98, 61 | 533, 419 |
| Database | 719, 300 | 554, 261 | 799, 401 | 804, 409 |
| Schematics | 808, 139 | | | |
| Settings, sound | 1,837, 329 | 551, 137 | | |
| A block's page | 1,928, 717 | 65, 57 | 1,994, 834 | 2,020, 868 |
| The rules | 2,092, 505 | 99, 94 | 2,178, 773 | 515, 198 |

What is told in the largest frame of an opening, for the first and for the second time: settings 1,336 and 740 before, 2,848 and 406 now; the database
3,148 and 1,010, now 4,743 and 601; a block's page 7,465 and 2,660, now 10,241 and 1,605. **So the first opening of each costs more**, since it makes
its own letters where it had another's, and every one after it about half.

## 2. A nine patch is one object

Upstream draws a button, a pane or a window as nine quads (`NinePatch.draw`), and each was an `ImageLabel`. Roblox has a label for that,
`ScaleType.Slice`, whose corners keep their size (`SliceCenter`, `SliceScale`). So nine quads in a row that make a nine patch, with corners of one scale,
are one sprite (`SpriteFrame`'s `sliced`), if the backend can show it (`Backend.slices`: the screen's does, the world's doesn't). What it can't show stays
nine: one that is turned, one that a scissor cuts, one that is smaller than its corners.

The middle is the same part of the image as before, so the picture is the same: `tools/play`'s pictures of the HUD, research, settings and the database at
1366x768 and 2560x1440 have no pixel that is off by more than 1 of 255.

Objects that show, 1366x768, before and after:

| | |
|---|---|
| Research, at its full size | 188, 74 |
| Research, zoomed out to 0.45 | 286, 105 |
| Paused | 160, 88 |
| Settings | 113, 89 |
| Database | 226, 186 |

`SpriteFrame.SLICES = false` draws the nine again, for a comparison.

## 3. The tree of the research moves as one

From #785. `src/view/Slide` has the tree drawn into a list of its own, as if it weren't dragged, with 128 pixels more on each side. `ScreenSlide` shows that in
one frame among the pane's sprites, and dragging moves the frame. A node that changes is drawn anew at once, and a node's details come along.

In Studio it was faster than main at normal zoom and slower at 0.45. What is told can't be why: that fell at each zoom. But Roblox lays out what is in a
frame that moves, so there was as much of that as before, and what lies in the 128 pixels besides, which is the more nodes the smaller they are. Which of it
cost the 2 ms was not measured. A nine patch that is one object (2.) takes away two thirds of what is in the frame.

A dragged frame, 1366x768 (`ONLY="tree 1,tree 0.7,tree 0.45"`), told and laid out:

| Zoom | main | with 1. and 2. | and the frame |
|---|---|---|---|
| 1 | 175, 350 | 64, 222 | 15, 234 |
| 0.7 | 310, 575 | 90, 395 | 5, 397 |
| 0.45 | 369, 595 | 104, 401 | 6, 402 |

**The frame stays in the dialog's gui.** One of its own would need three, since the buttons lie over the tree and the black behind it, and would save the
dialog's own 31 objects.

## 4. A text is one object

Each letter was a `TextLabel`, and its shadow another. Letters in a row, of one font, color and height, are now one label with the whole text
(`SpriteFrame`'s `written`), if the backend can show it (`Backend.setText`: the screen's does, the world's doesn't) and if Roblox sets each letter within a
pixel of where the game has it. `Faces`' `middles` says where: it asks Roblox once for each text and for each two letters. Where one is further off the
text is halved at a space, and again. Single letters stay: in a font with a border, turned ones, marks, scripts whose letters
join, and icons.

A text that changes keeps its label, so a clock makes no more of them. What only moves isn't told its size, its shadow or its part of an image again
(`ScreenBackend`'s `fitted`): 195 icons a frame were, while the database was scrolled.

Counts of `tools/states`, before and after. Interface: objects that show. Told: moved, resized, recolored and re-imaged together, a frame.

| | interface | told | laid out | calls |
|---|---|---|---|---|
| Research stands | 226, 169 | | | 3,225, 3,225 |
| Research dragged | 231, 174 | 6.8, 5.7 | 122, 66 | 6,855, 6,829 |
| Settings stand | 237, 149 | | | 2,601, 2,603 |
| Schematics stand | 202, 137 | | 5.0, 1.4 | 3,168, 3,168 |
| Database stands | 334, 244 | | | 3,541, 3,543 |
| Database scrolled | 336, 245 | 505, 162 | 353, 177 | 13,314, 12,959 |
| Custom rules scrolled | 608, 196 | 2,137, 141 | 1,118, 206 | 14,315, 11,200 |
| A block's page scrolled | 433, 187 | 1,008, 87 | 874, 216 | 7,313, 5,593 |

In these tools every letter is half as wide as it is high. With the widths and the kerning of the real font in their place, the custom
rules have 14 objects more (193 for 179), and no other state of the `dialogs` and `planets` scenes more than 7.

**The database** seemed to have got slower in Studio over the parts before this one (14.7 to 16.6 ms, then 17.1; scrolled 14.9 to 15.8, then 19.1). By
`tools/states/kept.json` it didn't: from its first version on, its calls and what is told are the same, standing and scrolled, and the objects laid out
fell from 526 to 353. What came before that file wasn't counted.

`SpriteFrame.LINES = false` draws each letter again, for a comparison.

## 7. The marks of places under attack

No dialog here: the interface in a fight of 300 units over a base of 3,000 buildings (scene `busy`). Roblox was told of 209 properties of it a frame, 107 of them
colors, places, sizes and orders of plain frames.

They were the squares that the small map has around each place under attack, some 40 with four sides each. All sides lay in one pile of levels and the pool gave
them out in the order they were drawn, so one that ended gave its sprites to the next one, that one to the one after it, and each took another
place, size, color and `ZIndex`. And all of them grow and get thinner together, twice a second.

- The marks are one step of the map's list (`src/view/Marks`), and `ScreenMarks` keeps a mark's four sides by its place. All sides are on one level, for which of
  two orange lines is over the other nobody sees. So nothing changes its order as others come and go.
- Two in the same two pixels of the small map are one mark.
- On the small map a mark is on whole pixels, and those of each width have a frame of their own: as they grow, one frame goes off and the next one comes on. An
  edge may be a pixel off. Its color goes from orange to scarlet in four steps.
- The map over the whole screen has each to the pixel as before, and in its own color.
- A fight shakes the camera in each frame, for which the small map was drawn 15 times a second as if the player moved. It takes four units of the world, about a pixel, for that.

SCENE

What is left are the fading tip, the blinking bar of the unit's health, the warnings' colors, and the small map's units, all of which change.

`Panes.MARKS = false` draws each side again, for a comparison.

## Left

- A list that is scrolled tells each of its sprites its place, 60 to 110 a frame. One frame that moves, as the research has, would do.
- The first opening: what isn't at the top could come some frames later.
- A text's shadow is still an object of its own.
