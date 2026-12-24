# The screens lane

Every screen a player can reach, on a desktop and on a phone: does it open, fit, work, and let the player out again.

## How to look

- `tests/roblox/screens.luau` runs the whole client under Lune with upstream's texts and maps, on five sizes
  (`screens.SIZES`: 1920x1080, 1280x720, a phone of 852x393 with a notch, one of 720x360, a tablet), with a mouse or with
  fingers. `it.faults()` says what a program can see is wrong with what lies on top: a text that shows its key, is cut off
  or is wider than its place, a button off the screen, under another or under something else, a list without room or one
  that is wider than its place and can't be moved. `it.press(element)` is a real finger, or the mouse, on it.
- Letters are as wide there as Helvetica's, which isn't far from what Roblox shows. Only Studio shows the real ones.
- `MENU=1 PHONE=large sh tools/play/run.sh script.txt out.png` makes pictures (tools/play/client.luau). Look at them too:
  a program doesn't see what is ugly.

## Decisions

- Upstream leaves some dialogs to a phone's back key. Roblox's phones have none, so `roblox/client/WayOut` gives a dialog
  that the key closes a Back button, if it has no other button that closes it. The button does what the key does: a
  server's menu hears that nothing was chosen (-1).
- `cutscene setHud` of a world processor hides the interface. Upstream leaves the row with the menu's button on iOS, which
  has no back key either, and so do we on every phone. `OS.isIos` stays false: it also says where music is loaded from.

## Looked at and right

"As upstream" means that Java's code does the same, however strange it looks.

- Everything in the main menu, the settings with each of their pages, the database, the tech tree, the planets, custom games
  with filters and rules, the maps, saves, join, schematics (info, import, export, edit, tags), language, controls,
  effects, bans, admins, mods, host, about: opened twice, resized while open and closed, on all sizes. No errors.
- Each button of the main menu's dialogs clicked, and those of what they open, on the 852x393 phone. No errors.
- The map editor with its menu, import, export, generate, filters, resize, sector generate, map info, rules (loadout,
  banned blocks and units, weather), waves, objectives, locales, processors and assets, on both phones. No errors.
- In a game: the configuration of every configurable block, with its buttons, and the inventory of every block that holds
  items, on the phone and on 1280x720. No errors. Chat, players, map, pause, game over, the block's information, the
  program editor: pictures on both phones.
- On a phone nothing of the interface is under the notch or Roblox's bar.
- Checkboxes and the small pictures beside them are 20 points high on a phone (rules, the editor's Show Blocks, the logic
  editor's add, copy and remove): as upstream, whose are as small.
- The lists of languages, maps and rules are a little wider than their place: the bar lies over their margin. As upstream.
- "Planet Items" in the tech tree is covered by its own empty list, so that a click on its right half does nothing. It is
  only so while there are no items to show. As upstream: a collapsed list isn't laid out, and is 150 by 150.
- The squares with the units' colors under the graph of the waves can't be seen before the graph changes. As upstream:
  their color takes the transparency that the dialog has as it starts to fade in (`WaveGraph.color`, `Tmp.c1`).
- The campaign's "Select Starting Campaign" has no Back, on a desktop either: a player chooses a planet, and can leave
  then. As upstream.
- "Congratulations" at a campaign's end takes six seconds to come up from under the screen. As upstream.
- The buttons of the join dialog and of the lists of maps lie over the end of the list, which scrolls on. As upstream.
- At a desktop, Backspace doesn't close a dialog while a text field has the keys (it deletes there). The Back button does.

## Next

- A spec that opens all of them at all sizes.
- The screens in a server's world: players, admin, trace.
