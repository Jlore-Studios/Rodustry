--!strict
-- Rodustry: original file (GPL-3.0).
-- A player joins a campaign that the server hosts (docs/API.md, "The campaign"): the whole client, given what the server
-- fired. It shows the sector, its objectives and what the owner has researched, as upstream's client does with a player who
-- opens theirs, and goes along to the next sector. The player's own campaign stays as it was.

local Api = require("../../src/api")
local assert = require("../assert")
local baseparts = require("../baseparts")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local JsonIO = require("../../src/core/io/JsonIO") :: any
local keep = require("../keep")
local SectorInfo = require("../../src/core/game/SectorInfo") :: any
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any

local ASSETS = "upstream/mindustry/core/assets/"

local function read(path: string): buffer?
	if string.sub(path, 1, 5) == "maps/" and fs.isFile(ASSETS .. path) then
		return buffer.fromstring(fs.readFile(ASSETS .. path))
	end
	return baseparts.read(path)
end

local function rounds(): any
	return { campaign = {}, planets = { "serpulo" }, seed = 1 }
end

type Moments = { [string]: { { serving.Fired } } }

-- What the server fires at Ana while its owner, who has no client, plays. By what the owner did.
local function serve(): Moments
	local before = FileSystem.current.resource
	Api.useFiles(read)
	local ok, out = pcall(serving.play, rounds, function(served: serving.Served): any
		local world, moments = served.game.world, {} :: Moments
		assert.equal({ world:join({ id = "own", name = "Owner", owner = true }) }, { true })
		local function ask(intent: any)
			local taken, why = world:apply("own", intent)
			assert.truthy(taken, `{intent.type}: {why}`)
		end
		local function pay()
			local core = Vars.state.rules.defaultTeam:core()
			core.items:set(Vars.content:item("copper"), 4000)
			core.items:set(Vars.content:item("lead"), 4000)
		end
		local function during(name: string, ticks: number, first: { serving.Fired }?)
			local all = { first or served.take() }
			for _ = 1, ticks do
				table.insert(all, served.tick())
			end
			moments[name] = all
		end
		local function enter(name: string, ticks: number?)
			local world_ = served.take()
			served.ana.link:send({ type = "connectConfirm" })
			during(name, ticks or 40, world_)
		end

		enter("joined")
		pay()
		during("paid", 40)
		ask({ type = "research", content = "mechanical-drill" })
		ask({ type = "research", content = "conveyor" })
		ask({ type = "research", content = "duo" })
		during("researched", 40)
		Vars.state.rules.defaultTeam:core():kill()
		during("lost", 40)
		ask({ type = "playSector", sector = "groundZero" })
		enter("again")
		pay();
		(require("../../src/core/gen/Call") :: any).sectorCapture()
		Vars.content:sector("frozenForest"):unlock()
		during("captured", 40)
		ask({ type = "playSector", sector = "frozenForest" })
		enter("launched", 120)
		-- Its listeners would hear the client's game, which is on another machine in a place.
		world:close()
		return moments
	end)
	Api.useFiles(before)
	if not ok then
		error(out, 0)
	end
	return out
end

-- What a player has of a campaign of their own.
local function own(): any
	local out: { [string]: any } = {}
	local untouched = JsonIO.write(SectorInfo.new())
	for _, planet in { "serpulo", "erekir" } do
		for _, sector in Vars.content:planet(planet).sectors do
			local info = sector.info
			local text = JsonIO.write(info)
			if text ~= untouched or sector.save ~= nil then
				out[`{planet} {sector.id}`] = text
			end
		end
	end
	for _, name in { "mechanical-drill", "conveyor", "duo" } do
		out[name] = Vars.content:block(name).unlocked
	end
	for _, name in { "groundZero", "frozenForest" } do
		out[name] = Vars.content:sector(name).unlocked
		local kept = Core.settings:getBytes(`serpulo-s-{Vars.content:sector(name).sector.id}-info`)
		out[`{name} info`] = if kept == nil then "" else buffer.tostring(kept)
	end
	return out
end

local tests = {}

tests["a guest sees the sector, its objectives and the owner's research, and keeps a campaign of their own"] = function()
	local moments = serve()
	clients.playing(false, function(shown: clients.Shown)
		local player = shown.player
		shown.load()
		shown.frame(30)
		local mine = own()
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		local function during(name: string)
			for _, fired in moments[name] do
				serving.fire(player, fired)
				shown.frame(1)
			end
		end
		local function openObjectives(): number
			local count = 0
			for _, objective in Vars.state.rules.objectives.all do
				count += if objective.completed then 0 else 1
			end
			return count
		end
		local blocks = Vars.content
		local function placeable(name: string): boolean
			return blocks:block(name):unlockedNowHost()
		end

		during("joined")
		local state = Vars.state
		assert.equal(Vars.net:client(), true)
		assert.equal(state:isCampaign(), true)
		assert.equal(state.rules.sector, blocks:sector("groundZero").sector)
		assert.equal({ placeable("conveyor"), placeable("duo") }, { false, false })
		local objectives = openObjectives()
		assert.truthy(objectives > 0)
		assert.truthy(shown.reads("Obtain:0/15"), "the first objective")
		assert.equal(Vars.player:dead(), false)

		during("paid")
		assert.truthy(openObjectives() < objectives, "the first objective is met")

		-- Upstream shows no one but the host the planet, and the tree without what the bases have.
		Vars.ui.planet:show()
		shown.frame(10)
		assert.equal(Vars.ui.planet:isShown(), false)
		assert.truthy(shown.reads("Onlythehostcanviewsectors."))
		shown.click("OK")

		local research = Vars.ui.research
		local function locked(name: string): boolean
			return research:locked(blocks:block(name).techNode)
		end
		research:show()
		shown.frame(10)
		assert.equal(research.root.node, blocks:planet("serpulo").techTree)
		assert.equal(research.itemDisplay.visibleField, false)
		assert.equal({ locked("conveyor"), locked("duo") }, { true, true })
		-- With it open.
		during("researched")
		assert.equal({ locked("conveyor"), locked("duo"), locked("scatter") }, { false, false, true })
		assert.equal({ placeable("conveyor"), placeable("duo"), placeable("scatter") }, { true, true, false })
		research:hide()
		shown.frame(30)

		during("lost")
		assert.equal(Vars.state.gameOver, true)
		-- It is said after three seconds.
		shown.frame(60 * 4)
		assert.truthy(shown.reads("SectorGroundZerolost!"))
		assert.truthy(shown.reads("Waitingfornextmap..."))

		during("again")
		assert.equal(Vars.state.gameOver, false)
		assert.equal(Vars.ui.restart:isShown(), false)
		assert.equal(Vars.state.rules.sector, blocks:sector("groundZero").sector)
		assert.equal(openObjectives() > 0, true)
		assert.equal(placeable("duo"), true)

		during("captured")
		assert.equal(Vars.state.rules.waves, false)
		assert.truthy(shown.reads("SectorGroundZero") and shown.reads("Captured!"), "the capture is told")

		during("launched")
		assert.equal(Vars.state.rules.sector, blocks:sector("frozenForest").sector)
		assert.equal(Vars.state.rules.winWave, 15)
		assert.equal(Vars.player:dead(), false)
		assert.equal(placeable("duo"), true)

		Vars.ui.paused:runExitSave()
		shown.frame(30)
		assert.equal(Vars.state:isMenu(), true)
		-- Upstream marks a client's own sector as captured once when the host's is, until they leave the game: only who
		-- captures its last sector for the first time is told that the campaign is complete.
		local info = blocks:sector("groundZero").sector.info
		assert.equal(info.wasCaptured, true)
		info.wasCaptured = false
		assert.equal(own(), mine)
	end, function(player)
		local files = table.clone(player.files)
		files["bundles/bundle.properties"] = fs.readFile(ASSETS .. "bundles/bundle.properties")
		player.files = files
	end)()
end

return keep({ Core, Vars, FileSystem }, tests)
