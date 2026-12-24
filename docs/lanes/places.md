# Lane: places

See [LANES.md](../LANES.md). What a place built on the port can put into the game of its own, and what [API.md](../API.md) says of it. What
such a place has: `src/api`, `roblox/server` (`Server.start`), `roblox/messages` and `demo.project.json`. The lane [host](host.md) made
most of that, and this one adds to it.

## Done

1. `lane/places-01-schematics`: the schematics in a store of the place's own.
   - `Server.start`'s option `schematics`, four functions, or the questions `listSchematics`, `saveSchematic`, `renameSchematic` and
     `deleteSchematic` by messages. `roblox/server/SchematicStore` asks them; `Kept` has them in place of the files of `schematics/`.
   - The screen stays upstream's, for the player's machine has files as ever: a schematic of the place's is the file
     `schematics/<its id>.msch` there, and a change of the file is a `save`, `rename` or `delete`. Which of the first two, `SchematicStore`
     tells by the bytes: all but the name tag is the same.
   - What the place refuses goes back by the event `schematicsBack`, the files as they were and why. `roblox/client/Returned` puts them
     back (`HostFiles.restore`, `Schematics.reread`), unless the player has changed them again since.
   - A list that can't be had isn't an empty one: nothing can be changed on that visit.
   - A fault: a schematic whose name takes more than 184 bytes was never kept, for the server takes no longer name of a file.
     `Schematics.findFile` cuts the file's name now. The schematic's own is in the file.
2. `lane/places-02-say`: `server:say(player, text)`, by messages `say`: a text in a window with an OK on one player's screen.
   - It goes by the event `said`, not as the packet `infoMessage`: `HostNet` closes those as the next world comes. It waits for a player whose
     game is loading, 10 at most, and is gone with who leaves the place.
3. `lane/places-03-names`: name styles.
   - `src/net/NameStyles` is all of it that is no drawing: what can be one (`check`), the text that the clients get (`write`, `read`, in the
     attribute `NameStyles` of the remotes' folder), and a name as Mindustry's markup (`markup`) or as Roblox's rich text (`rich`).
   - Over the unit, `src/view/Appearances` hands the markup to the font. In the list, `PlayerListFragment.nameOf` is the port's own
     hook, which `Stage`'s appearances answer. In the game's chat, the server writes the markup. In Roblox's, `roblox/client/ChatNames`
     goes by the attribute `RodustryNameStyle` of the `Player`.
4. `lane/places-04-titles`: titles.
   - `src/net/Title` says what one can be and writes it. It is the third field of a look, behind a third tab in the packet's line, which is
     left out without one, so that the lines of the others are as they were.
   - It is behind the name, never in front: the name then stands where it stands for everybody. Over the unit `src/view/Appearances`
     draws it with the name, in the list `PlayerListFragment.titleOf` gives it. Both decide as they draw whether there is room, so nothing
     else on the screen lies otherwise for it.

## Decisions

- A name style is refused for its colors at the start, and not made lighter in silence: the place's owner picks the color. "Readable" is 4.5 to 1
  against black, for the names over units have a black outline and a dark backing, and the lists are dark. Between two colors it is mixed
  as light, which is never darker than both.
- A style is refused for a team's color (or `Pal.adminChat`) only if all its colors are near it. The numbered teams of Hex PvP have
  colors all around the wheel, and can't all be kept clear of. A name over a unit was the player's own color before, never the team's.
- A title has one color, a light gray that no team has, and can't have the game's icons: one of them is an admin's sign.
- The client takes `TextChatService.OnIncomingMessage` only with the first name style or title, for a place may have a function of its own there.
- With `nameStyles`, an id that isn't there is an error of `setAppearance`. Without, any id goes, as before: a client of the place's
  own may know it (`Assets.addNames`).
- In both chats a style that moves stands still: they show a line as it came.
- The place is told of a new schematic after the player has it on the screen, not before. The screen would else wait for the place
  at every click, and a phone that goes away would lose it. So a refused one is there for some seconds and goes again.
- Ids are the place's to choose for what it lists, and the server's (GUIDs) for new ones: then `save` can be tried twice by a place without
  making two.
- `mostSchematics` stays the one way to say how many there can be, with and without `schematics`.

## Looked at and found right

- Looks (`setAppearance`) before the player is in the world, over a new round, a new visit to the world, as a spectator, by `Player` and by id.
- The files of a regular `store` beside `schematics`: settings and saves are kept as ever, old schematics neither shown nor touched.
- Changes before the first files were asked for, after the player left, in the main menu, while a world is made, and after `letOut`.
- Bytes that are no schematic, ones that inflate to megabytes, too many changes, ids that would be paths.

## Next

1. A small place of one's own in tests, by docs/API.md word for word, for each mode, by functions and by messages. Fix what the page has wrong.
