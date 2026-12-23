--!strict
-- Rodustry: original file (GPL-3.0).
-- A server that is late: Runner gives the ticks that are due as one longer step, and Game's times go by ticks.

local assert = require("../assert")
local games = require("./games")
local host = require("./host")

-- A runner, and what its Heartbeats of so many ticks each made it run.
local function runner(): (any, (ticks: number) -> { number })
	local world = host.new()
	local heartbeat: any
	world.services.RunService = {
		Heartbeat = {
			Connect = function(_self: any, fn: any): any
				heartbeat = fn
				return { Disconnect = function() end }
			end,
		},
	}
	local ran: { number } = {}
	local it = world.load("roblox/server/Runner").new(function(ticks: number)
		table.insert(ran, ticks)
	end)
	it:start()
	return it,
		function(ticks: number): { number }
			table.clear(ran)
			heartbeat(ticks / 60)
			return table.clone(ran)
		end
end

local function sum(list: { number }): number
	local total = 0
	for _, value in list do
		total += value
	end
	return total
end

return {
	["on time a Heartbeat runs one tick"] = function()
		local it, beat = runner()
		for _ = 1, 120 do
			assert.equal(beat(1), { 1 })
		end
		assert.equal(it.step.dropped, 0)
	end,

	["late by 2, they are one step of 2, and back on time one of 1"] = function()
		local it, beat = runner()
		assert.equal(beat(1), { 1 })
		assert.equal(beat(2), { 2 })
		assert.equal(beat(1), { 1 })
		assert.equal(beat(3), { 3 })
		assert.equal(beat(4), { 4 })
		assert.equal(beat(1), { 1 })
		assert.equal(it.step.dropped, 0)
	end,

	["late by 10, they are one step of 4 and the rest is dropped, and back on time one of 1"] = function()
		local it, beat = runner()
		assert.equal(beat(10), { 4 })
		assert.equal(it.step.dropped, 6)
		assert.equal(beat(1), { 1 })
		assert.equal(beat(1), { 1 })
		assert.equal(it.step.dropped, 6)
	end,

	["Heartbeats that are never quite a tick apart run ticks of 1, and lose none"] = function()
		local it, beat = runner()
		local total, twice = 0, 0
		for i = 1, 600 do
			local ran = beat(if i % 2 == 0 then 1.2 else 0.8)
			for _, ticks in ran do
				assert.equal(ticks, 1)
			end
			twice += if #ran == 2 then 1 else 0
			total += #ran
		end
		-- And at 58 a second, two are due now and then.
		for _ = 1, 580 do
			local ran = beat(60 / 58)
			for _, ticks in ran do
				assert.equal(ticks, 1)
			end
			twice += if #ran == 2 then 1 else 0
			total += #ran
		end
		assert.truthy(twice > 0)
		assert.truthy(math.abs(total - 1200) <= 1, tostring(total))
		assert.equal(it.step.dropped, 0)
	end,

	["a server that takes a tick and a half for each keeps up"] = function()
		local it, beat = runner()
		local total = 0
		for _ = 1, 400 do
			local ran = beat(1.5)
			assert.truthy(#ran <= 1)
			total += sum(ran)
		end
		assert.equal(total, 600)
		assert.equal(it.step.dropped, 0)
	end,

	["the world's updates are as long as the steps, and the server's times go by ticks"] = function()
		games.setup(function(it)
			local ada = it.enter("Ada")
			it.tick(1)
			local began = it.game.world:status().tick
			assert.equal(it.game.age, began)
			local updates = 0
			local step = it.game.world
			for _ = 1, 30 do
				it.place.now += 4 / 60
				it.game:tick(4)
				updates += 1
			end
			assert.equal(step:status().tick - began, 4 * updates)
			assert.equal(it.game.age, step:status().tick)

			-- Whoever is in the place is told of the server each second, however long the steps are.
			local tells = 0
			local about = it.link.about
			it.link.about = function(...: any)
				tells += 1
				return about(...)
			end
			for _ = 1, 100 do
				it.place.now += 3 / 60
				it.game:tick(3)
			end
			it.link.about = nil
			assert.equal(tells, 5)

			-- A round that is over shows for as many ticks.
			local round = it.game.round
			it.game.left = it.Game.EXTRA_TICKS
			for _ = 1, it.Game.EXTRA_TICKS / 4 - 1 do
				it.game:tick(4)
			end
			assert.equal(it.game.round, round)
			it.game:tick(4)
			assert.equal(it.game.round, round + 1)
			assert.truthy(ada ~= nil)
		end)
	end,

	["how a round stands is told every 60 ticks, also when no step ends on one"] = function()
		games.setup(function(it)
			for name in it.options do
				it.options[name] = nil
			end
			it.options.mode, it.options.config = "hexPvp", { rings = 1 }
			it.game:begin()
			local ada = it.enter("Ada")
			it.tick(2)
			it.heard(ada)
			local told = 0
			for _ = 1, 100 do
				it.place.now += 7 / 60
				-- 7 ticks, so that few of these end on a multiple of 60.
				it.game:tick(4)
				it.game:tick(3)
				told += games.count(it.heard(ada), "setHudTextReliable")
			end
			-- 2 ticks and 700 more.
			assert.equal(told, 702 // 60)
		end)
	end,
}
