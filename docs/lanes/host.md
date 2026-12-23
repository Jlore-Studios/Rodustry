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

### On the screen

- **How a Hex PvP round stands** is the `mission` of the player's rules (`Modes.standing`, by upstream's `setRule`), so it is in
  the box at the top left, on a screen of any size. Upstream's `setHudText` leaves room for a boss's health above its text, which
  puts it over the player's core on a small screen. What it takes the place of there is the number of enemy cores.
- **A notice that waits for an OK** (`infoMessage`) closes as another world comes, by `HostNet`, which has the packets in their
  order. Upstream's stays over the next round.
- **`client/MenuKey`** puts a button for the menu over the box with the waves at a computer, with its key, Backspace. It goes into
  the hud from outside, so the ported `HudFragment` stays upstream's.

### Units that jumped

An entity goes from one snapshot's state to the next in the time that was between their arrivals, as upstream has it. But Roblox
often hands two snapshots to the same frame, or to two in a row. In the first case the entity jumped to where the second has it,
and in the second it ran past that by as much again, which showed on flares: up to 50 units in a frame. The server now says how
often it sends them (the attribute `Interval` of the remote value `About`), and the client takes no less than that for the way
(`EntityIO.leastSpacing`). `HostNet.spec` plays snapshots that come late, in pairs and by turns: a flare of 3 units a frame went
up to 69 in one, and now goes 6 at most, never back.

### Many players

Found by reading for what grows with players, what a hostile machine can send and what isn't let go, and by `lune run
tools/place players=30`. Each has a spec.

| What | Now |
|---|---|
| Entity snapshots were 26 of the 28 KB a second that each player was sent. | The client reads with the API's `packetReader` and says which packets came (`packetsReceived`), so they are what changed: 12 KB a second in all. |
| Players teleported in together were each sent the world, some 20 ms of work, in one tick. | Five at once, then one a tick, while the world runs on (`Game.ENTERS_AT_ONCE`). Between two rounds it stands still for them, as before. |
| One machine could send a command to 1000 units 25 times a second: 100 ms of the server's second, and 98 KB a second to everyone else. | What a player does is counted in bytes, 64 KB at once and 8 KB a second (`Game.ACT_BYTES`). Movement and plans aren't: the server passes those on in its own time. |
| What was still on its way from a player who had left made them a seat that nobody removed, or held their files for good. | It is dropped (`gone`, in `init` and `Kept`). |
| A client that asked for packs while it was getting some, as a round began, never got the new ones. | It asks again for a while (`client/Packs.follow`). |
| Nobody had the sprites of a world's own content packs. | `server/Packs` lists them as one pack without a name, and `client/Packs` has them in the atlas while the player is in that world. |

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

3. `lane/host-03-crowd`: "Many players", above. The numbers are from 30 simulated players in two minutes of survival, on a cloud
   container. Its mutation check and the next slice's: 161 faults, 34 of which the specs didn't catch at first. Tests hold what
   a player or a place could notice of them.

4. `lane/host-05-screen`: "On the screen", above, from the first game on a real screen. Looked at with `tools/play` at 911 by 416,
   960 by 600 and the sizes of `PHONE`. Mutation check: 32 faults, 6 missed at first, of which those
   left change a line's look at most.

6. `lane/host-08-flares`: "Units that jumped", above.

## Needs a person

What only Studio can show is in each pull request, as steps.
