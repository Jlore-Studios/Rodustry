# Lane: host

See [LANES.md](../LANES.md). What lets another place than the demo carry the game: its own server script starts it, on its
own terms. [API.md](../API.md), "Places", is all that such a place's builder reads, so whatever changes here changes there too.
[server.md](server.md) has the modules that run the game, and [ui.md](ui.md) the client.

## How it works

`roblox/server` is one ModuleScript, `RodustryServer`, with its parts inside it. Nothing in it starts by itself.
`Server.start(options)` (`roblox/server/init.luau`) checks the options, makes the first world, and only then the remotes and
folders that a client can find: if the options or the world can't be, nothing has begun and the place may start again with
others. The demo place is a caller like any other, `roblox/demo/server.server.luau`, and `demo.project.json` puts the two in
ServerScriptService side by side.

- **A place's functions** go through `Guard`. An error is a warning in the console and stops nothing. `Guard.tell` runs one
  whose answer nobody needs in a thread of its own. `Guard.ask` hands its answer on once it is there: at once, in the caller's
  thread, if the function doesn't yield.
- **While a function thinks** (`rounds`, `mayEnter`), the world runs on, or stands still if it is over. The answer counts only
  for who and what it was asked for: the player may have left, and the round may have ended.
- **The first round's `rounds` is the exception:** its error is `start`'s own, and `start` yields if it does.

### The client

`roblox/client` still starts by itself: a place puts it in StarterPlayerScripts and has no script of its own to write. What the
place says to it (`straight`, `leaves`, `menu`, `paused`) are attributes of the `RodustryRemotes` folder (`shared/Remotes`), which are
there before the folder is, so a client that has found the folder has them all. Without them the client is the demo's.

`client/Place` goes by them: into the world once the game has loaded, and out of it for good. A player is done here once they
aren't a net client, the game's state is the menu's, nothing loads and no dialog is open, so that they have read why. Then the
client sends the intent `quit`, the server takes them out of the world and tells the place (`onLeave`). If the player is still
here after 15 seconds, the loading screen's button brings them back.

## Decisions

- **One server for each place server, started once.** The API has one world per VM.
- **What `start` returns is a handle with seven functions**, and no fields that a place may use. It answers after `stop` too, with
  nothing.
- **`most` leaves admins aside**, and one who is in and enters anew is no more than they were.
- **`Server.stop` lets everyone out before it saves their files**, and `BindToClose` saves them whatever the place does.
- **The menus' entries are cut in the port's own menus** (`MenuFragment.entries`, `PausedDialog.entries`), which show upstream's
  layout to the letter when these are nil. To hide buttons from outside would leave their gaps.
- **A place can leave out `"about"`**, where the credits and the license are, but API.md says what it owes its players then.
- **No option for the clock, the text filter or the remotes.** A place that swaps the filter would answer for what Roblox
  wants filtered.
- **A round that can't be made** falls back to what the last one was made of, with a warning, so that a fault in a playlist
  doesn't end a server with players in it.

## Tests

`tests/roblox/hosted.luau` is a place under Lune: its server as its script starts it, machines of players, a clock and a
Heartbeat that the test moves. `Server.spec` goes by it alone. `Game.spec` and the others test the parts.

## Done

1. `lane/host-01-server`: `Server.start`. Mutation check: 311 deliberate faults in the changed lines of `Game`, `init`, `Guard`,
   `Runner` and `Kept`, against `Server.spec`, 44 of which it didn't catch at first. Those that a place or a player could notice
   are tested now. The rest are the wording of messages, clean-up of what has stopped anyway, and what other paths do too.

2. `lane/host-02-client`: what a place says to the client, `docs/API.md`'s "Places" with a whole script, and `Places.spec`, which
   runs that script and holds the names in it to the code. `Place.spec` plays the client in a place. Mutation check: 174 faults,
   34 of which the specs didn't catch at first. Tests hold what a player could notice of them: how the entries that are left are
   laid out, and coming and going more than once. The rest change nothing that shows.

## Needs a person

What only Studio can show is in each pull request, as steps.
