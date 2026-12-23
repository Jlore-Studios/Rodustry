--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign on a place's server (roblox/server): who its owner is, what goes along from sector to sector, and how the place
-- keeps it.

local assert = require("../assert")
local Call = require("../../src/core/gen/Call") :: any
local ContentType = require("../../src/core/ctype/ContentType") :: any
local hostcampaign = require("../hostcampaign")
local hosted = require("./hosted")
local keep = require("../keep")
local Core = require("../../src/core/arc/Core")
local Vars = require("../../src/core/Vars") :: any

local setup = hosted.setup

-- The server with a campaign, whose files are the test's.
local function start(it: hosted.Hosted, more: { [string]: any })
	it.place.server.load("roblox/server/Files").use = function() end
	local options: { [string]: any } = {
		rounds = function(): any
			return { campaign = { state = more.state }, planets = { "serpulo" }, seed = 3 }
		end,
		isOwner = function(player: any): boolean
			return player.Name == "ana"
		end,
	}
	for name, value in more do
		if name ~= "state" then
			options[name] = value
		end
	end
	it.start(options)
end

-- What a machine's client got of one call.
local function told(machine: any, call: string): number
	local count = 0
	for _, data in machine.packets do
		local packet = machine.read(data)
		if packet ~= nil and (packet.call == call or (packet.kind ~= nil and packet.kind.name == call)) then
			count += 1
		end
	end
	table.clear(machine.packets)
	return count
end

return keep({ Core, Vars }, {
	["its owner goes from sector to sector, the others go along, and the place keeps it"] = hostcampaign.closing(
		function()
			local kept: buffer?
			setup(function(it)
				local events: { string } = {}
				start(it, {
					onEvent = function(event: any)
						if event.type == "sectorStarted" or event.type == "world" then
							table.insert(events, event.type .. " " .. (event.name or event.round))
						end
					end,
				})
				assert.equal(it.server:campaign().sector.preset, "groundZero")
				local ana, bo = it.enter("ana"), it.enter("bo")
				it.beat(5)

				-- A sector has its own objectives. What there is to do in a round of survival isn't what they are told.
				local heard: { string } = {}
				for _, data in ana.packets do
					local packet = ana.read(data)
					if packet ~= nil and packet.call == "sendMessage" then
						packet:handled()
						table.insert(heard, packet.message)
					end
				end
				assert.equal(heard, { "[accent]ana[accent] has connected.", "[accent]bo[accent] has connected." })

				-- Only the owner's.
				bo.link:send({ type = "renameSector", sector = "groundZero", name = "Mine" })
				assert.truthy(it.server:campaign().sector.name ~= "Mine")
				-- And what they write goes through the filter.
				ana.link:send({ type = "renameSector", sector = "groundZero", name = "A bad home" })
				assert.equal(it.server:campaign().sector.name, "A ### home")

				-- Captured, and on to the next: everyone's client is sent it, and they are in once it says so.
				Call.sectorCapture()
				Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
				it.beat(5)
				for _, item in { "copper", "lead" } do
					Vars.state.rules.defaultTeam:core().items:set(Vars.content:item(item), 4000)
				end
				table.clear(ana.packets)
				table.clear(bo.packets)
				local tick = it.server:status().tick
				ana.link:send({ type = "playSector", sector = "frozenForest", items = { copper = 500 } })
				assert.equal(it.server:campaign().sector.preset, "frozenForest")
				it.beat(1)
				assert.equal(it.server:status().tick, tick + 1)
				assert.equal({ told(ana, "WorldStream"), told(bo, "WorldStream") }, { 1, 1 })
				ana.link:send({ type = "connectConfirm" })
				bo.link:send({ type = "connectConfirm" })
				it.beat(1)
				assert.equal(#it.server:players(), 2)
				assert.truthy(string.find(buffer.tostring(it.server.game:about()), "ozen", 1, true))
				assert.equal(events, { "world 1", "sectorStarted groundZero", "sectorStarted frozenForest" })
				-- It is one round still.
				assert.equal(it.server:status().number, 1)
				kept = it.server:saveCampaign()
				assert.equal(it.warnings, {})

				-- The next round needn't be one.
				assert.equal(it.server:nextRound(hosted.options()), true)
				assert.equal({ it.server:campaign(), it.server:saveCampaign() }, {})
				it.beat(1)
				ana.link:send({ type = "connectConfirm" })
				it.beat(1)
				assert.equal(it.server:players()[1].name, "ana")
				assert.equal(it.warnings, {})
			end)
			setup(function(it)
				start(it, { state = kept })
				assert.equal(it.server:campaign().sector.preset, "frozenForest")
				assert.equal(#it.server:campaign().sectors, 2)
				local names = {}
				for _, sector in it.server:campaign().sectors do
					names[sector.preset] = sector.name
				end
				assert.equal(names, { frozenForest = "frozenForest", groundZero = "A ### home" })
				it.server:stop()
				assert.equal({ it.server:campaign(), it.server:saveCampaign() }, {})
			end)
		end
	),

	["it is nobody's if the place doesn't say whose"] = hostcampaign.closing(function()
		setup(function(it)
			it.place.server.load("roblox/server/Files").use = function() end
			it.start({
				rounds = function(): any
					return { campaign = {}, planets = { "serpulo" }, seed = 3 }
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			ana.link:send({ type = "renameSector", sector = "groundZero", name = "Mine" })
			assert.truthy(it.server:campaign().sector.name ~= "Mine")
		end)
	end),

	["a text that was filtered once its sector was left isn't for the next"] = hostcampaign.closing(function()
		setup(function(it)
			start(it, {})
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(60)
			Call.sectorCapture()
			Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
			it.beat(5)
			local core = Vars.state.rules.defaultTeam:core()
			core.items:set(Vars.content:item("copper"), 4000)
			core.items:set(Vars.content:item("lead"), 4000)

			local waiting: thread? = nil
			it.server.game.options.texts.filter.hook = function(text: string): string
				waiting = coroutine.running()
				coroutine.yield()
				return text
			end
			local pings: { any } = {}
			local world = it.server.game.world
			it.server.game.world = setmetatable({
				apply = function(_self: any, id: string, intent: any): (boolean, string?)
					if intent.type == "pingLocation" then
						table.insert(pings, intent.text)
						return true
					end
					return world:apply(id, intent)
				end,
			}, {
				__index = function(_self: any, name: string): any
					return function(_: any, ...: any): ...any
						return world[name](world, ...)
					end
				end,
			})
			local function ping(text: string)
				it.place.now += 100
				coroutine.wrap(function()
					bo.link:send({ type = "pingLocation", x = 50, y = 50, text = text })
				end)()
			end
			ping("here")
			assert.truthy(coroutine.resume(waiting :: thread))
			assert.equal(pings, { "here" })
			ping("over there")
			ana.link:send({ type = "playSector", sector = "frozenForest" })
			assert.equal(it.server:campaign().sector.preset, "frozenForest")
			assert.truthy(coroutine.resume(waiting :: thread))
			assert.equal(pings, { "here" })
			-- Everyone who looks at the list of servers sees where they are now.
			assert.equal(buffer.tostring(it.server.game:about()), buffer.tostring(bo.link:about()))
			it.server.game.world = world
			assert.equal(it.warnings, {})
		end)
	end),

	["whether someone is the owner is asked as the rest is, and nobody is if it can't be known"] = hostcampaign.closing(
		function()
			setup(function(it)
				local answer: thread? = nil
				start(it, {
					isOwner = function(player: any): boolean
						if player.Name == "bo" then
							error("no idea", 0)
						end
						answer = coroutine.running()
						return coroutine.yield()
					end,
				})
				local ana, bo = it.enter("ana"), it.enter("bo")
				it.beat(1)
				-- One waits for the answer, and the other is in without what it would have given.
				assert.equal(#ana.packets, 0)
				assert.equal(#it.warnings, 1)
				assert.truthy(string.find(it.warnings[1], "no idea", 1, true))
				bo.link:send({ type = "renameSector", sector = "groundZero", name = "Bo's" })
				assert.truthy(it.server:campaign().sector.name ~= "Bo's")
				assert.truthy(coroutine.resume(answer :: thread, true))
				ana.link:send({ type = "connectConfirm" })
				it.beat(1)
				it.place.now += 100
				ana.link:send({ type = "renameSector", sector = "groundZero", name = "Ana's" })
				assert.equal(it.server:campaign().sector.name, "Ana's")
			end)
		end
	),
})
