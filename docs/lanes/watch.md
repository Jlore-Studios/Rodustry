# Lane: watch

Somebody can watch a game without taking part in it. `docs/API.md`, "Watching", says what there is for whoever uses it. This is
for whoever goes on with it.

## How it works

Who watches has a connection as a player has, with `con.watching` (`src/api/Watchers.luau`), and a player entity that is **never
added** to the game (`con.player:add()` is never called). That one decision does most of the work: whatever counts, asks or
goes over `Groups.player` or a team's `players` hasn't got them, in upstream's code as in the modes'. What has to know of
them instead is what sends:

- `World.join` with `watches` makes the connection (`Watchers.add`) and lets `NetServer.connect` do the rest. `serve`'s assigner
  hands them to `Watchers.admit`: an entity id below zero, since the game's own ids go into its hash, and their view's team.
- `connectConfirm` goes to `Watchers.confirm`, not to `NetServer.connectConfirm`: no `PlayerJoin`, no message.
  `Connection.disconnect` calls `watching.left`, not `NetServer.onDisconnect`.
- `Intents.apply` has a list of its own for them (`watch`). What isn't on it is refused before anything reads it.
- What the server sends to all goes to every connection with `hasConnected`, theirs too. With fog, `Provider.watch` adds them to the
  players that `writeEntitySnapshotsTeam` writes for, and `writeWatched` writes for teams nobody plays in and for who sees everything
  (`Provider.unveiled`: the rule `fog` is off while something is written for them, their world and `setRules` too).
- The hook in upstream's `NetServer` is one field, `watchersOf(team)`: teammates' plans, `/t`, and that buildings are synced while
  nobody plays. It is nil while nobody watches.
- `Watchers.update`, after each step, says whom each follows (`choose`), whose view that is (`look`) and tells clients (`WatchNews`).

`con.player.team` is the view they have been sent. While there is fog it changes only with a new world (`show`), so it can lag
behind whom they follow, by `SHOWN`. `watching.home` is the last team that whom they followed played in: a player who is out of
a round is derelict, and with fog the watcher then sees nothing more, but mustn't get to another team that way.

### The place (`roblox/server/Game.luau`)

- A `Seat` has `watches`, what the place said (`watchesOf` checks it), and `at`, whom one with `canStep` went to. `apiWatches` makes the
  world's `watches` of both, whenever they join: at first, after `turn` and in each round.
- `cantWatch` is asked as they come, `follow` after every tick: who has nobody left to follow is let out (`dismiss`). It goes by the
  seats, so a player who loads the world again, or waits for the new round, is still there.
- `turn` makes a player a watcher and back: `worldDataBegin`, out of the world, and in again in the next tick, as a new round does it.
- They are `fresh` as they wait, so nobody's game stands still for them. While only they are there `idle` runs in place of
  `update`: `world:idle`, which sends snapshots of a paused game and steps nothing.
- The client's intent `play` is the server's own (`Game.take`), for who has `canPlay`. All else of theirs goes to the world as it is.

### The client (`src/view/Watching.luau`)

- `Watching.listen(Vars.netClient)` is called once for each NetClient (`roblox/client/Stage.luau`). All else is made as the server says that
  this player watches, and gone as the world is reset or they play: the line, the lock on the input (`InputHandler.inputLocks`),
  and what is hidden meanwhile (the list of blocks, the hints, the phone's buttons for building). Its `update` runs from
  `Trigger.update`, in each frame of the game: an element acts only when its pane is due (`src/view/Panes.luau`), 5 times a second at
  the least. So it asks the scene what is at a place (`hasMouse(x, y)`). Without one, that says what was there as the scene acted last.
- The input remembers what kind of unit its player had last, and takes the nearest one of it when that is gone, for its own screen
  alone. `take` clears that (`controlledType`), or a watcher's client shows them in somebody else's unit.
- Where the pointer is says how far a drag went. The input's deltas are of the last move only, and a frame can have several.
- What they ask is a packet `{ call = Watching.CALL, intent }`, which `roblox/client/host/Outbox.luau` passes on, as a campaign's.
- `PlayerListFragment` has two hooks for a host: `plays`, who belongs among the players, and `others`, what comes after them.
- `spectate` of a locked input returns false if they may not go to that player, so that the list says nothing then.
- `roblox/client/WatchPad.luau` is the gamepad. The port has no other input from one: the game is played with keys or fingers.

## Decided

- The line has an eye and the name in place of upstream's text `viewplayer`: that takes three lines on a phone in some
  languages. While nobody is there to follow it says `waiting.players`, and to who sees everything the map's name.

- Whoever is out in Hex PvP stays a player on the derelict team, as before. They count as one.
- With fog they are sent every building and what each team has discovered, as every player is: upstream's client hides that itself.
  A changed client of a player's can see it too. Units, plans, team chat and pings are what the server keeps back.
- Whom a watcher was given is followed also after they lose. Another one is never chosen for them, unless they may step.
- They have no chat of their own: a word to the players is a part in the game, and commands go through chat.
- A place says a user id or a table with `watch`, the same in `mayEnter`, `server:watch` and the messages. What makes no sense lets nobody
  in: the place meant somebody who doesn't play, and they must not come in as a player for a typing error.
- One without `canStep` is let out when the player they watch leaves the world. The place's own word instead is `canStep`,
  `everything`, or `watch = true`.
- The admins' rights rest while they watch.

## Found on the way

- A world could play otherwise after another one: the flow fields' refresh went by the last world's time (`Host.reset`).
  `tests/api/WatchedGames.spec.luau` found it, with fog.

## Done

1. `lane/watch-01-server`: the world and the API.
2. `lane/watch-02-place`: the place: `mayEnter`'s answer, `server:watch`, `mostWatchers`, a still world, the messages.

The specs: `api/Watchers`, `api/WatchedGames` (whole games, with and without them), `net/WatchNews` and `roblox/Watching` (the place).
`tests/watching.luau` has what the first two share.
3. `lane/watch-03-view`: the client, with a mouse, fingers and a gamepad. `tests/roblox/WatchView.spec.luau` plays the whole client.
   To look at it: `sh tools/play/run.sh` with a script that says `friend("Bo")`, then in `server(...)`
   `started:watch(player, { watch = userId, canStep = true })`, the players being in `started:players()`.

## Tried

**In Studio**, by the coordinator on 2026-12-24, with two clients on one server (`StudioTestService:ExecuteMultiplayerTestAsync`, from the
command bar or the MCP server):

- `server:watch(two, { watch = one.UserId })` returned true, and two was back in the world within 6 seconds. `players()` had them as
  `derelict` with `watcher`, `watches` and the place of whom they watch.
- As one flew 12 tiles right and 8 up, two's camera followed 0.1 to 0.4 seconds behind, and came to rest at the same tenth of a tile.
- Two had the name and Quit at the bottom and no unit, and a try to place a conveyor built nothing. One's list had two in a line
  of their own with whom they watch, and 1 player at the top.
- `server:watch(two, false)` had them play again, with a unit at the core. When they left, the list had one alone.

**With `tools/play`** (three clients in processes of their own, the watcher with a small phone's screen and fingers):

- With fog, a watcher who flies away sees it end where it does on the watched player's own screen.
- The arrow goes to another player and the camera with it. While that one is dead it goes to the core, and to their new unit after.
- In Hex PvP the watched player loses their last core: the camera stays where it was, and nobody is let out.
- `server:nextRound()`: they follow the same player in the new world, also one who had lost.

Not tried on Roblox: a gamepad (`roblox/client/WatchPad.luau`), and two real phones.

## Next

Nothing that this lane needs. What could come: whoever is out in Hex PvP gets this view by itself. A place can do it today, with
`server:watch(player, { watch = true, canStep = true })` as it hears `playerOut`, but they then no longer count as a player of that round.
