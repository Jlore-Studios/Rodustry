# Lane: hud

What the interface costs a player's frame. See [LANES.md](../LANES.md), and [speed.md](speed.md) for the scenes that are measured.

The goal of six lanes together is 60 frames a second for a player: this client's script at most 6 ms a frame on average. In
Studio (2026-12-24, a window of 911x416, interpreted) the interface took 7.5 ms in each frame that it had, every other one of a
fight. Next to nothing on it changes, so next to nothing should be done.

This lane has `roblox/client/Screen` (but whose turn it is: `Screen.turn` is the pace lane's), `render/ScreenBackend`,
`src/core/arc/scene` and `src/core/ui`.

## How the interface is drawn

`HostApplication.frame` → `Launcher` → `Screen.turn` (does the interface have this frame?) → `Screen.frame` → `UI.update` →
`Scene.act` and `Scene.draw`, which go to the panes → `Screen` shows those that changed.

- **A pane** (`src/view/Panes.luau`) is a child of the scene's root or of a group that only holds others (`hudGroup`): the minimap, the
  waves, the items of the core, the blocks to build, the chat, each dialog. It has a draw list of its own, and on the screen a
  `SpriteFrame` of its own in a frame of the ScreenGui (`ScreenBackend.layer`).
- The header of `Panes` says when one is due. In short: one that changes, 30 times a second; one that shows the same again, 5 times;
  at once, what is new, was laid out anew, moves, is pointed at, held or written in. A press is acted by all in its own frame.
- A pane that drew the same as before isn't shown again: the bytes of the two lists are compared.
- `Panes.KEEPS = false` gives every pane every frame, as upstream does. Two specs play the interface both ways and compare the
  pictures: `tests/view/Panes.spec` (random scenes, and each reason to be due by itself) and `tests/roblox/Panes.spec` (the whole
  client: the menu, a game, its dialogs, chat, another window).

### What to mind

- Whoever adds, removes or resizes an element needs nothing: that invalidates the layout up to the pane, and it shows in the next frame.
  A change of a color or of a flag from outside of the scene shows a fifth of a second later at most.
- A text that moves in steps (a clock, a moving name, a count) belongs in a label that asks for it: `table:label(function)` or
  `Label.setTextProv`. Such labels are asked in each of the interface's frames, whatever their pane waits, and each step is in its frame.
  A text that an `update` sets with `setText` is up to a fifth of a second late.
- What has to follow something in the world faster is hurried by `Screen` (`follow`, `point`).
- `Time.delta` in an element's `act` or `draw` is what went by since the pane's last one, and nothing while it was hidden.
- A step of the draw list that isn't a scissor (a planet's mesh, the editor's floor, a buffer) has its pane drawn in each of the
  interface's frames, since `Charts`, `Sheets` and `Scene` work on over several frames.
- `Core.scene:act(0)` from within an element's update acts its pane alone.
- What an update does besides its own picture has to be right when it runs five times a second. What the game goes by belongs on
  `Trigger.update` (a camera, music that is to wait, what the pointer passes over), or `Screen.follow` hurries its pane (what is open of a
  building). Fine as they are: a key or a button that is asked for, since a press has all of them acted; what fades or counts by
  `Time.delta`; anything in a dialog that shows something else each time, or draws a planet or the editor's floor, for that has every
  frame. After a wait, `Time.delta` has the time from before a press too, so what is held must not count from there.

## Measuring

```sh
FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/interface.txt   # each fragment and dialog by itself
sh tools/before.sh origin/main
FPS=30 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt
MENU=1 FPS=15 MODE=campaign SECTOR=serpulo-27 WINDOW=911x416 sh tools/frame/pair.sh build/before tools/bases/client.txt
```

What one time of each costs in a container, in ms, interpreted (`interface.txt`), with nothing kept:

| | elements | commands | act | draw | show |
| --- | ---: | ---: | ---: | ---: | ---: |
| minimap (no units) | 3 | 16 | 0.01 | 0.06 | 0.04 |
| waves, menu button | 23 | 70 | 0.03 | 0.16 | 0.20 |
| items of the core | 17 | 24 | 0.03 | 0.07 | 0.07 |
| "enemy spawn near", clear | 3 | 55 | 0.01 | 0.05 | 0.04 |
| blocks to build | 67 | 78 | 0.25 | 0.42 | 0.17 |
| the same, pointing at a turret | 81 | 150 | 0.27 | 0.69 | 0.34 |
| chat, 5 lines | 1 | 267 | 0.00 | 0.20 | 0.44 |
| list of players, 1 | 17 | 96 | 0.03 | 0.20 | 0.22 |
| tech tree | 43 | 235 | 0.16 | 0.64 | 0.43 |
| database | 918 | 399 | 0.83 | 1.76 | 0.61 |
| settings | 32 | 132 | 0.02 | 0.28 | 0.31 |

## Slices

1. `lane/hud-01-panes`: the panes. In the fight at 30 frames a second, in a container, interpreted, three runs in turns, a frame's mean:
   `Screen.frame` 2.58 → 0.85 ms, of which `UI.update` 1.42 → 0.67. The whole frame takes 0.90 of the time in the fight, 0.92 in the factory
   and 0.97 to 1.00 in the largest base, by `tools/frame/pair`.

2. `lane/hud-02-tooltips`, from main and not from the first: opening the database, one frame of 47 → 24 ms. `Tooltip.later` makes a
   tooltip's container when it is first shown, and a constructor's own fields don't go through `Element.__newindex`. That branch has
   two scripts for `tools/play`: `open.txt` (what opening each thing takes) and `busy.txt` (a turret pointed at, a block held, the
   database open).

3. `lane/hud-03-beyond`, from the train with the first two: what the interface does besides its picture. Every `update`, `act`, `draw` and
   `visible` of `src/core`, `src/view` and `roblox/client` was read. Late were: the inventory, the options of a building and those of a plan, which
   hide once it is gone and decide till then what a tap does; holding an item in the inventory, which took one after as little as 8 ticks
   and not 20; the hint for derelict buildings, which missed a pointer that passes over one; and the editor's sounds, under which the music went
   on in every other frame. `tests/roblox/PanesBeyond.spec` has each, and that the editor's view and the planets' camera move in every frame.
   `tests/roblox/Panes.spec` also asks that each layer on the screen belongs to a pane.

4. `lane/hud-04-screens`, from the third: the screens a player opens most. While a dialog is over the world, that is drawn every 8 ticks and
   not every other frame, and every 30 under a dialog that is all black (`roblox/client/Behind`, asked by `Stage.canRest`): a dialog lays nine
   tenths of black over everything. What moves glides on in each frame, a press, a dialog that comes or goes and a camera that sees more are
   drawn at once, as before. The database acts and draws the icons in view alone (`DatabaseDialog`'s `onlySeen`), where the scene has panes. In the
   fight, a container, interpreted, `tools/frame/pair`, three runs in turns at 30 frames a second, a frame's mean and what 95 in 100 are
   within, in ms: the menu 11.4 → 9.5 and 20.3 → 18.9, the database 14.7 → 10.5 and 23.8 → 20.1, the tech tree 12.2 → 10.5 and 20.4 → 20.3.
   At 60, one run: the menu 10.3 → 7.4, the database 12.5 → 7.9. `tests/roblox/Dialogs.spec` counts the world's draws, and compares the
   database's picture with that of all icons, scrolled to five places.

5. `lane/hud-05-opening`, from the fourth: the frame that opens the database takes 30 ms, with the game in it, and took 46; at worst 37 and 61. The
   five after it take 3 more each (a container, interpreted, twelve openings each, in turns). `DatabaseDialog.rebuild(true)` makes the lists with their
   place alone, and `fill` the icons, 48 a frame, while the dialog fades in. Only as it opens and isn't scrolled: a search, another planet and
   another window have all of them at once, since there nothing hides that some come later. `tests/roblox/Dialogs.spec` asks that nothing
   moves meanwhile, and that it ends as when all are made at once.

6. `lane/hud-06-steps`, from the eleventh batch: what moves in steps. A pane that shows the same waits longer each time, so each step of a
   text that changes less often than the interface has frames came up to 8 frames late, and unevenly: the clock to the next wave, the timers of
   objectives and of unit factories, the text that a mode shows, moving names in the list of players. Now a pane knows the labels that asked
   for their text as it was acted (`Panes.reads`), and asks them in every frame between. What fades or blinks changes in every frame, and was
   never late. A text alone doesn't have its pane polled again, as any other change does: a kill costs the waves' pane one drawing.
   For the small map, units come in their group's order, and a turn is told once it moves an edge by a quarter of a pixel, so that a dot
   keeps its label and hears less. In the fight, with a unit killed 2 or 3 times a second, in a container, interpreted, three runs in turns: `Screen.frame` 1.11 → 1.00 ms
   a frame at 60 frames a second and 1.75 → 1.46 at 30, and what the map tells Roblox (place, turn, level) 45 → 30 and 87 → 56 a frame. By
   `tools/frame/pair` the whole frame is the same, within 2 in 100, and so are the long ones.

7. `lane/hud-07-menu`: the menu in a world. In a campaign a computer's has Planet Map and Research on top, as upstream's phone has them
   (`PausedDialog.ways`). It lays itself out for the room there is (`PausedDialog.room`, `Fitting.add`): upstream's first row lies over the
   title on a low window, and nothing scrolls there, since the content is in a stack. Rows get lower, down to 40, and then stand beside each other; a phone's
   buttons get smaller, in more columns. A place has entries of its own in it (`PausedDialog.own`, `roblox/shared/Entries`), and hears `pressed`.
   `tests/roblox/Entries.spec` has the menu in seven windows with 0, 1, 4 and 12 of them, and each step from the option to the event.

8. `lane/hud-08-top`: the top of the screen is one band (`roblox/client/Band`), in the part of Roblox's top bar that its own buttons leave free
   (`HostGraphics.getTopBar`, by `GetInsetArea(TopbarSafeInsets)`). It has the menu's button and the core's items at a computer, and upstream's
   five buttons on a phone. The box with the waves hangs from it, and the small map goes up beside it. The items have two rows, as high
   as Roblox's bar, or three where the window is narrow, and all under the band goes down for that (`CoreItemsDisplay.across`). Without what
   Roblox says is free, or without room, everything is where it was: the items alone under some 750 points of width, where fewer than three
   fit between the button and the map, and a phone's buttons where it is narrower than some 390. Backquote opens the menu as Backspace does, and the button has what is
   on that key on the player's keyboard. While Roblox's own menu is open the game takes no key, and a text field gives up the focus.
   `tests/roblox/Band.spec` has it in five windows, and as Roblox takes its bar and gives it back.

9. `lane/hud-09-meet`: nothing of the HUD meets in a low window.
   - The small map gives way to the blocks to build (`Band`). It is as large as they leave it room for while they say what most blocks cost, down
     to 90 units of its 150: about 110 at 1140x520 and 90 at 911x416. Where that is too little it goes to the left of them, under the band, and
     back to its corner two seconds after there is room again, since that box comes and goes with the pointer. Where the blocks reach up to the
     band itself, the items end before them, in up to four rows, and the menu's button may lose its word for that but keeps its key.
   - What stands at the bottom in the middle has one place (`roblox/client/Foot`): the box after a captured sector, over it a schematic's controls and the
     hints for building. Where they would reach the player's unit they stand to the left of the lowest. All of it is over the chat's lines while
     these are read, and over the blocks to build on a phone held upright. It is found by its layout, a table over the whole screen with its content at
     the bottom in the middle, so that what a later slice adds there needs no entry.
   - The objectives' texts (`src/view/Signs`) go around all of that as before. With the box, the hints and a chosen block all at 911x416 no
     free room is left for a long one, which then lies under the blocks; a captured sector has no objectives any more.
   - The lines that a place tells (`Toasts`) go under the map and the box with the waves while the map is beside the blocks and there is too little
     room between them, and are broken anew for the room that they have.
   - `tests/roblox/Foot.spec` has the three together in three windows and the box on four phones, `Band.spec` the map in three windows and on three phones.

## Tried, and left out

- Polling a pane 30 times a second for 1.25 seconds after each change, for the steps: right too, but each kill then has the waves' pane drawn
  at 0.4 ms in every one of the interface's frames.

- The block's info 15 times a second while something in the world is pointed at: no gain in three runs at 30 frames a second, nor in three at 60
  (0.98 to 1.02 of the time).

- `Group.act` leaving out groups that have nothing to act, with a mark that `update`, `visible`, `addAction` and `addChild` take away. It
  was right (random trees, acted with and without), and saved nothing: the database's 237 icons that are unlocked have an update each,
  and in the rest of the interface asking for the mark costs what going through it did.
- A dialog that waits longer than a thirtieth of a second while it shows the same. A dialog is to have its frames, and a spec says so.
- `Tooltip.new` itself making the container later: Java's vectors (`Widgets.spec`) see that its contents run at once.

## What is left

On a slow client it is more, since the interface goes by the clock and not by frames: [interface.md](interface.md) has it at 10 frames a second, and the small map's
units.

In the fight at 60 frames a second the interface takes 0.75 ms of a frame of 11 to 12 (a container, interpreted, on a quiet machine). By pane, drawing
and acting: the small map 0.09, the blocks to build 0.08, the waves 0.08, the items 0.03, the chat 0.02. Most of the last four is asking again what
turns out the same, 5 times a second, for bars, colors and what shows or hides. Less often would be seen. The rest is showing what changed, and finding what the
pointer is on. No single part is worth a slice any more. While a turret is pointed at it takes 1.6 at 30, since the block's info
changes in each of its frames.

Opening takes one frame more, in ms: the categories of blocks 5.5 to 6.8, the tech tree 4.5 to 5.4 and the settings 4.2 to 4.5
(`tools/play/open.txt`). A letter in the database's search makes it anew, 23 at most. Behind a dialog, most of a frame is the game's own update, which goes on.
