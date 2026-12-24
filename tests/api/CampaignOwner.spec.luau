--!strict
-- Rodustry: original file (GPL-3.0).
-- What the owner of a campaign does besides research and travel (tests/api/CampaignHost.spec.luau): launch pads, the
-- interplanetary accelerator, abandoning, names and the campaign's rules, and what their client is told of it all.
local Api = require("../../src/api")
local CampaignContent = require("../../src/net/CampaignContent")
local CampaignNews = require("../../src/net/CampaignNews")
local Core: any = require("../../src/core/arc/Core")
local Events: any = require("../../src/core/arc/Events")
local EventType: any = require("../../src/core/game/EventType")
local FileSystem = require("../../src/core/java/FileSystem")
local SectorInfo: any = require("../../src/core/game/SectorInfo")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local core, of, put = hostcampaign.core, hostcampaign.of, hostcampaign.put
local events, twoBases = hostcampaign.events, hostcampaign.twoBases

return keep({ Core, Vars, FileSystem }, {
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

	["the rules that everyone is sent anew have what was unlocked since they came"] = hostcampaign.closing(function()
		local world = hostcampaign.create()
		world:join({ id = "a", name = "Ana", owner = true, client = true })
		world:apply("a", { type = "connectConfirm" })
		world:step(2)
		hostcampaign.stock({ copper = 4000, lead = 4000 })
		assert.equal({ world:apply("a", { type = "research", content = "conveyor" }) }, { true })
		world:step(1)
		world:packets("a")
		assert.equal({ world:apply("a", { type = "campaignRules", planet = "serpulo", fog = true }) }, { true })
		world:step(1)
		local sent = 0
		for _, one in world:packets("a") do
			local packet = Api.readPacket(one.data)
			if packet.call == "setRules" then
				packet:handled()
				sent += 1
				assert.equal(packet.rules.fog, true)
				assert.equal(packet.rules.researched:contains(Vars.content:block("conveyor")), true)
			end
		end
		assert.equal(sent, 1)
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

		hostcampaign.stock({ copper = 4000, lead = 4000 })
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

	["the owner's client is told that enemies come to a sector, once, and nobody else's"] = hostcampaign.closing(
		function()
			local world = twoBases()
			world:join({ id = "o", name = "Olga", owner = true, client = true })
			world:apply("o", { type = "connectConfirm" })
			world:apply("b", { type = "connectConfirm" })
			local read = CampaignNews.reader()
			local function told(id: string): { any }
				local out = {}
				for _, one in world:packets(id) do
					local packet = Api.readPacket(one.data)
					if packet.call == "clientBinaryPacketReliable" then
						packet:handled()
						local news = read(packet.contents) :: any
						for _, place in if news == nil then {} else news.invaded or {} :: { any } do
							table.insert(out, place)
						end
					end
				end
				return out
			end
			world:step(40)
			assert.equal(told("o"), {})
			-- A turn has enemies come by chance (Universe.runTurn).
			local away = Vars.content:sector("groundZero").sector
			assert.equal(away:isBeingPlayed(), false)
			away.info.waves, away.info.winWave = true, 30
			away:saveInfo()
			Events.fire(EventType.SectorInvasionEvent.new(away))
			world:step(1)
			assert.equal(told("o"), { { planet = "serpulo", id = away.id } })
			world:step(90)
			assert.equal({ #told("o"), #told("b") }, { 0, 0 })
		end
	),

	["who opens the planets' map is told what the sector makes now, not as of its last save"] = hostcampaign.closing(
		function()
			local world = hostcampaign.create()
			world:join({ id = "a", name = "Ana", owner = true, client = true })
			world:apply("a", { type = "connectConfirm" })
			local read = CampaignNews.reader()
			-- What Ana's client has of the sector: the copper it makes in a minute, and how long it was played.
			local function told(): (number?, number?)
				local made: number?, played: number? = nil, nil
				for _, one in world:packets("a") do
					local packet = Api.readPacket(one.data)
					if packet.call == "clientBinaryPacketReliable" then
						packet:handled()
						local news = read(packet.contents) :: CampaignNews.News
						for _, setting in news.settings do
							if setting.key == CampaignContent.infoKey(Vars.state:getSector()) then
								Core.settings:put("told", setting.value)
								local info = Core.settings:getJson("told", SectorInfo, SectorInfo.new)
								Core.settings:remove("told")
								local stat = info.production:get(Vars.content:item("copper"))
								made = if stat == nil then 0 else math.round(stat.mean * 60)
							end
						end
						played = if news.saves[1] == nil then nil else news.saves[1].played
					end
				end
				return made, played
			end
			world:step(40)
			assert.equal({ told() }, { 0, 0 })
			local base, copper = core(), Vars.content:item("copper")
			for _ = 1, 600 do
				base:handleItem(base, copper)
				Vars.state:getSector().info:handleProduction(copper, 1)
				world:step(1)
			end
			local info = Vars.state:getSector().info
			local now = math.round(info.production:get(copper).mean * 60)
			assert.truthy(now > 100, `{now} a minute`)
			assert.equal({ told() }, {})
			local hash = world:hash()
			assert.equal({ world:apply("a", { type = "lookAtMap" }) }, { true })
			assert.equal(world:hash(), hash)
			world:step(1)
			local made, played = told()
			assert.equal(made, now)
			assert.truthy(played :: number > 9000, `{played} ms`)
			-- It isn't taken back.
			world:step(90)
			assert.equal({ told() }, {})
		end
	),

	["the planets' map points out a new sector once, and not on each visit of the owner"] = hostcampaign.closing(
		function()
			local world = twoBases()
			local content = Vars.content
			-- What the map of someone who joins has as new.
			local function new(): { string }
				local out = {}
				for _, preset in content:sectors() do
					local info =
						Core.settings:getJson(CampaignContent.infoKey(preset.sector), SectorInfo, SectorInfo.new)
					local counts = preset:isUnlocked() and preset.requireUnlock and not preset.alwaysUnlocked
					if counts and not preset.sector:hasBase() and not info.shown then
						table.insert(out, preset.name)
					end
				end
				return out
			end
			content:sector("crateredBattleground"):unlock()
			world:join({ id = "c", name = "Cay", client = true, owner = true })
			world:apply("c", { type = "connectConfirm" })
			world:step(40)
			assert.equal(new(), { "crateredBattleground" })
			-- One that their client hasn't heard of yet, they haven't seen either.
			content:sector("ruinousShores"):unlock()
			assert.equal({ world:apply("c", { type = "lookAtMap" }) }, { true })
			assert.equal(new(), { "ruinousShores" })
			world:step(40)
			world:apply("c", { type = "lookAtMap" })
			assert.equal(new(), {})
			local state = world:saveCampaign()
			world:close()
			hostcampaign.create({ campaign = { state = state } })
			assert.equal(new(), {})
			assert.equal(Vars.content:sector("crateredBattleground").sector.info.shown, true)
		end
	),

	["the owner has the next wave come at once, when upstream's host could"] = hostcampaign.closing(function()
		local world = hostcampaign.create()
		world:join({ id = "a", name = "Ann", owner = true })
		world:join({ id = "b", name = "Bo" })
		world:step(5)
		local state, skip = Vars.state, { type = "skipWave" }
		local function refused(id: string, why: string)
			local wave = state.wave
			local ok, said = world:apply(id, skip)
			assert.equal({ ok, state.wave }, { false, wave })
			assert.truthy(string.find(tostring(said), why, 1, true), tostring(said))
		end
		assert.equal({ state.wave, state.enemies }, { 1, 0 })
		refused("b", "owner")
		-- The map of Ground Zero lets nobody call a wave until its first objectives are met.
		refused("a", "waves")
		state.rules.waveSending = true
		assert.equal({ world:apply("a", skip) }, { true })
		assert.equal(state.wave, 2)
		world:step(300)
		assert.truthy(state.enemies > 0, "no enemies came")
		refused("a", "enemies")
		for _, unit in state.rules.waveTeam:data().units:copy() do
			unit:kill()
		end
		world:step(5)
		assert.equal(state.enemies, 0)
		assert.equal({ world:apply("a", skip) }, { true })
		assert.equal(state.wave, 3)
	end),

	["the client of the owner who is refused something is told why"] = hostcampaign.closing(function()
		local world = hostcampaign.create()
		world:join({ id = "a", name = "Ana", client = true, owner = true })
		world:join({ id = "b", name = "Ben", client = true })
		world:apply("a", { type = "connectConfirm" })
		world:apply("b", { type = "connectConfirm" })
		world:step(2)
		local function notices(id: string): { any }
			local out = {}
			for _, one in world:packets(id) do
				local packet = Api.readPacket(one.data)
				if packet.call == "infoToast" then
					packet:handled()
					table.insert(out, { packet.message, packet.duration })
				end
			end
			return out
		end
		notices("a")
		notices("b")
		local research = { type = "research", content = "junction" }
		assert.equal((world:apply("a", research)), false)
		assert.equal(notices("a"), { { "The server refused this: junction can't be researched yet.", 5 } } :: { any })
		-- Whoever isn't the owner has no screen for it.
		assert.equal((world:apply("b", research)), false)
		assert.equal({ notices("a"), notices("b") }, { {}, {} })
		-- What was done, and what a place's server asks in their name, to have them told the name.
		hostcampaign.stock({ copper = 1000 })
		assert.equal((world:apply("a", { type = "research", content = "conveyor" })), true)
		assert.equal((world:apply("a", { type = "renameSector", sector = "groundZero" })), false)
		assert.equal(notices("a"), {})
		assert.equal((world:apply("a", { type = "renameSector", sector = "groundZero", name = "" })), false)
		assert.equal(#notices("a"), 1)
	end),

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

	["a client that is sent what has changed goes along to another sector"] = hostcampaign.closing(function()
		local world, ask = twoBases()
		assert.equal({ world:join({ id = "c", name = "Cy", client = true, deltas = true }) }, { true })
		local reader = Api.packetReader()
		-- What Cy's reader makes of what came has to be what Ben is sent, who gets everything whole.
		local function follow(name: string)
			assert.equal(world:campaign().sector.preset, name)
			for _, id in { "b", "c" } do
				for _, one in world:packets(id) do
					if id == "c" then
						reader:read(one.data)
					end
				end
				assert.equal({ world:apply(id, { type = "connectConfirm" }) }, { true })
			end
			local bytes, whole = 0, 0
			for i = 1, 12 do
				local before = Vars.netServer.snapshotSyncTime
				repeat
					world:step(1)
				until Vars.netServer.snapshotSyncTime ~= before
				local ben, cy = {}, {}
				for _, one in world:packets("b") do
					local packet = Api.readPacket(one.data)
					if packet.call == "entitySnapshot" then
						packet:handled()
						table.insert(ben, buffer.tostring(packet.data))
					end
				end
				for _, one in world:packets("c") do
					local packet = reader:read(one.data)
					if buffer.readu8(one.data, 0) == 255 then
						assert.truthy(packet ~= nil, `{name}: snapshot {i} can't be read`)
						table.insert(cy, buffer.tostring(packet.data))
						bytes += if i > 2 then buffer.len(one.data) else 0
						whole += if i > 2 then buffer.len(packet.data) else 0
					end
				end
				assert.truthy(#ben > 0, name)
				assert.truthy(table.concat(ben) == table.concat(cy), `{name}: snapshot {i} differs`)
				assert.equal({ world:apply("c", reader:received()) }, { true })
			end
			assert.truthy(bytes < whole / 2, `{name}: {bytes} of {whole}`)
		end
		follow("frozenForest")
		assert.equal(ask({ type = "playSector", sector = "groundZero" }), { true })
		follow("groundZero")
		assert.equal(ask({ type = "playSector", sector = "frozenForest" }), { true })
		follow("frozenForest")
	end),
})
