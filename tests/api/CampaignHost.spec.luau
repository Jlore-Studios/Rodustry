--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign with a server as its host: whose it is, what its owner may do and what is refused, which planets it has, and
-- its state as a buffer. tests/api/CampaignStart.spec.luau plays one.
local Api = require("../../src/api")
local Building: any = require("../../src/core/entities/Building")
local Call: any = require("../../src/core/gen/Call")
local ContentType: any = require("../../src/core/ctype/ContentType")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Placing: any = require("../../src/core/world/Build")
local Team: any = require("../../src/core/game/Team")
local UnitTypes: any = require("../../src/core/content/UnitTypes")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local closing, create, events = hostcampaign.closing, hostcampaign.create, hostcampaign.events

local function refuses(run: () -> (), why: string)
	local ok, err = pcall(run)
	assert.equal(ok, false, why)
	assert.equal(err, `World: {why}`)
end

local function has(world: any, content: string): boolean
	return table.find(world:campaign().researched, content) ~= nil
end

-- Gives the core what would take minutes to mine.
local function stock(amounts: { [string]: number })
	local core = Vars.state.rules.defaultTeam:core()
	for _, item in Vars.content:items() do
		if amounts[item.name] ~= nil then
			core.items:set(item, amounts[item.name])
		end
	end
end

return keep({ Core, Vars, FileSystem }, {
	["a new campaign begins on its first planet's first sector, and only its owner acts for it"] = closing(function()
		local world = create()
		assert.equal(
			events(world),
			{ { type = "sectorStarted", planet = "serpulo", id = 170, name = "groundZero", launched = true } } :: { any }
		)
		assert.equal({ world:join({ id = "a", name = "Ana", owner = true }) }, { true })
		assert.equal({ world:join({ id = "b", name = "Ben" }) }, { true })
		stock({ copper = 1000 })
		world:step(2)
		local campaign = world:campaign()
		assert.truthy(table.isfrozen(campaign) and table.isfrozen(campaign.sector))
		assert.equal(campaign.planets, { "serpulo" })
		assert.equal(campaign.lost, false)
		assert.equal(#campaign.sectors, 1)
		local sector = campaign.sector
		assert.equal(
			{ sector.name, sector.preset, sector.id, sector.hasBase, sector.captured, sector.wave, sector.winWave },
			{ "groundZero", "groundZero", 170, true, false, 1, 10 } :: { any }
		)
		assert.equal(sector.items, { copper = 1000 })

		local only = { false, "only the campaign's owner can do this" } :: { any }
		assert.equal({ world:apply("b", { type = "research", content = "conveyor" }) }, only)
		assert.equal({ world:apply("b", { type = "playSector", sector = "frozenForest" }) }, only)
		assert.equal({ world:apply("a", { type = "research", content = "conveyor" }) }, { true })
		assert.equal(
			events(world, "unlocked", "researched"),
			{
				{ type = "unlocked", content = "conveyor" },
				{ type = "researched", content = "conveyor" },
			} :: { any }
		)
		assert.truthy(has(world, "conveyor"))
		assert.equal(world:campaign().sector.items.copper, 995)
	end),

	["units sent somewhere together keep a formation, as in any other game"] = closing(function()
		local world = create()
		assert.equal({ world:join({ id = "a", name = "Ana", owner = true }) }, { true })
		world:step(2)
		local core = Vars.state.rules.defaultTeam:core()
		local units, unitIds = {}, {}
		for i = 1, 3 do
			local unit = UnitTypes.dagger:spawn(core.team, core.x + 30 * i, core.y + 40)
			table.insert(units, unit)
			table.insert(unitIds, unit.id)
		end
		world:step(2)
		local to = { x = core.x + 60, y = core.y + 90 }
		assert.equal({ world:apply("a", { type = "commandUnits", unitIds = unitIds, posTarget = to }) }, { true })
		for index, unit in units do
			local ai = unit.controller
			assert.equal({ ai.targetPos.x, ai.targetPos.y, ai.groupIndex }, { to.x, to.y, index - 1 })
			assert.equal(ai.group.valid, true)
		end
	end),

	["research is paid as far as the bases can, and refused where upstream's dialog has no button"] = closing(
		function()
			local world = create()
			world:join({ id = "a", name = "Ana", owner = true })
			world:step(2)
			local function research(content: any): { any }
				return { world:apply("a", { type = "research", content = content }) }
			end
			assert.equal(research("conveyor"), { false, "no base has the items that conveyor still needs" } :: { any })
			assert.equal(research("junction"), { false, "junction can't be researched yet" } :: { any })
			stock({ copper = 50 })
			world:step(2)
			assert.equal(research("conveyor"), { true })
			assert.equal(research("conveyor"), { false, "conveyor is researched already" } :: { any })
			-- 45 of a hundred, and then nothing.
			assert.equal(research("junction"), { true })
			assert.equal(has(world, "junction"), false)
			assert.equal(world:campaign().paid.junction, { copper = 45 })
			assert.equal(world:campaign().sector.items, {})
			assert.equal(research("junction"), { false, "no base has the items that junction still needs" } :: { any })
			assert.equal(research("bridge-conveyor"), { false, "bridge-conveyor can't be researched yet" } :: { any })
			assert.equal(research("turret"), { false, `no content "turret" to research` } :: { any })
			assert.equal(
				research("beryllium"),
				{ false, "beryllium has no place in this campaign's tech tree" } :: { any }
			)
			assert.equal(research(5)[1], false)
			assert.equal((world:apply("a", { type = "research", content = "duo", free = true })), false)
			stock({ copper = 1000 })
			assert.equal(research("junction"), { true })
			assert.truthy(has(world, "junction"))
			assert.equal(world:campaign().sector.items.copper, 945)
		end
	),

	["a sector is reached as upstream's planet map lets one"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana", owner = true })
		world:step(2)
		events(world)
		local hash = world:hash()
		local function go(intent: { [string]: any }): any
			intent.type = "playSector"
			local ok, why = world:apply("a", intent)
			assert.equal(ok, false)
			return why
		end
		assert.equal(go({ sector = "groundZero" }), "groundZero is being played")
		assert.equal(go({ sector = "frozenForest" }), "frozenForest can't be reached yet")
		assert.equal(go({ sector = "onset" }), "erekir isn't in this campaign")
		assert.equal(go({ sector = "nowhere" }), `no sector "nowhere"`)
		assert.equal(go({ sector = { planet = "serpulo", id = 5000 } }), "serpulo has no sector 5000")
		assert.equal(go({ sector = { planet = "pluto", id = 1 } }), `no planet "pluto"`)
		go({ sector = { planet = "serpulo", id = 1.5 } })
		go({ sector = { planet = "serpulo", id = 1, extra = 1 } })
		go({})
		assert.equal(events(world), {})
		assert.equal(world:hash(), hash)
	end),

	["the state is a buffer that a campaign goes on from, and a world like it has the same hash"] = closing(function()
		local function run(): (any, buffer)
			local world = create()
			world:join({ id = "a", name = "Ana", owner = true })
			stock({ copper = 400, lead = 30 })
			world:step(30)
			world:apply("a", { type = "research", content = "conveyor" })
			world:apply("a", { type = "research", content = "junction" })
			world:apply("a", { type = "research", content = "router" })
			world:step(30)
			local data = world:saveCampaign()
			world:step(30)
			return world, data
		end
		local world, data = run()
		local hash, status = world:hash(), world:campaign()
		world:close()
		-- Nothing of it is left for the next world.
		assert.equal(Core.settings ~= nil and Core.settings:has("conveyor-unlocked"), false)
		local again = run()
		assert.equal(again:hash(), hash)
		again:close()

		local loaded = create({ campaign = { state = data }, seed = 9 })
		assert.equal(
			events(loaded, "sectorStarted"),
			{ { type = "sectorStarted", planet = "serpulo", id = 170, name = "groundZero", launched = false } } :: { any }
		)
		local now = loaded:campaign()
		assert.equal(now.researched, status.researched)
		assert.equal(now.paid, status.paid)
		assert.equal(now.sector, status.sector)
		assert.equal(now.sector.items, { copper = 195, lead = 30 })
		loaded:join({ id = "a", name = "Ana", owner = true })
		loaded:step(60)
		assert.equal({ loaded:apply("a", { type = "research", content = "duo" }) }, { true })
	end),

	["what is captured of a campaign is what saving it then gives, whatever comes after"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana", owner = true })
		stock({ copper = 400, lead = 30 })
		world:step(30)
		local finish = world:captureCampaign()
		local hash = world:hash()
		local now = world:saveCampaign()
		assert.equal(world:hash(), hash)
		local other = world:captureCampaign()
		world:apply("a", { type = "research", content = "conveyor" })
		stock({ copper = 5 })
		world:step(30)
		assert.equal(buffer.tostring(finish()) == buffer.tostring(now), true)
		-- It is saved right after one that was only captured, too.
		local later = world:saveCampaign()
		assert.equal(buffer.tostring(later) ~= buffer.tostring(now), true)
		-- Also once the sector is left, and the world is gone.
		Call.sectorCapture()
		Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
		stock({ copper = 4000, lead = 4000 })
		assert.equal({ world:apply("a", { type = "playSector", sector = "frozenForest" }) }, { true })
		world:close()
		assert.equal(buffer.tostring(other()) == buffer.tostring(now), true)
	end),

	["a campaign is written ahead while its world goes on, and is what saving it gives then"] = closing(function()
		local function begin(): any
			local world = create()
			world:join({ id = "a", name = "Ana", owner = true })
			stock({ copper = 400, lead = 30 })
			world:step(30)
			return world
		end
		local world = begin()
		local rests, longs = 0, 0
		Api.setRest(function(long: boolean?)
			longs += if long then 1 else 0
			if longs == 2 then
				-- The rules are written, and they have how long it is until the weather changes: a tick less in the next.
				return
			end
			rests += 1
			world:step(1)
			if rests == 20 then
				assert.equal({ world:apply("a", { type = "research", content = "conveyor" }) }, { true })
			end
		end)
		local ok, finish = pcall(world.captureCampaign, world, true)
		Api.setRest(nil)
		assert.truthy(ok, tostring(finish))
		assert.truthy(rests > 30, `{rests}`)
		local hash, status = world:hash(), world:campaign()
		assert.truthy(has(world, "conveyor"))
		-- No plain building of this sector has changed since it was written.
		local state = finish()
		assert.truthy(buffer.tostring(state) == buffer.tostring(world:saveCampaign()))
		world:close()

		-- The world is what it is if it is saved in that tick alone.
		local other = begin()
		for i = 1, rests do
			other:step(1)
			if i == 20 then
				other:apply("a", { type = "research", content = "conveyor" })
			end
		end
		other:saveCampaign()
		assert.equal(other:hash(), hash)
		other:close()

		local loaded = create({ campaign = { state = state }, seed = 9 })
		assert.equal(loaded:campaign().sector.items, status.sector.items)
		assert.equal(loaded:campaign().researched, status.researched)
	end),

	["it goes on in the sector that was played last, not in the one that was landed on last"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana", owner = true })
		world:step(2)
		Call.sectorCapture()
		Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
		stock({ copper = 4000, lead = 4000 })
		local function play(name: string)
			assert.equal({ world:apply("a", { type = "playSector", sector = name }) }, { true })
			world:step(2)
		end
		-- The sector that a state goes on with.
		local function sectorIn(state: buffer): string
			local again = create({ campaign = { state = state } })
			local name = again:campaign().sector.name
			again:close()
			return name
		end
		play("frozenForest")
		local landed = world:saveCampaign()
		local landing = Core.settings:getString("last-sector-save", "")
		play("groundZero")
		local back = world:saveCampaign()
		-- As Mindustry itself leaves it, for an export.
		Core.settings:put("last-sector-save", landing)
		local exported = world:saveCampaign()
		play("frozenForest")
		local there = world:saveCampaign()
		world:close()
		assert.equal(sectorIn(landed), "frozenForest")
		assert.equal(sectorIn(back), "groundZero")
		assert.equal(sectorIn(exported), "groundZero")
		assert.equal(sectorIn(there), "frozenForest")
	end),

	["it goes on on the planet that was played last"] = closing(function()
		local world = create({ planets = { "erekir", "serpulo" } })
		world:join({ id = "a", name = "Ana", owner = true })
		world:step(2)
		local function play(name: string)
			assert.equal({ world:apply("a", { type = "playSector", sector = name }) }, { true })
			world:step(2)
		end
		play("groundZero")
		play("onset")
		local state = world:saveCampaign()
		world:close()
		local again = create({ planets = { "erekir", "serpulo" }, campaign = { state = state } })
		assert.equal(again:campaign().sector.name, "onset")
	end),

	["what a state holds of a planet that isn't in the campaign stays in it, and no one is told of it"] = closing(
		function()
			local both = create({ planets = { "erekir", "serpulo" } })
			assert.equal(both:campaign().sector.name, "onset")
			stock({ beryllium = 100 })
			both:step(2)
			assert.truthy(has(both, "beryllium"))
			local data = both:saveCampaign()
			both:close()

			local world = create({ campaign = { state = data } })
			assert.equal(world:campaign().sector.name, "groundZero")
			assert.equal(has(world, "beryllium"), false)
			assert.equal(#world:campaign().sectors, 1)
			assert.equal({ world:join({ id = "a", name = "Ana", client = true }) }, { true })
			local researched = Vars.state.rules.researched
			assert.truthy(researched.size > 0)
			for _, content in researched do
				assert.truthy(content:isOnPlanet(Vars.content:planet("serpulo")), content.name)
			end
			data = world:saveCampaign()
			world:close()

			local back = create({ campaign = { state = data, sector = "onset" }, planets = { "serpulo", "erekir" } })
			assert.truthy(has(back, "beryllium"))
			assert.equal(#back:campaign().sectors, 2)
			assert.equal(back:campaign().sector.items.beryllium, 100)
		end
	),

	["a sector that is lost stays, with everyone in it, until its owner lands again"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana", owner = true })
		world:join({ id = "b", name = "Ben", client = true })
		world:apply("b", { type = "connectConfirm" })
		world:step(10)
		events(world)
		world:packets("b")
		Vars.state.rules.defaultTeam:core():kill()
		world:step(5)
		assert.equal(
			events(world, "sectorLost", "roundOver"),
			{ { type = "sectorLost", planet = "serpulo", id = 170, name = "groundZero", wave = 1 } } :: { any }
		)
		local told = 0
		for _, one in world:packets("b") do
			local packet = Api.readPacket(one.data)
			told += if packet.call == "gameOver" then 1 else 0
		end
		assert.equal(told, 1)
		local campaign = world:campaign()
		assert.equal({ campaign.lost, campaign.sector.hasBase }, { true, false })
		world:step(600)
		assert.equal(#world:players(), 2)
		-- A state of a campaign without a base begins at the start again.
		local data = world:saveCampaign()

		assert.equal({ world:apply("a", { type = "playSector", sector = "groundZero" }) }, { true })
		assert.equal(world:campaign().lost, false)
		assert.equal(#world:players(), 1)
		world:apply("b", { type = "connectConfirm" })
		world:step(10)
		assert.equal(#world:players(), 2)
		assert.equal(#events(world, "sectorStarted"), 1)
		world:close()
		assert.equal(create({ campaign = { state = data } }):campaign().lost, false)
	end),

	["a server rests between the buildings of a lost base that it puts back"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "Ana", owner = true })
		local state = Vars.state
		local own, router = state.rules.defaultTeam, Vars.content:block("router")
		local core, built = own:core(), 0
		for y = core.tile.y - 20, core.tile.y + 20 do
			for x = core.tile.x - 20, core.tile.x + 20 do
				if Placing.validPlace(router, own, x, y, 0, false, false) then
					Vars.world:tile(x, y):setBlock(router, own, 0)
					built += 1
				end
			end
		end
		assert.truthy(built > 300, `{built} routers`)
		core:kill()
		world:step(5)
		assert.equal(world:campaign().lost, true)

		-- How many of them come back at most from one rest to the next.
		local since, most, sum = 0, 0, 0
		local changeTeam = Building.changeTeam
		Building.changeTeam = function(self: any, team: any)
			changeTeam(self, team)
			if team == Team.derelict and self.block == router then
				since += 1
				sum += 1
			end
		end
		Api.setRest(function()
			most = math.max(most, since)
			since = 0
		end)
		local ok, err = pcall(world.apply, world, "a", { type = "playSector", sector = "groundZero" })
		Api.setRest(nil)
		Building.changeTeam = changeTeam
		assert.equal({ ok, err }, { true, true })
		assert.truthy(sum > 300 and Team.derelict:data().buildings.size >= sum, `{sum} routers`)
		assert.equal(most, 1)
	end),

	["what a campaign can't be is refused, and leaves nothing behind"] = closing(function()
		refuses(function()
			create({ planets = { "sun" } })
		end, "sun has no campaign")
		refuses(function()
			create({ mode = "survival" })
		end, "a campaign has no mode: its sectors bring what they need")
		refuses(function()
			create({ campaign = { sector = "frozenForest" } })
		end, "frozenForest can't be reached yet")
		refuses(function()
			create({ campaign = { state = "text" } })
		end, "the campaign's state is a buffer, not a string")
		assert.errors(function()
			create({ campaign = { state = buffer.fromstring("no zip at all") } })
		end, "World: the campaign's state can't be read")
		assert.errors(function()
			create({ campaign = { save = 1 } })
		end, "save")
		-- And a world after it is as ever, without a campaign.
		local world = Api.createWorld({
			map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } },
		})
		local ok, err = pcall(function()
			assert.equal(world:campaign(), nil)
			refuses(function()
				world:saveCampaign()
			end, "this world is no campaign")
			refuses(function()
				world:join({ id = "a", name = "Ana", owner = true })
			end, "owner is for a campaign")
			world:join({ id = "a", name = "Ana" })
			assert.equal(
				{ world:apply("a", { type = "research", content = "duo" }) },
				{ false, "this world is no campaign" } :: { any }
			)
		end)
		world:close()
		if not ok then
			error(err, 0)
		end
	end),
})
