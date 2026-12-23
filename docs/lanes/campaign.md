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

In Studio, slice 6's launch to The Onset ran into Roblox's limit on a script that doesn't pause, after 10 seconds. Measured
as a Roblox server compiles (`bench/loader.luau`), in a cloud container, the middle of three: 6.7 seconds before, 3.2 now.

| The Onset, 512 by 512, seconds | Before | Now |
|---|---|---|
| Its 14 filters (ground and boulders scattered over the map) | 5.5 | 0.9 |
| Darkness at the walls' edges | 1.1 | 0.2 |
| Reading the map's floors | 0.9 | 0.6 |

The parts are from a run with a clock around each, which has Ground Zero's landing in it too.

- **A filter leaves most tiles alone**, and upstream sets each of them again all the same. `GenerateFilter.applyMaking` doesn't:
  while a world is being made, that changes nothing. `FilterPass.spec` compares the two on the tiles where it could.
- **`Tile.setBlock`** has a short way while a world is made, for blocks without a building.
- **`World.setSectorRules`** looks for a sector's resources once per kind of tile.
- **Noise and path search are native** (`Simplex`, `Ridged`, `Astar`, `PQueue`, `GridBits`: 0.23 MB). `BasicGenerator`,
  `SerpuloPlanetGenerator`, `Vec3` and `Noise` would take a generated sector from 23 seconds to 18, for 0.92 MB more, so they
  aren't.
- **The same worlds as before**: all 95 presets and nine generated sectors were landed in with the code before and after, one
  after another, and compared by every tile, the sector's resources and where `Mathf.rand` ended.
- **A host can pause** (`Threads.setRest`) at each row of tiles, before and after the save, and before each player is sent the
  world. A save and a player's world are each written in one piece: with a pause in a save, whatever ticks the world
  meanwhile would tear it. That is the longest piece: a quarter of a second for The Onset, 1.3 for the largest base, with two
  such runs at once.

## Open

- **Loading is in one piece**, within `apply`, until the server sets `Threads.setRest`, which the host lane is doing. Then it
  mustn't tick, apply or let anyone in until `apply` has returned, and it should take the rest away again: path search rests
  while a game is played, too. In Studio, going to frozenForest stopped the server for 1.8 seconds and a save took 0.1.
- **What only Studio shows**: how long The Onset and a generated sector take there now.
- **Only the server's side is tested** of the landing pad's button that redirects exports, and of "Continue" after a lost sector.
