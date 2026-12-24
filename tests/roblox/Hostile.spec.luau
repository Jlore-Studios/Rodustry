--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server while changed clients send it whatever they like (tests/hostile.luau), and the whole client
-- of a player beside them, given all that the server sent her: her game goes on, and she stays in it.

local assert = require("../assert")
local clients = require("./clients")
local Config = (require("../../src/core/net/Administration") :: any).Config
local Core = require("../../src/core/arc/Core") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local hostile = require("../hostile")
local keep = require("../keep")
local place = require("./place")
local Rand = require("../../src/core/arc/math/Rand")
local serving = require("./serving")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

local SEED, TICKS, INTENTS_A_TICK = 6, 240, 3
-- They come to another place this often, and send nothing until the others have been told of the unit they came in.
local STAY, SETTLE = 60, 26

local function playerOf(name: string): any
	return Groups.player:find(function(player: any): boolean
		return player.name == name
	end)
end

-- What no client of ours would put on the remote, whose reader gets it before any intent is read.
local function junk(rand: Rand.Rand): any
	local how = rand:randomInt(6)
	if how <= 2 then
		local out = buffer.create(rand:randomInt(200))
		for i = 0, buffer.len(out) - 1 do
			buffer.writeu8(out, i, rand:randomInt(255))
		end
		return out
	end
	return ({ 0 / 0, "text", {}, buffer.create(100000) } :: { any })[how - 2]
end

-- What is the place's own to take, with something odd in it.
local function placeIntent(rand: Rand.Rand): any
	local function odd(): any
		return ({ 0 / 0, -1, 1e300, "a", {}, true, { 0, 4095 }, { 5, 0 }, { 0 / 0, 1 } } :: { any })[1 + rand:randomInt(
			8
		)]
	end
	local how = rand:randomInt(9)
	if how == 0 then
		return { type = "enter", session = odd(), color = odd(), mobile = odd(), names = odd() }
	elseif how == 1 then
		return { type = "connectConfirm" }
	elseif how == 2 then
		return { type = odd() }
	elseif how == 3 then
		return { type = "showBuildings", places = odd() }
	end
	return { type = "packetsReceived", ranges = odd() }
end

-- All that Ana was fired, tick by tick.
local function serve(): { { serving.Fired } }
	return serving.play(function(): any
		return hostile.options(SEED)
	end, function(served: serving.Served): any
		local it = served.it
		local rand = Rand.new(SEED)
		local hers: { serving.Fired } = {}
		for _, name in { "Events", "Packets", "Snapshots" } do
			local remote = it.remotes[name]
			local fire = remote.FireClient
			remote.FireClient = function(self: any, player: any, ...: any)
				if player == served.ana.player then
					table.insert(hers, { remote = name, args = { ... } })
				end
				fire(self, player, ...)
			end
		end
		-- So that they aren't kicked for how often they ask.
		Config.interactRateLimit:set(1000000)
		Config.interactRateKick:set(10000000)
		served.tick()
		local source = hostile.new(rand, hostile.fill(rand))
		local odd = Rand.new(SEED + 1)
		local more = hostile.new(odd, source.places)
		-- She comes again, to a world that has all of it.
		served.ana.link:leave()
		served.tick()
		hers = {}
		served.ana.link:enter({ color = "ff8000" })
		local by: { { serving.Fired } } = {}
		local function tick()
			served.tick()
			table.insert(by, hers)
			hers = {}
		end
		tick()
		served.ana.link:send({ type = "connectConfirm" })
		for _ = 1, 5 do
			tick()
		end

		local came = 0
		local function come(): { machine: place.Machine, name: string }
			came += 1
			local machine = it.machine(`changed{came}`, `C{came}`)
			machine.link:enter({})
			machine.link:send({ type = "connectConfirm" })
			return { machine = machine, name = `C{came}` }
		end
		local changed = { come(), come() }
		-- One who comes and goes, and says so in odd ways.
		local restless = come().machine
		for t = 1, TICKS do
			for i, one in changed do
				local player = playerOf(one.name)
				if player == nil then
					if t % STAY == 0 then
						changed[i] = come()
					end
				elseif i == 2 and player.team ~= Team.crux then
					player:setTeam(Team.crux)
					player:clearUnit()
				elseif t % STAY == 0 then
					source:move(player)
				elseif t % STAY >= SETTLE then
					local intents = {}
					for n = 1, INTENTS_A_TICK do
						intents[n] = source:intent(player)
					end
					table.insert(intents, more:spoil(more:intent(player)))
					for _, intent in intents do
						one.machine.link:send(intent)
					end
					it.remotes.Intents.OnServerEvent:fire(one.machine.player, junk(rand))
				end
				table.clear(one.machine.packets)
			end
			restless.link:send(placeIntent(odd))
			table.clear(restless.packets)
			if t % 30 == 0 then
				served.ana.link:send({
					type = "clientSnapshot",
					x = 100,
					y = 100,
					viewX = 800,
					viewY = 800,
					viewWidth = 2000,
					viewHeight = 1500,
				})
			end
			tick()
		end
		-- A tick that throws ends the round for all, and a new one begins.
		assert.equal(it.server.warnings, {})
		assert.equal(served.game.round, 1)
		local ana = playerOf("Ana")
		assert.truthy(ana ~= nil, "she is still in the server's game")
		assert.equal({ ana.team.name, ana.admin }, { "sharded", false } :: { any })
		return by
	end)
end

return keep({ Core, Vars }, {
	["whatever others send, a player stays in the game and it is shown"] = function()
		local by = serve()
		clients.playing(false, function(shown: clients.Shown)
			local player = shown.player
			shown.load()
			player.about.Value = "x"
			Vars.ui.join:connect("rodustry", 6567)
			shown.frame(30)
			local session = player.sent[1].session
			local show, shows = Vars.net.showError, {}
			Vars.net.showError = function(self: any, problem: any)
				table.insert(shows, tostring(problem))
				show(self, problem)
			end
			for i, all in by do
				serving.fire(player, all, session)
				if i < 5 or i % 2 == 0 then
					shown.frame(1)
				end
				assert.equal(shows, {}, `tick {i}`)
			end
			assert.equal({ Vars.net:client(), Vars.state:isGame(), Vars.player.name }, { true, true, "Ana" } :: { any })
			assert.equal(player.kicked, nil)
			assert.truthy(Groups.unit:size() > 20)
			Vars.net.showError = nil
			-- Out of the game, while there is still something to stop its sounds.
			Vars.netClient:disconnectQuietly()
			Vars.logic:reset()
			shown.frame(5)
			assert.equal(Vars.state:isMenu(), true)
		end)()
	end,
})
