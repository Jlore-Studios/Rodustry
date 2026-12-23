--!strict
-- Rodustry: original file (GPL-3.0).
-- What the owner of a campaign does besides research and travel (tests/api/CampaignHost.spec.luau): launch pads, the
-- interplanetary accelerator, abandoning, names and the campaign's rules. And Erekir's campaign, with a client along.
local Api = require("../../src/api")
local Call: any = require("../../src/core/gen/Call")
local CampaignNews = require("../../src/net/CampaignNews")
local ContentType: any = require("../../src/core/ctype/ContentType")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local events = hostcampaign.events

local function core(): any
	return Vars.state.rules.defaultTeam:core()
end

local function stock(amounts: { [string]: number })
	for name, amount in amounts do
		core().items:set(Vars.content:item(name), amount)
	end
end

local function put(name: string, x: number, y: number, config: any?): any
	Vars.world:tile(x, y):setNet(Vars.content:block(name), Team.sharded, 0)
	local build = Vars.world:build(x, y)
	if config ~= nil then
		build:configure(config)
	end
	return build
end

-- groundZero, captured and left for frozenForest.
local function twoBases(planets: { string }?): (any, (intent: any) -> { any })
	local world = hostcampaign.create({ planets = planets })
	world:join({ id = "a", name = "Ana", owner = true })
	world:join({ id = "b", name = "Ben", client = true })
	world:step(2)
	Call.sectorCapture()
	Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
	world:step(2)
	stock({ copper = 4000, lead = 4000 })
	local function ask(intent: any): { any }
		return { world:apply("a", intent) }
	end
	assert.equal(ask({ type = "playSector", sector = "frozenForest", items = { copper = 500 } }), { true })
	assert.equal(world:campaign().sector.items, { copper = 500 })
	events(world)
	return world, ask
end

local function of(world: any, name: string): any
	for _, sector in world:campaign().sectors do
		if sector.preset == name then
			return sector
		end
	end
	error(`no {name}`)
end

return keep({ Core, Vars, FileSystem }, {
	["what one sector launches comes in on another's landing pad"] = hostcampaign.closing(function()
		local world, ask = twoBases({ "serpulo", "erekir" })
		local x, y = core():tileX() + 8, core():tileY()
		put("advanced-launch-pad", x, y)
		put("power-source", x + 3, y)
		put("item-source", x + 3, y + 1, Vars.content:item("copper"))
		put("liquid-source", x + 3, y + 2, Vars.content:liquid("oil"))
		local pad = { x = x, y = y }
		-- A launch sets it to where the core came from.
		assert.equal(world:campaign().sector.destination.name, "groundZero")
		local function to(sector: any, build: any?): { any }
			return ask({ type = "launchPadDestination", build = build or pad, sector = sector })
		end
		assert.equal(to("onset"), { false, "a launch pad can't send to onset" } :: { any })
		assert.equal(to("craters")[1], false)
		assert.equal(to("groundZero", { x = x + 3, y = y }), { false, "build: no launch pad is there" } :: { any })
		assert.equal((world:apply("b", { type = "launchPadDestination", build = pad, sector = "groundZero" })), false)
		-- Two minutes, in which the pad launches twice, and what is left of the first turn of the universe.
		world:step(7200, 1)
		local rate = world:campaign().sector.exports.copper
		assert.truthy(rate ~= nil and rate > 1, `{rate}`)
		assert.equal(to("frozenForest"), { true })
		assert.equal(world:campaign().sector.destination.name, "frozenForest")

		assert.equal(ask({ type = "playSector", sector = "groundZero" }), { true })
		assert.equal(of(world, "frozenForest").exports.copper, rate)
		x, y = core():tileX() + 8, core():tileY()
		local landing = put("landing-pad", x, y)
		put("liquid-source", x + 3, y, Vars.content:liquid("water"))
		-- What is in the core is unlocked with the next frame.
		world:step(2)
		local redirect = { type = "redirectExports", build = { x = x, y = y } }
		assert.equal(ask(redirect), { false, "the landing pad has no item set" } :: { any })
		assert.equal(ask({ type = "tileConfig", build = { x = x, y = y }, value = { item = "lead" } }), { true })
		assert.equal(ask(redirect), { false, "no other sector sends lead elsewhere" } :: { any })
		assert.equal(ask({ type = "tileConfig", build = { x = x, y = y }, value = { item = "copper" } }), { true })
		world:step(600)
		assert.equal(landing.items:total(), 0)
		assert.equal(ask(redirect), { true })
		assert.equal(of(world, "frozenForest").destination.name, "groundZero")
		world:step(5400, 2)
		assert.truthy(landing.items:get(Vars.content:item("copper")) > 0, "copper came in")
		-- It is all in the state.
		local state, before = world:saveCampaign(), of(world, "frozenForest")
		world:close()
		assert.equal(of(hostcampaign.create({ campaign = { state = state } }), "frozenForest"), before)
	end),

	["a sector is renamed and given up, and the campaign's rules are the owner's"] = hostcampaign.closing(function()
		local world, ask = twoBases()
		world:apply("b", { type = "connectConfirm" })
		world:packets("b")
		local function rename(sector: any, name: any): { any }
			return ask({ type = "renameSector", sector = sector, name = name })
		end
		assert.equal(rename("groundZero", "Home"), { true })
		assert.equal(of(world, "groundZero").name, "Home")
		assert.equal(rename("groundZero", "")[1], false)
		assert.equal(rename("groundZero", string.rep("a", 33))[1], false)
		assert.equal(rename("groundZero", "two\nlines")[1], false)
		assert.equal(rename("craters", "Pit")[1], false)

		local function rules(fields: any): { any }
			fields.type = "campaignRules"
			return ask(fields)
		end
		assert.equal(world:campaign().rules.serpulo.difficulty, "normal")
		assert.equal(rules({ difficulty = "hard", fog = true, sectorInvasion = true }), { true })
		local now = world:campaign().rules.serpulo
		assert.equal({ now.difficulty, now.fog, now.sectorInvasion }, { "hard", true, true } :: { any })
		assert.equal(Vars.state.rules.fog, true)
		local told = 0
		for _, one in world:packets("b") do
			told += if Api.readPacket(one.data).call == "setRules" then 1 else 0
		end
		assert.equal(told, 1)
		assert.equal(rules({ difficulty = "impossible" }), { false, "difficulty is none of upstream's" } :: { any })
		assert.equal(rules({ fog = 1 })[1], false)
		assert.equal(rules({ legacyLaunchPads = true })[1], false)
		assert.equal(rules({ planet = "erekir", fog = true }), { false, "erekir isn't in this campaign" } :: { any })
		assert.equal(world:campaign().rules.serpulo, now)

		assert.equal(ask({ type = "abandonSector", sector = "groundZero" }), { true })
		assert.equal(ask({ type = "abandonSector", sector = "groundZero" }), { false, "Home has no base" } :: { any })
		local left = of(world, "groundZero")
		assert.equal({ left.hasBase, next(left.items) }, { false } :: { any })
		events(world)
		assert.equal(ask({ type = "abandonSector", sector = "frozenForest" }), { true })
		world:step(5)
		assert.equal(#events(world, "sectorLost"), 1)
		assert.equal(world:campaign().lost, true)
		assert.equal(ask({ type = "abandonSector", sector = "frozenForest" })[1], false)
		-- With no base left, the first sector is free.
		local state = world:saveCampaign()
		assert.equal(ask({ type = "playSector", sector = "groundZero" }), { true })
		assert.equal(world:campaign().sector.name, "Home")
		world:close()
		local again = hostcampaign.create({ campaign = { state = state } }):campaign()
		assert.equal({ again.sector.name, again.rules.serpulo.difficulty }, { "Home", "hard" })
	end),

	["the owner's client is told of the campaign as it changes, and nobody else's"] = hostcampaign.closing(function()
		local world = hostcampaign.create()
		world:join({ id = "a", name = "Ana", owner = true, client = true })
		world:join({ id = "b", name = "Ben", client = true })
		local readers = { a = CampaignNews.reader(), b = CampaignNews.reader() }
		local function told(id: string): { CampaignNews.News }
			local out = {}
			for _, one in world:packets(id) do
				local packet = Api.readPacket(one.data)
				if packet.call == "clientBinaryPacketReliable" then
					packet:handled()
					assert.equal({ packet.type, one.reliable }, { CampaignNews.TYPE, true } :: { any })
					table.insert(out, (readers :: any)[id](packet.contents))
				end
			end
			return out
		end
		world:step(40)
		assert.equal({ #told("a"), #told("b") }, { 0, 0 })
		world:apply("a", { type = "connectConfirm" })
		world:apply("b", { type = "connectConfirm" })
		world:step(40)
		local news = told("a")
		assert.equal(#news, 1)
		assert.equal({ news[1].whole, #news[1].saves, news[1].planets }, { true, 1, { "serpulo" } } :: { any })
		for _, setting in news[1].settings do
			assert.equal(string.find(setting.key, "erekir", 1, true), nil)
		end
		world:step(90)
		assert.equal(#told("a"), 0)

		stock({ copper = 4000, lead = 4000 })
		assert.equal({ world:apply("a", { type = "research", content = "conveyor" }) }, { true })
		world:step(1)
		news = told("a")
		assert.equal({ #news, news[1].whole, #news[1].removed }, { 1, false, 0 } :: { any })
		local keys = {}
		for _, setting in news[1].settings do
			keys[setting.key] = if type(setting.value) == "buffer" then true else setting.value
		end
		assert.equal(keys["conveyor-unlocked"], true)
		assert.truthy(keys["req-conveyor-copper"] > 0)
		assert.equal(keys["req-conveyor-copper"], Core.settings:getInt("req-conveyor-copper"))

		local function icon(value: any): { any }
			return { world:apply("a", { type = "sectorIcon", sector = "groundZero", icon = value }) }
		end
		local info = Vars.state:getSector().info
		assert.equal(icon("star"), { true })
		assert.equal({ info.icon, info.contentIcon }, { "star" })
		assert.equal(icon({ block = "conveyor" }), { true })
		assert.equal(info.icon, nil)
		assert.equal(info.contentIcon == Vars.content:block("conveyor"), true)
		assert.equal(icon({ block = "scatter" }), { false, "icon: scatter isn't known" } :: { any })
		assert.equal(icon("bogus"), { false, 'no icon "bogus"' } :: { any })
		assert.equal(icon({ planet = "serpulo" })[1], false)
		assert.equal(icon(nil), { true })
		assert.equal({ info.icon, info.contentIcon }, {})
		assert.equal((world:apply("b", { type = "sectorIcon", sector = "groundZero" })), false)
		assert.equal(#told("b"), 0)

		-- Their screens show a name as soon as it is chosen: whom the game refuses one hears what the sector is called.
		world:step(40)
		told("a")
		assert.equal((world:apply("a", { type = "renameSector", sector = "groundZero", name = "" })), false)
		world:step(1)
		news = told("a")
		assert.equal({ #news, news[1].whole, #news[1].settings }, { 1, false, 1 } :: { any })
		assert.truthy(string.find(news[1].settings[1].key, "^serpulo%-s%-%d+%-info$") ~= nil)
		assert.equal((world:apply("b", { type = "renameSector", sector = "groundZero", name = "" })), false)
		world:step(40)
		assert.equal({ #told("a"), #told("b") }, { 0, 0 })
	end),

	["the accelerator launches its core to another sector"] = hostcampaign.closing(function()
		local world, ask = twoBases()
		assert.equal(ask({ type = "playSector", sector = "groundZero" }), { true })
		assert.equal(ask({ type = "abandonSector", sector = "frozenForest" }), { true })
		local x, y = core():tileX() + 9, core():tileY()
		local accelerator = put("interplanetary-accelerator", x, y)
		local at = { x = x, y = y }
		local function launch(sector: any): { any }
			return ask({ type = "accelerate", build = at, sector = sector })
		end
		assert.equal(launch("frozenForest"), { false, "the accelerator isn't ready to launch" } :: { any })
		-- Built up, charged and stocked, which takes a campaign's whole length.
		put("power-source", x + 4, y)
		local block = accelerator.block
		for i = 0, 40 do
			put("battery-large", x - 3 + (i % 9) * 3, y - 5 - (i // 9) * 3)
		end
		accelerator.progressField = 1
		for _, stack in block.launchBlock.requirements do
			accelerator.items:add(stack.item, stack.amount + 100)
		end
		world:step(600)
		assert.truthy(accelerator:canLaunch(), "it is ready")
		assert.equal(launch("groundZero")[1], false)
		assert.equal(launch("frozenForest"), { true })
		local sector = world:campaign().sector
		assert.equal(sector.name, "frozenForest")
		assert.equal(core().block, block.launchBlock)
		assert.truthy((sector.items.copper or 0) >= 100, "with what was left in it")
		assert.equal(ask({ type = "playSector", sector = "groundZero" }), { true })
		assert.equal(Vars.world:build(x, y).progressField < 0.5, true)
	end),

	["Erekir's campaign goes from onset to aegis, and a client along"] = hostcampaign.closing(function()
		local world = hostcampaign.create({ planets = { "erekir" } })
		assert.equal(world:campaign().sector.name, "onset")
		world:join({ id = "a", name = "Ana", owner = true })
		world:join({ id = "b", name = "Ben", client = true })
		world:apply("b", { type = "connectConfirm" })
		local moments: { any } = {}
		local function moment()
			world:step(30)
			local before = Vars.netServer.snapshotSyncTime
			repeat
				world:step(1)
			until Vars.netServer.snapshotSyncTime ~= before
			local sector, researched = Vars.state:getSector().id, world:campaign().researched
			table.insert(moments, {
				sent = world:packets("b"),
				game = gameclient.seen(),
				look = function()
					local rules = Vars.state.rules
					assert.equal({ rules.sector.planet.name, rules.sector.id }, { "erekir", sector } :: { any })
					local known = {}
					for _, content in rules.researched do
						known[content.name] = true
						assert.truthy(content:isOnPlanet(rules.sector.planet), content.name)
					end
					for _, name in researched do
						assert.truthy(known[name], name)
					end
				end,
			})
		end
		moment()
		assert.equal(
			{ world:apply("a", { type = "campaignRules", clearSectorOnLose = true }) },
			{ false, "erekir has no rule clearSectorOnLose" } :: { any }
		)
		Call.sectorCapture()
		world:step(2)
		assert.equal((world:apply("a", { type = "playSector", sector = "aegis" })), false)
		-- All that can be researched, as often as something new can be.
		local again = true
		while again do
			again = false
			stock({ beryllium = 2000, graphite = 2000, silicon = 2000, oxide = 2000, tungsten = 2000 })
			world:step(1)
			for _, kind in { "block", "unit", "item", "liquid" } do
				for _, content in Vars.content:getBy(ContentType[kind]) do
					if
						content.techNode ~= nil
						and content.unlocked == false
						and content:isOnPlanet(Vars.content:planet("erekir"))
					then
						stock({ beryllium = 2000, graphite = 2000, silicon = 2000, oxide = 2000, tungsten = 2000 })
						local ok = world:apply("a", { type = "research", content = content.name })
						again = again or (ok and content:isUnlocked())
					end
				end
			end
		end
		assert.truthy(table.find(world:campaign().researched, "aegis") ~= nil, "aegis is open")
		stock({ beryllium = 4000, graphite = 4000, silicon = 4000 })
		moment()
		assert.equal({ world:apply("a", { type = "playSector", sector = "aegis" }) }, { true })
		world:apply("b", { type = "connectConfirm" })
		moment()
		assert.equal(world:campaign().sector.name, "aegis")
		local state, status = world:saveCampaign(), world:campaign()
		world:close()
		gameclient.play(moments, function(loads)
			assert.equal(loads, 2)
		end)
		assert.equal(hostcampaign.create({ campaign = { state = state }, planets = { "erekir" } }):campaign(), status)
	end),
})
