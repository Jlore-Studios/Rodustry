# The screens lane

Every screen a player can reach, on a desktop and on a phone: does it open, fit, work, and let the player out again.

## How to look

- `tests/roblox/screens.luau` runs the whole client under Lune with upstream's texts and maps, on six sizes
  (`screens.SIZES`: 1920x1080, 1280x720, a phone of 852x393 with a notch, one of 956x440, one of 720x360, a tablet), with a mouse or with
  fingers. `it.faults()` says what a program can see is wrong with what lies on top: a text that shows its key, is cut off
  or is wider than its place, a button off the screen, under another or under something else, a list without room or one
  that is wider than its place and can't be moved. `it.press(element)` is a real finger, or the mouse, on it.
- `tests/roblox/everyscreen.luau` lists every screen with how to open it, and `everyscreen.visit` opens one at each size,
  looks, changes the size, looks again, and leaves it as a player would: by a button on a phone, by Backspace at a
  computer if there is none. The specs `Screens*.spec.luau` go through all the lists. A new screen gets a line there.
  What upstream does as well is left out by `UPSTREAMS` there, and only that. A small button is no fault of a visit.
- A spec is only worth something if it fails without the fix: `git stash push -- src roblox`, run it, `git stash pop`.
  What a module keeps (the hints know which were seen) stays for the next test in the same process.
- Letters are as wide there as Helvetica's, which isn't far from what Roblox shows. Only Studio shows the real ones.
- `MENU=1 PHONE=large sh tools/play/run.sh script.txt out.png` makes pictures (tools/play/client.luau). Look at them too:
  a program doesn't see what is ugly. They need upstream's sprites (`sh tools/sprites/run.sh`). If Maven Central answers
  429, a script in `~/.gradle/init.d` that puts a mirror of it first helps.

## Decisions

- Upstream leaves some dialogs to a phone's back key. Roblox's phones have none, so `roblox/client/WayOut` gives a dialog
  that the key closes a Back button, if it has no other button that closes it. The button does what the key does: a
  server's menu hears that nothing was chosen (-1).
- `cutscene setHud` of a world processor hides the interface. Upstream leaves the row with the menu's button on iOS, which
  has no back key either, and so do we on every phone. `OS.isIos` stays false: it also says where music is loaded from.
- Upstream counts a list's columns by the whole window. Beside a notch that is a column too many, and the cards at both
  ends were cut: `src/core/ui/Room` says how wide a list may be. It stands only where a cut was seen (maps, saves,
  schematics with their tags, effects, a launch's cores). Without margins it is the window's width.
- `roblox/client/Fitting`: a list in a dialog keeps 60 units of its height or all that is in it, and what is around it
  scrolls. Upstream lets it shrink to nothing, but there it has Roblox's 58 points more. A dialog whose content scrolls
  there grows for the scroll bar and with the window, which upstream has no need of: a text too long for the screen just
  runs off it there. A hint begins below the box of
  the wave for the same reason.

- A phone's prompt (`host/TextPrompt`): the field and its buttons are at the top, where the keyboard isn't. A message of
  more than two lines is under them and scrolls, and the keyboard then waits for a touch on the field (one of two lines
  is above, without its title: lane touch's). The field isn't wrapped: Roblox
  moves a text along with the cursor only then, and doesn't draw wrapped lines that have no room.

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
- At a computer, a list isn't laid out anew when the window gets smaller while its search field has the keys, so that its
  sides are cut until it is opened again. As upstream: `BaseDialog.onResize` asks for a dialog that has the focus. The
  weather and a launch's loadout are laid out only as they open, on every device. As upstream.
- What a block holds is written under it, below the screen's edge if the block is down there. As upstream.
- The players' list for a player and an admin, votes and what an admin does there; every hint; what there is to build,
  each category and with a block chosen; the kinds of "Game Over"; pause in a sector: on all sizes.
- Lines of chat lie over a long hint until they fade. The chat is where upstream has it.
- The way from the map editor into its map by Playtest, by "Edit In-Game", back by Quit and by the menu's button of a
  "Game Over", twice, and a map without a core: `Playtest.spec`. What happens in a playtest doesn't stay in the map.
- "Edit In-Game" begins to the right of what the editor shows, on a phone often outside of the map, all black, and the
  player flies back in. As upstream: it asks `MapView.project` for the middle of the window, which takes places in the
  view, and the view begins right of the tools.
- The console, which a setting gives, in the menu and in a game, on all sizes; at a computer its line lies over what is at
  the bottom, as upstream's does. The buttons of the screen work while it is open.
- Each button of the screens of a game, of the editor and of the dialogs with a list filled (schematics, saves, rules,
  loadouts, icons), pressed on the 852x393 phone, those of a game also on 720x360 and 1280x720. Of lists with more than a
  dozen buttons, the first twelve and then every few. No errors, and none that does nothing, but what is chosen already.
- A server's messages, questions and menus of a page of text, eight options in a row and long ones: everything scrolls. A
  menu's title, a toast, an announcement or the HUD's text that is one line wider than the screen runs off it at both ends,
  as upstream: a server breaks its lines itself.
- The campaign: the planets with a base chosen, a locked sector and an empty one, all the statistics that a base can have,
  abandoning it, launching to another sector and going back, by presses: `ScreensCampaign.spec`.
- Whether a player gets the interface for fingers is asked once, on joining (`HostApplication`): a tablet with a keyboard
  gets a computer's. With fingers, upstream's setting for a keyboard types straight into the fields, and keys close dialogs.

## Next

- Nothing is left that is known. What only Roblox can show is in the pull requests, under "To try in Studio".
