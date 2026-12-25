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
5. `lane/places-05-builder`: a small place made by docs/API.md alone, `tests/roblox/Builder.spec`, which plays each mode from round to round by
   functions and by messages and holds the two to be the same. What it found:
   - `server:save()` in Hex PvP and Tower Defense gave a map without its round. A server that went on with it, as the page's own script does,
     had a world that never ended. It is nil there now.
   - Their events and `status().round.number` always said round 1. They have the number of the event `world` now.
   - Their map was called "unknown" if `rounds` gave no name.
   - What a place gave wrongly and wasn't told: a playlist that is no table or has a misspelled field played survival, a store without
     `save` was taken, `mayEnter = true` by messages let everyone in. `stop(5)` failed halfway.
   - The page: what each round has to say of itself, `joined` in each round, the hexes that nobody has, a script for name styles that
     missed who was there before it, and all the commands that make the game's files and images.
   The page's scripts are run by `Places.spec` word for word, and its two Rojo projects were built by hand.
6. `lane/places-06-packs`: a pack that can't be is refused as the server starts, by its name and what of it.
   - Before, nothing of the option `packs` was looked at: 32 kinds of wrong ones started, and a player's machine showed nothing for them, or got no
     pack at all. `roblox/server/Packs` has `check` (the option), `checkFolder` (`Server.packsIn`) and `checkWorld` (a round's content packs, from
     `Game.make`).
   - What upstream only warns of in a content pack was in `world:packs()` and nowhere that a place sees. It is an error of the server's now.
   - `src/api/Packs` warns of two things more: a sprite whose name nothing in the packs has, and a sound that nobody has. The second is upstream's own
     warning, which only a client gives: `ContentParser.bringsAudio` has a server give it, while `Packs.load` runs and never else.
   - A pack's `sounds` went to the client, and nothing there ever read them. They are refused, with where the game's sounds are.
   - `server:nextRound()` said `true` for a round of `rounds`' that couldn't be, and of one given to it only that the log says why.
   - Tests: `tests/roblox/WrongPacks.spec`, `tests/api/Packs.spec`.
7. `lane/places-07-page`: the page's first half held to the code, and what a place gives wrongly while the server runs.
   - `tests/api/Page.spec` runs each script before "Places" as it stands, and holds the lists of functions, methods and intents to the code. Two
     scripts were wrong: the one for rounds made a second world beside the first, which is an error, and the one for the campaign did
     nothing at all, for Ann's client hadn't said `connectConfirm`.
   - `mayEnter` without a `return` kept everybody out, and the log said nothing.
   - A reason of more than 64 KB: `stop` failed halfway and didn't save the players' files, `letOut` failed with the player out already, and whom
     `mayEnter` refused heard nothing. A map's name as long let nobody in, and one that is a number or a table was shown as such.
     `Guard.wrongText` is the one check for all of them.
   - `letOut` said `false` for a user id, and `setAppearance` failed inside for one. The first is an error as for `say`, the second goes by it.
   - The page's project left out what `demo.project.json` sets: a place that is built from a file has the legacy chat then, without name styles and
     titles. And its commands had `tools/files` before `tools/sprites/run.sh`, which makes what `tools/files` draws the maps' pictures of: each
     player's game drew them itself. It said nothing of "Allow Mesh / Image APIs" and "Enable Studio Access to API Services", or of how
     `tools/sounds` is called. `Places.spec` holds the first two, and the project of the page was built by hand with Rojo.
   - `Builder.spec` plays a campaign too, by functions and by messages: a launch, a world in between, and the next server.
8. `lane/places-08-train`: the page and its specs with what the lanes watch and social added.
   - The page's list of a world's methods had no `watch` and `watchers`, it counted eleven functions of the server's for twelve, and named a field `maps` that
     the API doesn't have.
   - The specs take a table by its head (`Option`, `Function`, `Field`), for a section can have several. The fields of who watches are held to the
     code too, in both halves of the page, and the functions by messages.
   - `watch` and `tell` had the checks of `letOut` and `say` already. `Builder.spec` holds them now.
9. `lane/places-09-events`: the page once more by hand, with the events of lane social in it.
   - It said that only `wave`, `joined`, `left` and `chat` come in Hex PvP and Tower Defense besides the modes' own. `blocksBuilt`, `unitBuilt` and
     `watches` do too. The names taken in a PlayerGui were two of six.
   - `Page.spec` and `Places.spec` hold every event to the code, with its fields, and the options of `createWorld` and `join`, a campaign's server
     and the questions of the messages. `Builder.spec` builds in three modes, by functions and by messages.
10. `lane/places-10-train`: slice 9 joined into train m, whose page counted twelve functions of thirteen.
11. `lane/places-11-scripts`: the page's scripts as an owner would run them, found by somebody who had only the page.
   - The whole script kept every server's world under one key: with two servers each wrote over the other's. It goes by the server's own id now, which only
     reserved and private servers have, and the page has the lobby's script that reserves one.
   - A save that couldn't be played was written over by the next world five minutes later, without a word. It is put aside, with a warning.
   - It stopped keeping the world if there was none for a moment. The golden name came from an attribute that nothing set; it is a game pass's.
   - A campaign's server belonged to nobody, and all of them to the same key, wherever the server isn't a private one.
   - `Places.spec` runs all three.
12. `lane/places-12-reading`: the page for somebody who has never seen the port. The first commit only moves whole sections (the places first) and makes every
   "above" and "below" a link; `Page.spec` checks that each link has its heading. The next ones say things once, explain the port's words at the top, and give
   a first script of three lines, which `Places.spec` runs. Two readers who had only the page went over it, before and after.
   - Cut on purpose: what a campaign's player sees in the first minute, and half the numbers of what a campaign weighs (`tools/weight` has them).
   - The part of the API by itself was only put in order. Whoever builds a place doesn't need it.
13. `lane/places-13-pictures`: the content of a round's packs had no pictures once the world went on from a save, and the place had no way
   to give them: sprites named `dp-…` in its option `packs` were sent, but no machine put them in its atlas. They go with the world's
   own now, in every world that has content of its own.

## Decisions

- A name style is refused for its colors at the start, and not made lighter in silence: the place's owner picks the color. "Readable" is 4.5 to 1
  against black, for the names over units have a black outline and a dark backing, and the lists are dark. Between two colors it is mixed
  as light, which is never darker than both.
- A style is refused for a team's color (or `Pal.adminChat`) only if all its colors are near it. The numbered teams of Hex PvP have
  colors all around the wheel, and can't all be kept clear of. A name over a unit was the player's own color before, never the team's.
- A title has one color, a light gray that no team has, and can't have the game's icons: one of them is an admin's sign.
- The client takes `TextChatService.OnIncomingMessage` only with the first name style or title, for a place may have a function of its own there.
- A save of a round of Rodustry's own modes is nil and not an error: `if save ~= nil then` in a place's script is then right in every mode.
  `world:save()` of `src/api` still gives the map, as docs/API.md says.
- By messages, an option that is a function elsewhere is refused and not passed over. A server that everyone may enter is worse than none.
- With `nameStyles`, an id that isn't there is an error of `setAppearance`. Without, any id goes, as before: a client of the place's
  own may know it (`Assets.addNames`).
- In both chats a style that moves stands still: they show a line as it came.
- The place is told of a new schematic after the player has it on the screen, not before. The screen would else wait for the place
  at every click, and a phone that goes away would lose it. So a refused one is there for some seconds and goes again.
- Ids are the place's to choose for what it lists, and the server's (GUIDs) for new ones: then `save` can be tried twice by a place without
  making two.
- `mostSchematics` stays the one way to say how many there can be, with and without `schematics`.
- `Server.start` refuses what `createWorld` only warns of. The API's own caller can read `warnings`; the owner of a place has nothing that shows them.
- A sprite's name that the game doesn't have is an error, though a client of the place's own could draw it: a misspelled name looks like that too.
  Names of files (`clouds.png`, `cursor/hand`) and of a world's content (`dp-tin`) aren't looked at.
- `Packs.read` still takes a script's fields and leaves out the others, as its spec says. `checkFolder` looks at them before.

- `mayEnter`'s answers count as before, so what isn't `true` keeps a player out. A warning is enough for the place's owner, and to let somebody
  in for a fault in a script would be worse. `isAdmin` that returns nothing is a usual way to say no, and isn't warned of.
- An empty reason of `letOut` and `stop` is taken as it is. One of `mayEnter` isn't shown: the player reads that they can't enter now.

## Looked at and found right

- Misspelled options, rules, modes, configs, playlists, seeds, menus, targets and looks, and saves of garbage: each is an error that says which.
  After `stop`, the functions return what the page says.
- The intents: each has the fields of the page, and no field besides.
- Looks (`setAppearance`) before the player is in the world, over a new round, a new visit to the world, as a spectator, by `Player` and by id.
- The files of a regular `store` beside `schematics`: settings and saves are kept as ever, old schematics neither shown nor touched.
- Changes before the first files were asked for, after the player left, in the main menu, while a world is made, and after `letOut`.
- Bytes that are no schematic, ones that inflate to megabytes, too many changes, ids that would be paths.
- By the page, for each mode, both ways: rounds one after the other, `left`, `nextRound` with and without a save, `letOut`, `say`, looks, who only watches, `stop`.
  A save of a game that is already over shows its end for 12 seconds, and then the next round comes.
- The page's project, with a script and by messages, built by Rojo with nothing but this repository beside it. The numbers of the page (how often,
  how many, how long) against the server's constants.
- In a content pack: a color of any letters is some color, and a block without a `type` is a plain one, as in upstream (`Color.valueOf`). A wrong
  type of a value, an unknown item or class, JSON that isn't, and a sprite with `left` were refused with the pack and the part already.
- A round with content packs saved and gone on with, by `save`, by `rounds` and by `nextRound`: the content, its blocks, the patches and the
  map's name are there.

## Next

Nothing that this lane knows of. Not tried here, for it takes Roblox itself: the steps for Studio in the pull requests.
