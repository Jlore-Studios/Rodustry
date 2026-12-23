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

## Decisions

- **One server for each place server, started once.** The API has one world per VM.
- **What `start` returns is a handle with seven functions**, and no fields that a place may use. It answers after `stop` too, with
  nothing.
- **`most` leaves admins aside**, and one who is in and enters anew is no more than they were.
- **`Server.stop` lets everyone out before it saves their files**, and `BindToClose` saves them whatever the place does.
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

## Needs a person

What only Studio can show is in each pull request, as steps.
