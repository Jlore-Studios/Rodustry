--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign's player who queues a hundred plans at once: none is lost on its way through the client's queue, the snapshots and the
-- server's queue, however fast it builds. A place's server and the player's client, each on its own (tools/soak).
local assert = require("../assert")
local loader = require("../../bench/loader")
local Soak = require("../../tools/soak/Soak") :: any

local MANY = 100

-- Queues them on the client, waits that many ticks, and tells how many stand, and how many of the plans the client still has.
local function build(names: { string }, speed: number, ticks: number, delay: number, loss: number): { number }
	local soak = Soak.new({
		mode = "campaign",
		sector = "groundZero",
		players = 1,
		seed = 3,
		length = 2,
		delay = delay,
		loss = loss,
		loads = { loader.new("server"), loader.new("server") },
	})
	local seat = soak.seats[1]
	seat.acts.act = function() end
	local function wait(updates: number)
		for _ = 1, updates do
			soak:step(true)
		end
	end
	wait(180)
	assert.truthy(seat.client.playing(), "they aren't in yet")

	local server, Vars = soak.server.Vars, seat.client.Vars
	local rules = server.state.rules
	-- unlock() tells the clients, which drop the plans of what they don't know to be unlocked, as upstream's do.
	for _, name in names do
		server.content:block(name):unlock()
	end
	rules.buildSpeedMultiplier = speed
	rules.teams:get(rules.defaultTeam).infiniteResources = true
	soak.load("src/core/gen/Call").setRules(rules)
	wait(30)

	local BuildPlan = seat.load("src/core/entities/units/BuildPlan")
	local Build = seat.load("src/core/world/Build")
	local unit = Vars.player.unit
	local x, y = unit.x // 8, unit.y // 8
	local all: { { x: number, y: number, name: string } } = {}
	-- In reach. The next name comes only once this one has its place, and a drill takes a tile more to the right and above.
	local taken: { [number]: boolean } = {}
	for tx = x - 18, x + 18 do
		for ty = y - 18, y + 18 do
			local block = Vars.content:block(names[#all % #names + 1])
			local free = Build.validPlace(block, Vars.player.team, tx, ty, 0)
			local tiles = {}
			for dx = 0, block.size - 1 do
				for dy = 0, block.size - 1 do
					local tile = (tx + dx) * 1000 + ty + dy
					table.insert(tiles, tile)
					free = free and not taken[tile]
				end
			end
			if #all < MANY and free then
				for _, tile in tiles do
					taken[tile] = true
				end
				table.insert(all, { x = tx, y = ty, name = block.name })
			end
		end
	end
	assert.equal(#all, MANY)
	for _, at in all do
		unit.plans:addLast(BuildPlan.new(at.x, at.y, 0, Vars.content:block(at.name)))
	end
	wait(ticks // 2)
	local stand = 0
	for _, at in all do
		if server.world:tile(at.x, at.y):block().name == at.name then
			stand += 1
		end
	end
	local left = unit.plans.size
	assert.equal(soak.order, {})
	soak:close()
	return { stand, left }
end

return {
	["a hundred plans in a fast game all stand, with late and lost packets"] = function()
		assert.equal(build({ "conveyor", "mechanical-drill", "duo", "copper-wall" }, 14, 480, 9, 5), { MANY, 0 })
	end,

	["a hundred cheap plans at the usual speed all stand"] = function()
		assert.equal(build({ "conveyor", "junction" }, 1, 2400, 3, 0), { MANY, 0 })
	end,
}
