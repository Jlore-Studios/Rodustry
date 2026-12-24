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

## Decisions

- The place is told of a new schematic after the player has it on the screen, not before. The screen would else wait for the place
  at every click, and a phone that goes away would lose it. So a refused one is there for some seconds and goes again.
- Ids are the place's to choose for what it lists, and the server's (GUIDs) for new ones: then `save` can be tried twice by a place without
  making two.
- `mostSchematics` stays the one way to say how many there can be, with and without `schematics`.

## Looked at and found right

- The files of a regular `store` beside `schematics`: settings and saves are kept as ever, old schematics neither shown nor touched.
- Changes before the first files were asked for, after the player left, in the main menu, while a world is made, and after `letOut`.
- Bytes that are no schematic, ones that inflate to megabytes, too many changes, ids that would be paths.
