--!strict
-- Rodustry: original file (GPL-3.0).
-- A place's own script around a campaign's server, written as docs/API.md has it, and what happens to it while a launch
-- loads: a guest comes, the owner leaves the place, the server closes. Once with a store of the server's, and once where the
-- place itself keeps each host's campaign and gives it by nextRound.

local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local setup, slowly, campaign, capture = campaigns.setup, campaigns.slowly, campaigns.campaign, campaigns.capture
local sector, pass, settle, told = campaigns.sector, campaigns.pass, campaigns.settle, campaigns.told

type Place = {
	it: any,
	ana: any,
	-- What the place itself has kept of Ana's campaign, and each time that it did.
	held: buffer?,
	keeps: number,
	heard: { string },
}

-- The place's script. Its own keeping is what a script without `store` does.
local function script(it: any, stored: boolean, held: buffer?): Place
	local own: Place = { it = it, ana = nil, held = held, keeps = 0, heard = {} }
	local env = it.place.server
	local options = campaign(it, if stored then nil else { store = false })
	function options.mayEnter(player: any): (boolean, string?)
		-- One that asks somewhere else first.
		env.task.wait()
		return player.Name ~= "eve", "You were asked to leave."
	end
	function options.onEvent(event: any)
		if event.type == "world" or event.type == "sectorStarted" or event.type == "joined" or event.type == "left" then
			table.insert(own.heard, `{event.type} {event.map or event.name or event.player}`)
		end
	end
	local server = it.start(options)
	local function keepIt()
		local state = server:saveCampaign()
		if state ~= nil then
			own.held = state
			own.keeps += 1
		end
	end
	if stored then
		return own
	end
	env.task.spawn(function()
		while server:status() ~= nil do
			env.task.wait(300)
			keepIt()
		end
	end)
	env.services.Players.PlayerRemoving:Connect(function(player: any)
		if campaigns.isAna(player) then
			keepIt()
		end
	end)
	env.game:BindToClose(function()
		-- It waits for a world that is being made, so that the launch is in what is kept.
		server:status()
		keepIt()
		server:stop("The server is closing.")
	end)
	return own
end

-- One who comes, is asked about, and is in.
local function enter(it: any, name: string): any
	local machine = it.enter(name)
	it.beat(2)
	machine.link:send({ type = "connectConfirm" })
	it.beat(1)
	return machine
end

-- Ana's server, with Ana and Bo, as her launch to frozenForest begins to load.
local function launching(it: any, stored: boolean): (Place, any)
	local own = script(it, stored)
	own.ana = enter(it, "ana")
	if not stored then
		-- Theirs, once they are there. The first time there is none.
		assert.equal(it.server:nextRound({ campaign = { state = own.held }, planets = { "serpulo" } }), true)
		it.beat(1)
		own.ana.link:send({ type = "connectConfirm" })
		it.beat(1)
	end
	local bo = enter(it, "bo")
	capture()
	it.beat(1)
	table.clear(own.heard)
	table.clear(own.ana.packets)
	table.clear(bo.packets)
	it.look = 0.03
	coroutine.resume(coroutine.create(function()
		own.ana.link:send(campaigns.LAUNCH)
	end))
	it.beat(2)
	assert.truthy(it.server.game.loading ~= nil)
	return own, bo
end

local function names(it: any): { string }
	local out = {}
	for _, player in it.server:players() do
		table.insert(out, player.name)
	end
	return out
end

-- With the world that the launch goes to.
local function there(it: any)
	settle(it)
	it.look = 0
	it.beat(3)
end

-- What the next server has of it.
local function another(it: any, own: Place, stored: boolean, body: (it: any) -> ())
	local data, held = it.data, own.held
	setup(function(next_: any)
		next_.data = data
		next_.start(campaign(next_, if stored then nil else { store = false, state = held }))
		body(next_)
	end)()
end

local function each(body: (it: any, stored: boolean) -> (() -> ())?): () -> ()
	return function()
		for _, stored in { true, false } do
			local after: (() -> ())? = nil
			slowly(function(it: any)
				after = body(it, stored)
			end)()
			if after ~= nil then
				after()
			end
		end
	end
end

return keep({ Core, Vars, FileSystem }, {
	["a guest who comes while a launch loads is let in to where it went"] = each(function(it, stored): (() -> ())?
		local own, bo = launching(it, stored)
		-- Cy, and one whom the place doesn't want.
		local cy, eve = it.enter("cy"), it.enter("eve")
		it.beat(5)
		assert.truthy(it.server.game.loading ~= nil)
		assert.equal({ #cy.packets, #told(eve, "WorldStream") }, { 0, 0 })
		there(it)
		assert.equal({ #told(own.ana, "WorldStream"), #told(bo, "WorldStream") }, { 1, 1 })
		assert.equal(#told(cy, "WorldStream"), 1)
		for _, machine in { own.ana, bo, cy, eve } do
			machine.link:send({ type = "connectConfirm" })
		end
		it.beat(2)
		assert.equal(names(it), { "ana", "bo", "cy" })
		assert.equal(sector(it), "frozenForest")
		-- A guest is one: it isn't theirs to go anywhere.
		cy.link:send({ type = "playSector", sector = "groundZero" })
		it.beat(1)
		assert.equal(sector(it), "frozenForest")
		-- And whose it is still can.
		own.ana.link:send({ type = "playSector", sector = "groundZero" })
		it.beat(1)
		assert.equal(sector(it), "groundZero")
		assert.equal(it.warnings, {})
		return nil
	end),

	["an owner who leaves the place while it loads has the launch, and is the owner when they are back"] = each(
		function(it, stored): (() -> ())?
			local own, bo = launching(it, stored)
			local before = own.keeps
			it.leave(own.ana)
			-- What the place keeps as they go is theirs, from before the launch, or nothing.
			assert.equal(own.keeps - before, if own.held == nil then 0 else 1)
			there(it)
			bo.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal({ sector(it), names(it) }, { "frozenForest", { "bo" } } :: { any })
			-- The campaign goes on for who is there.
			local tick = it.server:status().tick
			it.beat(5)
			assert.equal(it.server:status().tick, tick + 5)
			bo.link:send({ type = "playSector", sector = "groundZero" })
			it.beat(1)
			assert.equal(sector(it), "frozenForest")
			-- What the owner left behind is nobody's.
			own.ana.link:send({ type = "playSector", sector = "groundZero" })
			it.beat(1)
			assert.equal(sector(it), "frozenForest")

			own.ana = enter(it, "ana")
			assert.equal(names(it), { "bo", "ana" })
			own.ana.link:send({ type = "playSector", sector = "groundZero" })
			it.beat(1)
			assert.equal(sector(it), "groundZero")
			assert.equal(it.warnings, {})
			return nil
		end
	),

	["if everyone leaves meanwhile, the campaign stands still where the launch went"] = each(
		function(it, stored): (() -> ())?
			local own, bo = launching(it, stored)
			it.leave(bo)
			it.leave(own.ana)
			there(it)
			assert.equal({ sector(it), names(it) }, { "frozenForest", {} } :: { any })
			local tick = it.server:status().tick
			pass(it, 320)
			assert.equal(it.server:status().tick, tick)
			assert.equal(it.warnings, {})
			it.server:stop()
			return function()
				another(it, own, stored, function(next_)
					assert.equal(sector(next_), "frozenForest")
				end)
			end
		end
	),

	["a server that closes meanwhile has the launch in what is kept"] = each(function(it, stored): (() -> ())?
		local own, bo = launching(it, stored)
		-- As Roblox does it: everyone goes, and what BindToClose was given runs, all at once.
		local closing = {}
		for _, close in it.closing do
			local thread = coroutine.create(close)
			assert.truthy(coroutine.resume(thread))
			table.insert(closing, thread)
		end
		it.leave(bo)
		it.leave(own.ana)
		assert.equal(coroutine.status(closing[1]), "suspended")
		-- Roblox gives it 30 seconds.
		local begun = it.place.now
		settle(it)
		local loaded = it.place.now - begun
		it.look = 0
		for _ = 1, 100 do
			it.place.now += 0.1
			it.beat(1)
		end
		for _, thread in closing do
			assert.equal(coroutine.status(thread), "dead")
		end
		assert.truthy(loaded > 0)
		assert.equal(it.warnings, {})
		return function()
			another(it, own, stored, function(next_)
				assert.equal(sector(next_), "frozenForest")
				assert.equal(#next_.server:campaignStatus().sectors, 2)
			end)
		end
	end),
})
