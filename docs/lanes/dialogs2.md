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

## 5. A list that is scrolled is one frame that moves

`ScrollPane` hands what is in it to the pane's list as one step (`batch:slide`, with the window that it is seen through), drawn as if it weren't scrolled.
`ScreenSlide` shows that in a frame that moves, within one that clips (`ScreenBackend.look`). Where the elements are, for the pointer and the finger, stays
upstream's: `ScrollPane` puts them back after the drawing. So the scrolling, the fling, what is pressed and the scrollbars are as they were.

- **What comes into view** is drawn 32 pixels at a time, 16 ahead of the edge (`Slide`'s `grown`), and what went out at the other edge leaves in the same step,
  so the new rows are shown with the old ones' objects.
- **What stays** is told nothing. Two things had it told all the same as rows came and went. The third image of a kind became the second: now each sprite
  is the one that was in its place (`near`). And a row that touches the next one by a cell raised it, and with it all below: now a sprite is at least on as
  high a level as it is far down the list (`Levels.deep`).
- **One that stands** is told nothing at all. Its list is compared with the last one byte by byte, and what a record doesn't use still had what was there
  before, so a list that had been scrolled was shown again in each frame. The research had that too. It is emptied first now, as a pane's list is.
- **What a frame can't clip**: Roblox clips nothing that is turned. A list with something turned, or anything else than sprites, texts and cuts, in what is
  drawn of it, is drawn as before (`Slide`'s `clips`), and so is one within a list that is itself drawn so.
- **The chat** isn't one of these. It has no such pane, and goes by whole lines, once for each notch of the wheel.

Counts of `tools/states lists`, a new scene of lists that are longer than what is seen of them: each is scrolled down for a second and up again, by the wheel,
at 1366x768. `LISTS=0` has each sprite told, as before. Before and after, a frame:

| | made | moved | resized, recolored and re-imaged | laid out | calls | calls, most |
|---|---|---|---|---|---|---|
| The settings, graphics | 5.2, 2.1 | 122, 31.5 | 92, 66 | 681, 649 | 10,613, 10,284 | 15,420, 15,313 |
| The controls | 4.1, 1.3 | 96.4, 5.8 | 35, 6 | 273, 263 | 8,968, 8,822 | 11,801, 11,937 |
| The database | 1.6, 1.3 | 111, 7.9 | 54, 20 | 303, 313 | 15,879, 16,182 | 19,703, 20,225 |
| The custom rules | 2.8, 1.0 | 62.2, 9.2 | 36, 15 | 234, 212 | 13,085, 12,984 | 17,720, 17,742 |
| 40 schematics | 6.6, 1.5 | 264, 16.5 | 220, 17 | 589, 514 | 16,792, 16,013 | 26,486, 27,349 |
| The block menu | 4.3, 0 | 262, 15.5 | 209, 10 | 613, 531 | 16,315, 15,556 | 20,845, 23,851 |

`Panes.LISTS = false` draws them as before, for a comparison.

## 6. The tests that counted 33 frames for 32

`the world is drawn twice a second behind a dialog` and `the world isn't drawn behind the map` count the frames in which the world is drawn, every
second one. When the client has made something that the world shows, as a sheet of the floor, it is drawn in two or three frames in a row. How soon that is
done went by `os.clock`: the client gives such work a share of each frame. On a machine with much else to do it came later, and into the frames that were
counted. A clock four times as fast had it nine times in 900 frames, and one ten times slower once. The client's clock in these tests goes by the test's
frames now (`tests/roblox/ingame.luau`). The numbers they expect are as they were.

## 7. The marks of places under attack

No dialog here: the interface in a fight of 300 units over a base of 3,000 buildings (scene `busy`). Roblox was told of 209 properties of it a frame, 107 of them
colors, places, sizes and orders of plain frames.

They were the squares that the small map has around each place under attack, some 40 with four sides each. All sides lay in one pile of levels and the pool gave
them out in the order they were drawn, so one that ended gave its sprites to the next one, that one to the one after it, and each took another
place, size, color and `ZIndex`. And all of them grow and get thinner together, twice a second.

- The marks are one step of the map's list (`src/view/Marks`), and `ScreenMarks` keeps a mark's four sides by its place. All sides are on one level, for which of
  two orange lines is over the other nobody sees. So nothing changes its order as others come and go.
- Two in the same three pixels of the small map are one mark, and one of up to four pixels is filled: one object and not four. A fight with 400 marks had 4,003
  objects in the map's layer.
- On the small map a mark is on whole pixels, and those of each width have a frame of their own: as they grow, one frame goes off and the next one comes on. An
  edge may be a pixel off. Its color goes from orange to scarlet in four steps.
- The map over the whole screen has each to the pixel as before, and in its own color.
- The player's unit is pushed about in a fight, and the camera with it. For that the small map was drawn as often as when the player moves, 15 times a second. It
  takes four units of the world, about a pixel of it, for that now.

Counts a frame, before and after, over 120 frames (told: how many properties of the interface's objects are set):

| | told | color, place, size, order of plain frames | objects that show | laid out | calls | calls, most |
|---|---|---|---|---|---|---|
| 300 units fight over a base | 209, 107 | 107, 11 | 507, 157 | 140, 98.3 | 45,972, 44,408 | 88,589, 82,180 |

What is left are the fading tip, the blinking bar of the unit's health, the warnings' colors, and the small map's units, all of which change.

`Panes.MARKS = false` draws each side again, for a comparison.

## 8. The licenses, and two flaws at a phone's size

**About's page with the licenses** laid out all of two texts, 47,000 letters, as it opened: one frame of 465 ms in Studio. It opens with what is seen of them now, and
the rest comes 700 letters a frame (`Notices.license`), in a little over a second. The room for it is there from the start, by what the first ones took, so the scroll
bar has its length and nothing that is there is moved. Calls in the longest frame of `tools/states license`, a new scene: 2,393,489, now 144,424.

**Words in two halves** ("follo wing"). The game rounds how wide each letter is, so a long word is a few pixels off from where Roblox sets it. One that was off by more
than a pixel was cut in two, each half where the game has it. Now a word is one label if it is off by no more than that rounding and evenly so
(`SpriteFrame`'s `even`). That is one object less for each, not more.

**A word that is too wide for its button** lost its last letter to the next line, as the Command button's in Russian. `TextButton.layout` has the text smaller then,
down to 0.6, if the host asks for it (`Scene.wholeWords`). Two words still go on two lines, and Chinese, Japanese and Thai break as before.

## Left

- **The screen in a fight.** With the marks mended some 22 properties of the small map's layer change a frame, for 440 (Studio, 300 units over 1,469 buildings). In the open
  about 8 of the whole interface change, and `UI Task Run` takes as long there as in calm, so it doesn't come from what is told. Whether it is Studio's own is open.
  Which guis are laid out how often, by pane, hasn't been counted there: `tools/play/laid.txt` counts them all together.
- **The first opening** of a dialog makes all its letters: 2,848 things are told in the settings' largest frame, 4,743 in the database's, 10,241 in a block's page. What isn't
  at the top could come some frames later, as in the licenses (`Notices.license`): the rest from frame to frame (`Core.app:post`), and the room for it from the start.
- A page that comes bit by bit is empty where a player pulls the scroll bar to its end at once. The licenses take 0.7 seconds.
- **The most in a frame** went up a little as lists are scrolled: 26,486 to 27,349 calls for 40 schematics, 20,845 to 23,851 for the block menu, when new rows are drawn.
- A text's shadow is still an object of its own.
- The scenes `lists`, `busy` and `license` aren't in `tools/states/kept.json` yet, so nothing compares them.
- Even words and the smaller word on a button weren't looked at with Roblox's real letters at 735 by 413.
