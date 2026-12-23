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
  `redirectExports`, `accelerate`, `abandonSector`, `renameSector` and `campaignRules`.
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
- **To do**: the client's part, notes for the host lane.
