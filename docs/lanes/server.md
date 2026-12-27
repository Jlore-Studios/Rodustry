# Lane: server

See [LANES.md](../LANES.md). The game behind the Roblox demo place: the server side of M16 of [PLAN.md](../PLAN.md), in
`roblox/server` and `roblox/shared`. `ui` has `roblox/client`, and `view` its `render` folder.

## How it works

One world of the public API ([API.md](../API.md)) after another, a round each, on `Runner`'s sixty ticks a second.

| Module | What it does |
|---|---|
| `server/init` | What a place's script calls, `Server.start` ([host.md](host.md)): puts the ones below together. |
| `demo/server.server` | The demo place's script. |
| `server/Game` | The rounds and the players in them: `enter`, `leave`, kicks, a round's end, a world that fails. |
| `server/Link` | The remotes: intents that are well formed and not too many go in, a player's packets go out. |
| `server/Texts` | Between a player's intents and the world: no text gets in before the filter has seen it. |
| `server/Code` | The words in a processor's code, for the filter. |
| `server/TextFilter` | The filter itself, a hook. `TextService` is the default. |
| `server/Kept` | The files that players keep: to their machine when it asks, and their changes into the store. |
| `server/Store` | Where those files are between visits: an interface. A `DataStoreService` one is the default. |
| `server/Packs` | Content packs: the Roblox assets that show the content, for each player on demand. |
| `server/ContentFilter` | Whose content an asset is, by its name, and whether a world's planets have it. |
| `server/Playlist` | What the place plays: a mode and its maps in turn, by two attributes of `ServerStorage`. |
| `server/Rounds` | The demo's own map, "ridges". |
| `server/Modes` | What each mode's players are told, where they look first, and Tower Defense's `/break`. |
| `server/Admins` | Who is an admin, by an attribute of `ServerStorage`. |
| `shared/Plain` | An intent as bytes and back. |
| `shared/Frames` | Packets as a stream cut into chunks, or in bundles. |
| `shared/KeptFiles` | A player's files, and what changed in them, as chunks. |
| `client/Link` | The client's end. |
| `client/Kept` | The client's end of the kept files. |
| `client/Packs` | The client's end of the packs: into `render/Assets`. |
| `client/Printed` | What a player may see of a text that a processor prints. |

What goes over the remotes (`shared/Remotes`):

- `Intents`, client to server: one intent, a table as `Plain` encodes it. Three types are the server's own and no world's:
  `{ type = "enter", session, mobile?, color?, names? }`, `{ type = "leave" }` and `{ type = "quit" }`, from a player who is done here.
  `packetsReceived`, some ten times a second, says which snapshots came. `names` stands for the content that the client has: the
  world that it is sent leaves out what both have (`src/net/WorldPack`).
- `Packets`, server to client, reliable: the player's session, then the next chunk of the stream of packets that must
  arrive. A packet that may be lost but is too large for an unreliable event is in it too.
- `Snapshots`, server to client, unreliable: the session, then a bundle of packets that may be lost, 960 bytes at most. The
  snapshots are what changed since one that has come (`src/net/EntityDeltas`).
- `Events`, server to client: a name and its data, for what isn't the game's own: `textRefused`, with why
  (`"chat"`, `"code"`, `"filter"` or `"soon"`), and `notKept`, with the name of a file that there is no room for, or
  with none when nothing more of this visit is kept.
- `About`, a `StringValue`: what the server says of itself to whoever isn't in its world, as upstream's server answers a
  ping (`NetworkIO.writeServerData`, in Base64): its name, the map, the wave, the mode, who plays. Set as a round begins and
  every second, and Roblox brings it to every client, so none has to ask.
- `RodustryKept`, a `RemoteFunction`: chunk by chunk, the files that the player's last visit left.
- `RodustryPacks`, a `RemoteFunction`: with no name, the packs there are for the player; with one, that pack. A pack's
  Instances go into a folder of the player's `PlayerGui`, `RodustryPacks`.
- `RodustryKeep`, client to server: the next chunk of what the player changed.

## Done

1. `lane/server-02-game`: the game. (The payloads lane was to do this and hadn't begun, so there is no 01.)
   Mutation check: 569 deliberate faults in the new modules, 88 of which no test caught at first. Specs added since catch
   all but 26 of those. The 26 change nothing that anyone could see, or only a limit by a little.
2. `lane/server-03-files`: the files a player keeps. Mutation check: 200 deliberate faults, 33 of which no test caught at
   first. Those that anyone could notice are tested now.
3. `lane/server-04-packs`: content packs, through the content filter. Mutation check: 82 deliberate faults, 5 of which no
   test caught at first; two of those mattered, and are tested now.
4. `lane/server-05-version` (#270): the server names the version that the client does.
5. `lane/server-06-card`: what the server says of itself before a player joins, for the Join dialog's card. `Rounds` gives a
   round's map a name.
6. `lane/server-07-full-place`: a full place under Lune, measured, and what that showed to be too much ("A full place",
   below). Mutation check: some 90 deliberate faults in the changed code, 9 of which no test caught at first. One
   mattered, and is tested now. The other 8 change nothing that anyone could see, or a limit by a little. Four of the
   places where the server lets go of a player were also broken by hand, and `FullPlace.spec` caught each.
7. `lane/server-08-modes`: Hex PvP, Tower Defense, and upstream's maps in its four modes. The server has the classes
   settled (`Api.settleClasses`) once it has a world. Mutation check: 139 deliberate faults, 9 of which no test
   caught. Six were in a check that the API makes anyway, which is gone, one is tested in `Game.spec`, one is tested now, and
   the last starts a maximum at 1 byte.

8. `lane/server-09-together`: several players in one place, played with two and three clients of `tools/play` on one
   server, in every mode, and what that found:
   - A team sees what its players plan to build (`clientPlanSnapshot`), and everyone is told who comes and who goes.
   - An admin's tools in the list of players reach the server (`adminRequest`), and who is one is an attribute.
   - Who is kicked or banned stays out in the next round too. The world has the date now.
   - A menu that a server's code built is answered (`menuBuilderChoose`), and what is typed in one is filtered.
   - Each round says what there is to do in it, and who comes when it is over is told when the next begins.
   - Hex PvP begins at one's own hex on a phone too, and for a spectator at the leader's: both saw the map's black corner.
   - `attack` and `pvp` on a map with one side were over at once, again and again. Such a map is refused now.
   - A break vote pings its building, and `/help` offers only commands that are taken.
   Mutation check: 44 deliberate faults, 3 of which no test caught at first. Two are tested now, and one is a wording that
   no player can meet yet.

## What the place plays

`ServerStorage` has three attributes, which `demo.project.json` sets and anyone can change in Studio:

- `RodustryMode`: `survival` (the default), `attack`, `sandbox`, `pvp`, `hexPvp` or `towerDefense`.
- `RodustryMaps`: maps by name with commas between them, played in turn. For upstream's modes they are files of
  `maps/default` without the ending (`fork, glacier`), which `lune run tools/files` puts in the place, and `ridges`, the
  demo's own, which is also what they play without any. `attack` and `pvp` need a map with
  cores of two teams: of upstream's `veins`, `glacier` and `passage`, or one that is added. The API's `mapSuits` counts them, as
  upstream does.
  `towerDefense` has `Switchback`, `Spiral` and `Longshore`, and plays all three without any. `hexPvp` takes none.

- `RodustryAdmins`: the user ids of the place's admins, with commas between them. Nobody is one without it.
- `RodustryOwners` and `RodustryCampaign`, if the mode is `campaign`: whose it is, and what it is kept as
  (`roblox/demo/server.server.luau`).

A choice that can't be played is an error as the server starts, which says why.

What the players of Rodustry's own modes see, all of it packets that upstream's clients know: in Hex PvP the time left and
their hexes at the top of the screen, and a toast when they take a hex, lose one, or are out; in Tower Defense the votes,
in the chat; in both how the round ended, for 12 seconds.

A full place in each mode, as below but for four minutes and two rounds (`tools/place mode=hexPvp`):

| Mode | A tick, ms | What players send, ms a tick | KB a second to each | The most in a second | `enter`, ms | MB |
|---|---|---|---|---|---|---|
| `survival` | 3.4 to 4.2 | 1.0 to 1.1 | 28.7 | 36.2 | 18 | 108, 110 |
| `hexPvp` | 2.4 to 3.7 | 1.4 to 1.6 | 34 | 43.9 | 52 | 161, 161 |
| `towerDefense` | 2.2 to 3.3 | 0.8 to 1.2 | 28.5 | 34.8 | 15 | 97, 99 |

- **A Hex PvP round begins with a tick of 1.5 seconds,** the making of its map of 325 by 325 tiles. Two thirds of it is
  `HexGenerator`'s, the rest `World.endMapLoad`. Everyone is between two worlds then, so nobody is stopped in play.
- **The state snapshot is 1 KB in Hex PvP** and not 80 bytes, since it holds what is in the core of every team. That is
  5 KB a second to each player. Those over 958 bytes go on the reliable stream.
- **Whoever enters a Hex PvP round** costs the others a tick of some 50 ms, for the writing of the large world.

## A full place

`lune run tools/place` runs the demo place's own server script with 30 players for an hour of the game (its header has the
options). `tests/roblox/crowd.luau` is the players: they come over three minutes, build and take down a plot each, shoot,
write, command units, go back to the menu, leave in the middle of a file or of a world, and come back. One in six also
sends junk: random bytes, intents of nonsense, ones that are too large, and twice as many as a player may.
`tests/roblox/FullPlace.spec` is a short form with 14 players and two rounds. It fails if anything of a player who left is
still in memory.

An hour of six rounds, the modules compiled as a Roblox server does (`as=server`), on a cloud machine's core that other
work shared. 26 to 27 of the 30 are in the world at a time.

| Round | A tick, ms | What players send, ms a tick | Snapshots: write, send, ms a tick | KB a second to each | The most in a second | MB after it |
|---|---|---|---|---|---|---|
| 1 | 3.50 | 1.00 | 0.19 + 0.06 | 27.8 | 36.1 | 101.2 |
| 2 | 3.68 | 1.10 | 0.21 + 0.07 | 28.5 | 34.9 | 101.3 |
| 3 | 3.91 | 1.14 | 0.21 + 0.07 | 28.4 | 35.6 | 101.8 |
| 4 | 3.78 | 1.09 | 0.21 + 0.07 | 28.7 | 36.3 | 101.8 |
| 5 | 4.69 | 1.33 | 0.25 + 0.08 | 28.5 | 37.3 | 101.8 |
| 6 | 4.45 | 1.18 | 0.23 + 0.07 | 29.3 | 37.6 | |

- **Time:** the snapshots take 0.3 ms of a tick, but all in every twelfth: some 3.5 ms then. A Roblox server's core is
  slower than this one by an unknown factor.
- **Bytes,** each second to each player: the entity snapshots 26,500, other players' plans 630, block snapshots 490, state
  snapshots 390, a world to load 130, all else together 550. That was before clients sent their plans
  (`clientPlanSnapshot`), and the crowd still sends none. They go out only when they change.
- **Memory** is taken once what nothing uses is collected, just after the next round has begun. It is flat, also over
  twelve rounds in which every visit is another person's: 100.1 MB after the first and 100.5 after the eleventh, between
  100.1 and 103.4. The last round of a run has no round after it. Its figure, 105 to 107 MB, has a full world in it.
- **What players send** is some 660 intents a second, 0.08 ms for a `clientSnapshot`. The dearest are those that have the
  world written: `enter` and `/sync`, 20 ms.
- Nothing failed: no error in any thread, no warning from the server, no round given up.

What it showed, and what was done:

- **A round began with a tick of 750 ms.** The world is written for each player anew, some 20 ms each, and all 30 got it
  at once. Now they get it one by one, a tick for each, and the world is still until all have it. The longest tick at a
  round's begin is some 100 ms, and that is making the world.
- **One entity snapshot in ten went on the reliable stream.** They are 800 bytes and what goes over with the last entity,
  and a bundle took 900. On the stream they can come after newer ones and set units back. A bundle takes 960 bytes now,
  and one in a thousand is still too long.
- **Bytes grow with the units.** A player of the place costs every other one some 0.8 KB a second (their unit 550 bytes,
  their `Player` 270), and any other unit 0.55 KB. So 30 players and some 50 more units are what fits in 50 KB a second.
  Over 40 KB a second, `Game` now has the snapshots come less often (`Config.snapshotInterval`, up to a second), which the
  client evens out as it does upstream.
- **A player who wants to could fill the memory** with processors' codes that the filter keeps what it knows of: 200 of
  up to 64 KB. Now 500 KB are kept for each player.
- **The buckets of rate limits** stayed for everyone who was ever in the server. Full ones go now.

Not fixed here, for whoever has it:

- `api`, on deltas: a snapshot is 94% entities. Each is sent whole, and most of it is what was sent before: of a
  unit's 90 to 120 bytes 75 to 85% are the same as 0.2 seconds ago, of a flying player's unit's 60%, of a `Player`'s 54
  bytes 78%. But only one in seven of the units on the ground, and hardly any other entity, is the same as a whole, so
  leaving out what hasn't changed at all saves little. A snapshot can be lost, so a delta has to be against one that the
  client is known to have. Counted for deltas against the first snapshot of each second, that one whole, with a bit for
  each byte that says whether it changed: 57% of today's bytes. Written once for all, it costs the server nothing for
  each player. `tools/place look=1` counts what is the same.
- `api` or whoever has saves: a world for one player takes 20 ms to write, and 10 of them are `JsonIO.write(state.rules)`,
  for 5.7 KB of text. A player's `/sync` costs the same, up to once in five seconds as upstream has it.
- `bench`: `bench/loader` says of a missing module what Lune and Roblox say, since `Class` reads it.

## Decisions

- **A client asks to enter.** The world would be sent to a client that is still loading otherwise. The same way it can go
  back to its menu and come again. Each `enter` has a number, the session, and what was still on its way for an earlier
  one is dropped. A player may enter three times at once, then once in ten seconds, since the server sends the whole
  world each time.
- **Intents are bytes on the wire,** not tables, so that their size is known before anything looks at them. The world
  checks what is in them.
- **The world waits** while nobody is in it.
- **A new round** is a new world. The players in the old one are told `worldDataBegin`, as upstream's `WorldReloader`
  does, and then get the new one, one player in each tick. Until all have it, it stands still. A round that is over shows
  for 12 seconds, upstream's `roundExtraTime`, or not at all when nobody is there.
- **Rodustry's own modes get a new world for each round too,** not the API's `startRound`. That one sends the world to
  everybody in one tick: with 30 players and 50 ms each, a stop of 1.5 seconds more. The players come into a round in the
  order that their clients have loaded it.
- **A vote is a command,** `/break`, on the building under the player's cursor (on a phone, the one tapped last), then
  `/break y` and `/break n`. No screen of upstream's has a place for it, and the text filter knows that such a command says
  nothing in the player's words.
- **Plans are sent when they change,** and not twice a second as upstream does: a client's 300 nearest at most, and the
  server's to a team again after 5 seconds, for whoever has just come.
- **What there is to do** is upstream's message of the day, which each world sends to whoever enters it. The chat has no
  other use in the game's own window.
- **Bans last as long as the server.** Roblox has its own for a place (`Players:BanAsync`), so none are stored.
- **Each server plays its own rounds:** its seeds start at a random number.
- **A world whose update errors** is given up for a new round, with the error as a warning in the server's log. The third
  such round in a row, each within a minute, stops the server's game: the next one would fail too.
- **Names:** Roblox's display names, which aren't unique, but upstream's server refuses a second player of the same name.
  That one plays as `@` and their user name, which is.
- **Texts are filtered on their way in,** once for all readers (`GetNonChatStringForBroadcastAsync`), so the world, its
  packets, its saves and its events hold filtered text only. The world's packets are opaque bytes that go to many
  players, so there is no place for a filter per reader on the way out.
- **Chat isn't carried.** Roblox's rules ask that every way players can talk to each other goes through `TextChatService`
  (its chat guidelines: no custom remote, filtered or not). So plain messages, `/t` and `/a` are refused, and the other
  commands go through. Roblox's own chat window stays on in the demo place.
- **One new text a minute** for each player, from the same guidelines, on what others can read: signs, pings, processor
  code. A text that was filtered before is not a new one, and all the texts in one snapshot's plans count as one.
- **A processor's code** is taken as it is or not at all, since a filtered program wouldn't run. The filter sees its
  texts, comments and names, and all its texts in a row.
- **What a processor prints** is put together on each player's machine, so the client asks the server what it may show
  (`Printed`). It is taken for the text of whoever last set a processor's code, which is a guess.
- **A config that inflates** past what a processor holds is refused before the game sees it, and a player may have two
  megabytes inflated at once and half a megabyte a second. A few hundred bytes can hold 300,000. `Zlib.inflatePrefix` has
  a limit for this now.
- **A player's files are one key** of the data store, `player_<user id>`, in base 64. So they are saved together, and
  deleted together when Roblox passes on that a player wants to be forgotten. That leaves some 3 MB of files for each.
- **One server at a time** holds a player's files. The next one waits up to ten seconds for it to let go, and then takes
  them, since a server that broke down never does. What the first one saves after that is refused.
- **Files that couldn't be loaded** aren't saved in that visit either, for that would write over them. The client knows
  (`Kept.get`'s second result) and can say so.
- **Saves** are every 30 seconds at most, less often for large files (4 MB a minute is Roblox's limit), and as the player
  leaves or the server closes.
- **The content filter asks the content** (`UnlockableContent.isOnPlanet`), as the API's option `planets` does, and finds it
  by an asset's name, which is the content's with what upstream's sprites add. So nobody has to sort a pack. A place
  that holds a planet back leaves it out of its worlds' `planets`, and no player's machine is told of its assets. What
  no content's name begins (the interface, effects, a unit's shared weapons) is everyone's. The texts and the names of
  that content are in the code, which every client has.
- **Packs are ModuleScripts** in `ServerStorage.RodustryPacks`, which the project file takes from `build/packs` when it is
  there. Whoever uploads the images writes them. None are in this repository, and without any the place shows
  plain rectangles.
- `shared/Pieces`, one large snapshot in pieces that may be lost, isn't used any more: the API's packets are small ones
  that stand alone. It is still there with its specs. Whoever agrees can take both out.

## Next

Nothing is left that this lane can do now. Later, once players' maps can be played on a server: their names go through
`Texts` first. Upstream's names, which are all there is today, need no filter.

## Needs

- `ui`, for the Join dialog's card: where `HostNet`'s `here()` makes up what the server would say, `link:about()` has what
  it says, or nil in the first moment:
  `NetworkIO.readServerData(ping, HostNet.ADDRESS, ByteBuffer.wrap(data))`. In `tests/roblox/place.luau`, a machine's
  `link` has it too.
- `ui`, to have the client play. `lane/ui-21-join` has most of it:
  - `local link = Link.new(function(packet) provider:receive(PacketCodec.read(packet, true)) end, { textRefused = ... })`
    and `HostNet.new(function(intent) link:send(intent) end)`. `Outbox` makes the tables that `link:send` takes.
  - The `ConnectPacket` that `NetClient` sends is `link:enter({ mobile, color })`, and a client that disconnects calls
    `link:leave()`.
  - `Outbox.QUIET` still drops `connectConfirm`, without which nobody is ever in the game, and `requestBlockSnapshot`.
  - Say why a text wasn't taken (`textRefused`).
  - The chat box: `TextChannel:SendAsync` for what a player says, and `TextChatService.MessageReceived` into
    `ChatFragment`. What starts with `/`, but for `/t` and `/a`, is a `sendChatMessage` intent. Until then
    Roblox's own chat window does.
  - The kept files: `local kept, saving = Kept.get()` (`client/Kept`) before `HostFiles.new(kept, resource)`, and
    `app.keep = Kept.keep`. When `saving` is false, tell the player that nothing they change stays. The event `notKept`
    names a file that there was no room for, or none when nothing more is kept.
  - The packs: `local packs = Packs.new(stage.assets)` (`client/Packs`), and `packs:update()` in a thread of its own, at the
    start and whenever a world has loaded.
  - `tools/upload` puts all the sprites into `ReplicatedStorage.RodustryImages`, which every client gets, and on pages that
    planets share. That suits a place that shows everything. A place that holds a planet back needs that planet's
    sprites on pages of their own, and as packs (a ModuleScript each under `build/packs`), not in `RodustryImages`.
- `view` or `ui`, whoever draws the text of a message block or of a display's `print`: draw `printed:get(text)`
  (`client/Printed`), not the text itself. Nothing draws either today.
- `game`: a Hex PvP map in less time than a second and a half, if anyone wants a round to begin sooner.
- `ui`, if it likes: a button for Tower Defense's vote (the intents `breakVote` and `castBreakVote`) besides the command.

## Only Roblox Studio can show

- That a world of some 100 KB arrives well in chunks of 60,000 bytes. Roblox gives no limit for a `RemoteEvent`.
- That a bundle of 960 bytes goes through. An unreliable event may have 1,000, with what Roblox adds, and Studio's output
  says so when one is over.
- How many bytes a second a client gets before unreliable events are dropped. Roblox's docs give no figure, only that
  they are when "the network is congested and the message waits too long to send". Some 50 KB is what players say.
  `Game.SNAPSHOT_BYTES` goes by that.
- How long `TextService` takes, and what it leaves of a long list of words in one text (`Code.words`). Its limits aren't in
  the docs.
- That `TextService` takes a user's texts for the author's while the author is in the server, and what it does when a
  printed text's author has left.
- How data stores behave for real: the budget with a full place, and the 30 seconds a closing server has. A place needs
  "Studio Access to API Services" on for them to work in Studio.
- What a step costs on a Roblox server with a full place.

## Open problems

- **Pictures:** a canvas block and a processor's display let a player draw what others see, and no filter of Roblox's reads
  a drawing. A place that shows them says so in its content questionnaire (free-form user creation), or has none of the
  blocks (`Server.start`'s `bannedBlocks`). Whoever runs the place decides it; the demo place has them.
