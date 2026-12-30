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
- **`client/Band`** (it was `MenuKey`) puts a button for the menu at the top left at a computer, with its key. It goes into the hud from
  outside, so the ported `HudFragment` stays upstream's. [hud.md](hud.md) has the rest of what it does.

### Units that jumped

An entity goes from one snapshot's state to the next in the time that was between their arrivals, as upstream has it. But Roblox
often hands two snapshots to the same frame, or to two in a row. In the first case the entity jumped to where the second has it,
and in the second it ran past that by as much again, which showed on flares: up to 50 units in a frame. The server now says how
often it sends them (the attribute `Interval` of the remote value `About`), and the client takes no less than that for the way
(`EntityIO.leastSpacing`). `HostNet.spec` plays snapshots that come late, in pairs and by turns: a flare of 3 units a frame went
up to 69 in one, and now goes 6 at most, never back.

### A world takes seconds to make

Roblox stops a script for good that runs some ten seconds without a pause, and no `pcall` catches that. A busy computer in Studio
took 12.6 seconds from `start` to the first world, and ten for a campaign's sector of 512 by 512 tiles.

- **Whoever has long work calls `Threads.rest`** (`src/core/arc/util/Threads`), and the host says what that does. `init`'s
  `resting` waits a frame once a tenth of a second has passed, but only in the thread that began the work: the core has threads
  of its own, which it goes on with itself.
- **`Game` has one gate for whatever can make a world**: a round's (`load`), a step, and an intent, for the last two can take a
  campaign to another sector. `shut` closes it and `reopen` opens it. While it is closed (`loading`), `tick` does nothing, and
  what comes from the players, an answer of the place's (`withWorld`), one of the text filter's (`Texts.settle`) and the
  functions of the handle (`settle`) all wait. An ordinary step or intent takes no tenth of a second, so it never rests.
- **A round's world is made in a thread of its own**, so that a place which cancels the thread that asked for it doesn't leave
  the server without one.
- **The clients are told first** (`worldDataBegin`), so they show the loading screen and not a world that stands still. For a
  sector `WorldReloader` says it, and `Game` sends what is there as the work rests for the first time after that.
- **A client waits as long as the server makes a world.** Upstream's gives up after 30 seconds without one ("failed to load
  data"). The server says that it is at it (the attribute `Making` of the remote value `About`), and `HostNet.update` has
  `NetClient` count from there. The loading screen's button is the way out.
- **If Roblox stops the thread all the same**, the next tick finds it dead, opens the gate and begins another round. A player's
  texts look at their thread in the same way, so that what they do next doesn't wait for ever.
- **What a place may save is whole.** `save` and `saveCampaign` don't wait: a place writes what it gets over the save it has.
  While the gate is closed `save` gives nil, and `saveCampaign` the state that `Campaign` took last. A launch that errors
  halfway, or whose thread was stopped, counts as a world that failed (`unmade`), so nobody plays or saves what it left.
- **A campaign that a place gives by `nextRound` is the server's own from the moment that the old world is gone**
  (`Campaign.begins`), with its state, planets and seed, so what `saveCampaign` answers is never the one before. That one is
  remembered (`before`) until the new one's world is there (`begun`), and is the server's own again if it can't be (`back`). The
  given table is copied, and the copy's state is kept the newest: a later world that can't be goes back to that, not to what the
  place gave.
- **If no world can be made any more**, the next tick errors, which stops the `Runner` and tells the place (`failed`).
- `tests/api/Rests.spec` holds every stretch between two rests to 300,000 runs of a loop's body, counted by `tests/steps.luau`.
  Before, Hex PvP's map was one of 7.7 million, 2.9 seconds in Studio. A campaign isn't in it yet: its longest are 740,000, as
  onset is saved, and 340,000, as a map's floors are read, some 0.3 and 0.1 seconds. What rests in `src` there is the campaign
  lane's.
- **`client/Waiting`** is what a player sees until the server's last remote is there.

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

5. `lane/host-07-start`: "A world takes seconds to make", above.
6. `lane/host-08-flares`: "Units that jumped", above.
7. `lane/host-09-given`: a campaign given by `nextRound`, there too. Six faults put into `Campaign` by hand, each found by a
   spec by now. A store is taken away in the specs with `store = false`: they said nil, which a table can't hold, and had one.
8. `lane/host-10-campaign-place`: `ServerCampaignPlace.spec` is a place's own script by docs/API.md, with the server's store and
   with its own keeping, while a launch loads: a guest comes, the owner leaves, everyone leaves, the server closes. The server
   needed no change. `tools/weight` measures what a long campaign weighs, and docs/API.md, "The campaign", has the numbers.
9. `lane/host-11-closing`: `saveCampaign` waits for a sector that loads as Roblox closes the server. The server knows by its own
   `BindToClose`, which `start` binds before the place can have its handle. After 15 seconds, or if the launch fails, it gives what it gave
   before: the last whole campaign. After `stop` it is nil as ever, for the store or another server may have the campaign by
   then. It isn't for `save`: a round that has just begun is nothing to lose.
10. `lane/host-12-small`: a campaign goes on in the sector played last, not the one landed on last (upstream notes only
   landings: `src/api/Campaign.luau` sees to it), what is researched is saved within half a minute, and the client asks the
   server for nothing before it is there, so that Roblox has no wait without an end to warn of.
11. `lane/host-13-schematics`: `mostSchematics`, how many schematics a player may keep, and the event `schematicsFull`.
    `server/Kept` decides: it takes the deletions of what waits first, so a rename or a swap at the limit is no new one, and a
    renamed one that has no room stays under its old name. While the place's function has no answer only schematics wait, 5 seconds at
    most, also at a player's last save. A failure counts as the last answer, or as no limit before there is one: a fault of a
    place's shouldn't cost a player their work. `client/Room` asks the server before it says no, so more room counts at once. The
    game's screens go through `Schematics.whenRoom` (`InputHandler.showSchematicSave`, `SchematicsDialog`), which without a limit
    just goes on. The count on the screen is `7/10`, as the bundles write such pairs, and the sentence about no room is
    `client/Notices`', in English only, for no bundle has one.

## Needs a person

What only Studio can show is in each pull request, as steps.
