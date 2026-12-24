# Lane: campaign

See [LANES.md](../LANES.md). The campaign with a server as its host: one owner's campaign, one of its sectors played at a
time, and others who play along. In `src/api/Campaign.luau`, behind `World` ([API.md](../API.md)).

## What upstream does

A player who plays a sector can open it to others (`Vars.net.host`). From then on their machine is both the server and one
of its players. What that means for the campaign:

| | With others in the game |
|---|---|
| Which game it is | The host's. A client that joins gets the sector's rules with the world (`Rules.sector`), so `state.isCampaign()` holds there too, but it has none of the host's sectors, items or saves, and it never writes its own (`net.client()` guards `SectorInfo.update`, `Universe.update`, `Logic`'s and `Control`'s listeners). |
| Research | Only the host spends (`ResearchDialog.spend` returns at once on a client). `NetworkIO.writeWorld` puts all that the host has unlocked, and that has a tech node, into `rules.researched`, and `Logic` sends each later unlock as `Call.researched`. A client may look at the tree: what the host lacks is "locked", and the items aren't shown. What a client may build is asked of `rules.researched` (`unlockedNowHost`). The host's machine checks it too (`BuilderComp`). |
| Items that unlock | Every item in the host's core is unlocked, each frame (`Control.update`), and so is the unit type that the host itself spawns as (`CoreBlock.playerSpawn`), not a guest's. |
| Going to a sector | Only the host. `PlanetDialog.show` tells a client "@map.multiplayer". The host's `Control.playSector` saves the sector it leaves, then `WorldReloader` keeps the players: `worldDataBegin` to each, the new world loads, and each is sent it (`sendWorldAndAssets`). They stay connected, with their admin status. |
| Launching | The loadout and the items to take come from the sector that launches (`Sector.removeItems`), as the host chose them in `LaunchLoadoutDialog`. A guest is asked nothing. |
| Launch pads, landing pads | A pad's destination is the host's to set. A landing pad's item is a normal configuration, which anyone on the team may set. |
| Imports and production | `Universe.runTurn`, on the host only, every two minutes: the sectors that aren't played produce, export and are invaded. An invasion of the sector that is played goes to the guests as `setRules`. Guests get the universe's seconds with each `stateSnapshot`, for the light. |
| A sector captured | `Logic.sectorCapture`, a remote call: every machine turns the waves off and shows it. The host saves the sector. |
| A sector lost | `gameOver` goes to all. The host's machine saves at once, with `hasCore` false. A guest reads "sector lost" and "waiting for the host" (`GameOverDialog`), and stays connected. The host goes to the planet's map: if it launches again, all go along. A server in the menu closes (`NetServer.update`, but not on a dedicated server). |
| Difficulty and rules | The host's (`CampaignRulesDialog`): applied, and sent with `setRules`. |

`SectorLoseEvent` has listeners upstream, but nothing in v160.8 fires it: a lost sector is a `GameOverEvent` in a campaign.

Upstream's *dedicated* server has none of `Control`: no sector to go to, no saves of sectors, no research. It checks
`Vars.headless` in two places that matter here: `Logic.sectorCapture` doesn't save the sector there, and nothing saves a
sector that is lost.

`tests/upstream` has little of this. `ApplicationTests.testSectorValidity` loads the presets, and no upstream test hosts a
campaign.

## What a server needs

The API's world is that dedicated server: no `Vars.player`, no `Control`, no user interface. So `Campaign.luau` does what
the host's machine does beyond it, with the port's own code wherever there is some:

- **Going to a sector** is `Control.playSectorReloader`, on an object that has `Control`'s methods and its `saves` but none
  of its constructor's listeners, sounds and input. The screens it hides are stand-ins that do nothing.
- **Which sectors can be played** and from where is `PlanetDialog`'s (`canSelect`, `isLocked`, `findLauncher`), and what
  research costs and who pays is `ResearchDialog`'s (`rebuildItems`, `selectable`, `spend`), on objects without their
  tables. Those modules load with the first campaign, 26 more than a server has anyway.
- **What `Control` listens to**: automatic unlocks, a core's items, saving when a sector is captured or lost, import rates
  on landing, the planet's statistics.
- **Files**: the sectors' saves are in memory while the campaign's world is open, in a file system of its own that ends
  with it.
- **Afterwards**: what a campaign writes into the content (what is unlocked, the sectors' saves and info, the planets'
  rules) is put back when the world closes, so the next world on this machine knows nothing of it.

## The API

```lua
local world = Api.createWorld({
	campaign = {
		-- what saveCampaign() gave, or a Mindustry data export; a new campaign if nil
		state = data,
		-- where to begin: { planet = "serpulo", id = 15 } or a preset's name ("frozenForest"). If nil, the sector that
		-- was played last, or the planet's first
		sector = nil,
	},
	planets = { "serpulo" }, -- the campaign's planets: both if nil
	seed = 1,
})
world:join({ id = "1", name = "Ann", owner = true, client = true })
world:apply("1", { type = "research", content = "conveyor" })
world:apply("1", { type = "playSector", sector = "frozenForest" })
local data = world:saveCampaign()
local campaign = world:campaign() -- sectors, research, items: plain data
```

- **The owner** is any player who joined with `owner = true`: upstream's host. More than one can be, or none while the
  owner is away: the sector goes on. Everyone else is upstream's guest, and the intents below are refused to them.
- **Intents**: `research`, `playSector` (to a base, or a launch with `loadout` and `items`), `launchPadDestination`,
  `redirectExports`, `accelerate`, `abandonSector`, `renameSector`, `sectorIcon` and `campaignRules`.
- **Events**: `sectorCaptured`, `sectorLost`, `sectorInvaded`, `unlocked`, `researched`, `sectorStarted` (a launch, or a
  return), and `saveBroken`.
- **A lost sector** doesn't end the world. It stands as it is, with everyone in it, until the owner goes somewhere.
- **`saveCampaign()`** is one buffer with everything: what is researched and paid for, each sector's save and info, the
  planets' rules and statistics, the universe's time. It is a zip laid out as upstream's own "export data" (`settings.bin`
  and `saves/`), with nothing else from the settings. So Mindustry can import it, and an export of Mindustry's is taken as
  a `state`: only what is the campaign's is read from it.
- **`planets`**: sectors of other planets can't be played, their content isn't unlocked, and no packet says it is. What a
  `state` holds of them is kept and comes out of `saveCampaign()` again.

## Decisions

- **Travel happens in `apply`**, at once, between two steps, as `startRound` does. The load can take seconds on Roblox: it
  rests in `Threads.rest()`.
- **An owner's client is told why an intent of theirs was refused** (`tellWhy` in `src/api/Campaign.luau`), by upstream's
  `infoToast`: "The server refused this: beryllium isn't known on serpulo." It needs nothing from `roblox/server`. The one
  exception is a rename without a name, which a place's server asks in the owner's name once the text filter has refused one.
- **What a launch can bring is asked in one place** by the server and by the owner's loadout screen: `takesItem` and
  `loadoutProblem` in `src/core/net/OwnedCampaign.luau`. Upstream's screen takes along whatever the core has, so on the
  player's own machine it still does.
- **No launch animation**: upstream's own way with `skipcoreanimation`.
- **No autosave by time.** The host asks for the buffer when it wants one. A captured and a lost sector are saved in the
  campaign at once, as upstream does.
- **`rules`, `mode`, `map` and `packs` aren't for a campaign.** The planet and the sector make the rules.
- **Saving is part of the game**: `SectorInfo.prepare` caps the production it measured. Two worlds that save at the same
  ticks stay the same.
- **`Control.playSectorReloader`** has one change: without a view there is no minimap to update.

## Where it stands

- **Slice 1** (`lane/campaign-01-server-world`): `campaign` as an option, `owner`, the intents `research` and `playSector`, the
  events, `campaign()` and `saveCampaign()`. `src/api/Campaign.luau` is the campaign, `src/api/CampaignState.luau` its buffer.
  `tests/api/CampaignStart.spec.luau` plays groundZero from its first copper to the launch to frozenForest, with a client
  that is given nothing but packets. `tests/api/CampaignHost.spec.luau` has the rules, the planets and the state.
- **Slice 2** (`lane/campaign-02-owner-intents`): the owner's other intents, and Erekir from onset to aegis.
  `tests/api/CampaignOwner.spec.luau`. Upstream has them in a dialog each: the launch pad's, the landing pad's and the
  accelerator's configuration, `PlanetDialog`'s side panel and `CampaignRulesDialog`. `Accelerator.launchCandidates` is
  empty in v160.8, so an accelerator launches to its own planet only, and the other planet is begun with `playSector`.
- **Slice 3** (`lane/campaign-03-parity`): two parity scenarios. `campaign-start` plays groundZero by its tutorial, objective by
  objective, to its capture, launches to frozenForest and goes back and forth between the two saves. `campaign-trade` has
  one sector's launch pad fill another's landing pad. They go by `travel`, since a server's `reload` forgets the sector in
  Java too. Java can't say what the research tree spends: that is in `ResearchDialog`, which needs a scene.
- **Slice 4** (`lane/campaign-04-client`): the client of someone who joins. Upstream's code had all of it, so nothing in `src`
  changed. `tests/roblox/JoinCampaign.spec.luau` gives the whole client what the demo place's server fired: the objectives,
  the tree with the owner's research, "Only the host can view sectors.", a sector lost and landed on again, captured, and the
  next one. The player's own campaign is as it was afterwards, but for what upstream does to it too: `info.wasCaptured` of the
  same sector is set in their memory when the host's is captured, and a status effect they see is unlocked. `tools/play` has
  `MODE=campaign`, with `OWNERS` and `PLANETS`: groundZero, frozenForest and onset were looked at, on a computer and a phone.
- **Slice 5** (`lane/campaign-05-owner-client`): the owner's own screens. In upstream the owner always hosts. On a Roblox
  server they are a client too, whom upstream's screens would treat as a guest: a tree without its costs, and no sectors.
  - `src/api/OwnerNews.luau` tells the clients of the owners, and nobody else, what the campaign holds: `Core.settings`' keys of
    it, and which sectors have a save. All of it once they are in, then what has changed, twice a second and after each intent.
    It only reads. `src/net/CampaignNews.luau` is the message, `src/net/CampaignContent.luau` which settings are a campaign's
    and how the content reads them again (it was in `Campaign.luau`).
  - `src/view/OwnerCampaign.luau` puts that in place of the player's own campaign for as long as they are on the server.
    `settings.bin` has their own all the while, and the content has it again once they leave.
  - `src/core/net/OwnedCampaign.luau` is what upstream's screens ask: `isGuest()` where Java has `net.client()`, and `ask`, by
    which the last step of each is an intent and isn't done on the client. Nil and unused in every other game.
  - `sectorIcon` is a new intent, for the icon that `PlanetDialog` lets a player pick.
  - `tests/roblox/JoinOwnCampaign.spec.luau` has the whole client: research, a part of it paid, the rules, a name, an icon, a
    launch with its loadout, a way back, a sector given up, and the player's own campaign afterwards.
    `tests/view/OwnerCampaign.spec.luau` and `CampaignOwner.spec` have the rest. `tools/play` with `OWNERS=Ana` was looked at
    on Serpulo (computer) and Erekir (phone).
  - `tests/roblox/RefusedCampaign.spec.luau` has what the server refuses, as the client shows it, and the loadout screen.
    `tests/roblox/OwnerButtons.spec.luau` has a landing pad's button and "Continue" after a loss. `tests/roblox/owning.luau` is
    what both begin with.
- **Slice 6** (`lane/campaign-06-server-start`): a place starts a campaign through `Server.start`. See "A place's server".
- **Slice 7** (`lane/campaign-07-onset`): a landing takes half the time. See "How long a landing takes".

## Decisions for the owner's screens

- **The launch has no animation**, as for everyone on the server.
- **The server decides.** A screen shows what was asked only once the server says so, but for a sector's name, its icon and a
  pad's destination, which show at once.
- **Clearing a campaign** in the settings' data menu is off while the player is on such a server: what is there isn't theirs.
  Clearing everything clears their own, as it says.
- **More than one owner** see the same, each as it changes.

## A place's server

`Server.start`'s option `campaign` (docs/API.md, "A campaign's server"), slice 6. What was new is in files of its own:

- `roblox/server/Campaign.luau`: what the campaign's world is made of, when it is saved, and the last save. `made` is the same
  table all along, with the newest state in it, so that a round that fails, or one that can't be, falls back to that.
- `roblox/server/CampaignStore.luau`: the data store. Parts of 4 MB with a number, and one key that says which number is the
  newest. A server holds the campaign and says so every two minutes. After five without a word the next one may have it.
- `tests/roblox/ServerCampaign.spec.luau`, `ServerCampaignKept.spec.luau` and `CampaignStore.spec.luau`.

The specs of a campaign are slow for what a sector takes to make: onset's map filters go over 262,144 tiles each. So
`CampaignOwner.spec` makes its two bases once and goes on from their state (`hostcampaign.twoBases`), and Erekir has a file of its
own, for `--jobs` to spread.

In the host lane's files: `init.luau` has the option, two functions of the handle and the last save in `BindToClose`. `Game.luau`
asks `isOwner` as it does `isAdmin`, pushes `world` for each sector, and drops what the filter still had as the sector changed (each
world has another `Vars.state`). `Texts.luau` filters a sector's name and a loadout's blocks. `Modes.goal` says nothing in a
campaign, whose sectors have objectives.

Decisions:

- **A second server is refused**, where `Store` takes a player's files over: a player is in one server only, but two servers can be
  asked for the same campaign while both are played.
- **`state` and `sector` are for a campaign that the store doesn't have.** A place that gives them each time wouldn't get anywhere.
- **What is refused is told again.** The owner's screens show a sector's name, its icon and a pad's destination at once. When the
  game refuses an intent of theirs, `OwnerNews.again` sends them what the sectors really are.
- **A loadout brings 20 texts at most.** The filter is asked about each.
- **A server can close while `begin` loads**, which may pause wherever the store or `Game.make` does. `BindToClose` is there before
  `begin`, so `close` lets go of the campaign at once, or as soon as the store has answered. `begin` then errors, and closes the
  world if one was made.
- **A new sector is a new world for the texts that wait**, but the same round. `Game` hears of it as soon as the owner's intent is
  through, before anyone can write there.

## How long a landing takes

Studio interprets all code: `--!native` does nothing there. So what counts is the work, measured with native code off
(`bench/loader.luau`, "none"). A landing takes about 1.5 to 1.8 times as long in Studio as in a cloud container.

**The ten slowest of the 95 presets**, interpreted, in a container, from Ground Zero to the first tick. "Before" and "after" are
one run each with two such runs at once, before and after slice 8. "Alone" is the middle of three with nothing else running
(two for 264); the container's speed varies by a third.

| Sector | Size | Before, s | After, s | Alone, s |
|---|---|---|---|---|
| serpulo 27 | 600 | 19.0 | 11.5 | 8.9 |
| serpulo 245 | 350 | 14.1 | 11.5 | 8.4 |
| serpulo 242 | 600 | 17.2 | 12.4 | 8.3 |
| serpulo 263 | 480 | 22.3 | 10.8 | 7.9 |
| serpulo 247 | 512 | 20.3 | 10.9 | 7.6 |
| serpulo 92 | 450 | 21.5 | 8.4 | 7.3 |
| planetaryTerminal (217) | 512 | 21.9 | 8.3 | 7.0 |
| serpulo 244 | 520 | 17.3 | 11.5 | 6.7 |
| serpulo 111 | 600 | 24.9 | 9.0 | 6.3 |
| geothermalStronghold (264) | 470 | 16.5 | 7.1 | 6.1 |

The Onset takes 2.9 alone. All 95 together went from 842 seconds to 414.

- **The goal, 5 seconds for the largest preset, isn't reached.** What is left is spread thin. In sector 27, with its 45,000
  buildings, a third is the save and the world sent to the owner (mostly deflate), a quarter makes the buildings, and the rest is
  `World.endMapLoad`.
- **After the landing in sector 27, its ticks are what is slow.** Its enemy has some 15,000 buildings that update, and each tick
  takes 0.3 to 0.9 seconds interpreted, in a container. No piece of the landing itself is longer than 0.7 there.

**A sector without a preset** is made by its planet's generator, and takes longer than any preset does. Interpreted, in a container:

| Sector | Size | Before, s | After, s |
|---|---|---|---|
| serpulo 57 | 430 | 32 to 37 | 17 to 23 |
| serpulo 22 | 432 | 33 to 37 | 15 to 16 |
| erekir 27 | 586 | 51 to 70 | 27 to 37 |

Those are the fastest and the slowest of a few runs, some with another one beside them. The parts of a sector, one run each but
where there are two numbers:

| Part of serpulo 57, s | Before | After |
|---|---|---|
| 20 path searches, for the river and the roads | 12.0 | 4.8 to 5.6 |
| 6 passes over the tiles, ores among them | 8.8 | 5.6 |
| the tiles themselves, floor and wall | 6.5 | 3.3 to 5.8 |
| `distort`, twice | 2.8 | 2.0 |
| `median` | 2.3 | 0.6 |
| `trimDark` | 1.4 | 0.8 |
| `cells`, the caves, twice | 1.1 | 1.2 |

Most of what is left is noise: sector 57 asks for some 8.5 million octaves, at half a microsecond each.

**The generator never builds an enemy's base there.** Each of Serpulo's 45 attack sectors has a map of its own as a hidden preset
(`sector-serpulo-0` and so on), and Erekir has none. So `BaseGenerator` and the base parts cost a
landing nothing.

What made it quicker:

- **A flow field made ahead of time takes the cheapest tile first**, and so each tile once (`Pathfinder.finishSearch`). Upstream's
  order comes to the same weights, but on a large map takes most tiles many times.
- **Filters that look at one tile share a pass** (`GenerateFilter.applyAll`), and `leaves` says which kinds of tiles one can't
  change. A filter must not have `leaves` if it looks at other tiles or draws from `Mathf.rand`.
- **`World.endMapLoad` works out a building's neighbors once**, and at its other tiles only tells it and them again
  (`repeatProximity`), as often and in the order upstream does.
- **What depends only on a floor, an overlay and a block is asked once for each such kind**: in `Pathfinder.packTiles`,
  `BlockIndexer`, `World.addDarkness`, `World.setSectorRules` and `PlanetGenerator.addWeather`.
- **Floors and blocks are read by runs** (`Tile.newRun`, `Tile.setRun`), and `SaveVersion.writeMap` writes in pieces of 64 KB.
- From slice 10, for the generators: **an octave of noise with its small functions worked out in place** (`Simplex.noise3d`, and
  `Ridged.noise3d` within a million of 0, a sixth of the time), **a path search with its queue in two arrays**
  (`Astar`, which moves tiles just as `PQueue` does, so that equal ones come out in the same order), **what makes the map's edges
  dark as one function for a whole pass** (`World.edgeDarkness`), and `BasicGenerator.median` with its window found once.
- From slice 7: `GenerateFilter.applyMaking` and the short way of `Tile.setBlock`, both only while a world is made.

**The same worlds as before.** All 95 presets gave the same hash of every tile, each building's team, health and rotation, the
sector's resources and where `Mathf.rand` ended. One thing in a save differs from before slice 8: the order of `researched` in the
rules, a set, which goes by identity hashes and so by how many objects asked for one earlier.

For the generators, the same was compared for 21 sectors without a preset, 13 of Serpulo and 8 of Erekir. Where `Mathf.rand`
ends depends on which sector was played before, since leaving one draws from it: compare runs that take them in the same order.

**A host can pause** (`Threads.setRest`) at each row of tiles, at every 32nd run or building of a map that is read, and in
`Zlib`, each 8192 bytes. A stream's bytes are gathered before they are deflated, so a pause can't tear a save or a world. The
longest piece was half a second alone, for sector 27.

**Tried and left**: deflating the sent world at level 2 would save about 0.4 of sector 247's seconds, and make what each player
downloads a quarter larger. Native code for `BasicGenerator`, `SerpuloPlanetGenerator`, `Vec3` and `Noise` helps real servers with
generated sectors (23 seconds to 18), for 0.92 MB.

## Open

- **Loading is in one piece**, within `apply`, until the server sets `Threads.setRest`, which the host lane is doing. Then it
  mustn't tick, apply or let anyone in until `apply` has returned, and it should take the rest away again: path search rests
  while a game is played, too. In Studio, going to frozenForest stopped the server for 1.8 seconds and a save took 0.1.
- **What Studio showed**, one run each. With slice 10, serpulo 57, a generated sector, loads on the server in 19.6 seconds (44.1
  before), and the server stands still for 0.17 at most (0.21 before). With slices 8 and 9, The Onset took 8.2 seconds from
  the launch until it could be played (12.8 before) and sector 27 took 40, with the server standing still for 3.5 at most.
- **Those 3.5 seconds aren't explained.** No piece of the landing is that long in `src`. The likely reason is the ticks after it
  (above), if a frame that is late runs several of them.
- **A tick of sector 27 is too slow for a real server too**: up to 0.46 seconds with native code. That is the work of 15,000
  buildings, not of the campaign: conveyors, bridges, turrets, menders and what each consumes.
