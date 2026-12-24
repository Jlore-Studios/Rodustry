--!strict
-- Rodustry: original file (GPL-3.0).
-- A unit that a building puts out and that is gone again in the same update, as one that is told to enter payload blocks and stands on
-- one. A client hears of both, and has no such unit then. What must arrive is sent ahead of what may be lost (roblox/server/Link), so
-- if the unit's coming were of the latter, it would come after its going, and the unit would stand there for good.
local Api = require("../../src/api")
local Call: any = require("../../src/core/gen/Call")
local Core: any = require("../../src/core/arc/Core")
local Groups: any = require("../../src/core/gen/Groups")
local Team: any = require("../../src/core/game/Team")
local UnitCommand: any = require("../../src/core/ai/UnitCommand")
local UnitPayload: any = require("../../src/core/world/blocks/payloads/UnitPayload")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local keep = require("../keep")

-- What was sent, in the order in which it goes out.
local function sorted(sent: { any }): { any }
	local out = {}
	for _, reliable in { true, false } do
		for _, one in sent do
			if one.reliable == reliable then
				table.insert(out, one)
			end
		end
	end
	return out
end

local MAP = {
	width = 40,
	height = 40,
	blocks = {
		{ block = "core-shard", x = 10, y = 10, team = "sharded" },
		{ block = "payload-conveyor", x = 25, y = 25, team = "sharded" },
	},
}

-- The names of the units that there are, but for players' and the mega that carries one.
local function units(): { string }
	local out = {}
	for _, unit in Groups.unit do
		if not unit.spawnedByCore and unit.type.name ~= "mega" then
			table.insert(out, unit.type.name)
		end
	end
	return out
end

-- Has a player in a world in which something happens to a dagger that isn't there any more in the end, and says what units their client has.
local function left(happens: (world: any, conveyor: any) -> { any }): { string }
	local world = Api.createWorld({ map = MAP :: any, mode = "sandbox", seed = 1 })
	local first, second, on = nil :: any, nil :: any, nil :: any
	local ok, err = pcall(function()
		world:join({ id = "a", name = "a", client = true, deltas = true })
		first = sorted(world:packets("a"))
		world:apply("a", { type = "connectConfirm" })
		world:step(1)
		local conveyor = Vars.world:build(25, 25)
		second = happens(world, conveyor)
		on = units()
	end)
	world:close()
	assert.truthy(ok, err)
	assert.equal(on, {}, "it is gone on the server")

	local reader = Api.packetReader()
	local has: { string } = {}
	gameclient.play({
		{ sent = first },
		{
			sent = second,
			look = function()
				has = units()
			end,
		},
	}, function() end, function(data: buffer): any
		return reader:read(data)
	end)
	return has
end

return keep({ Core, Vars }, {
	["a unit that goes into a block in the update in which it came is on no client"] = function()
		assert.equal(
			left(function(world: any, conveyor: any): { any }
				local unit = Vars.content:unit("dagger"):create(Team.sharded)
				unit:set(conveyor.x, conveyor.y)
				unit:command():command(UnitCommand.enterPayloadCommand)
				assert.truthy(UnitPayload.new(unit):dump())
				world:step(1)
				return sorted(world:packets("a"))
			end),
			{}
		)
	end,

	["nor one that is picked up after a snapshot of the same update"] = function()
		for offset = 1, 2 do
			local has = left(function(world: any, _conveyor: any): { any }
				local unit = Vars.content:unit("dagger"):spawn(Team.sharded, 100, 250)
				local mega = Vars.content:unit("mega"):spawn(Team.sharded, 100, 250)
				local out = {}
				local function take()
					for _, one in sorted(world:packets("a")) do
						table.insert(out, one)
					end
				end
				world:step(12 + offset)
				take()
				local server, ticks = Vars.netServer, 0
				local write = server.writeEntitySnapshotsAll
				server.writeEntitySnapshotsAll = function(...: any)
					write(...)
					if ticks == 0 then
						ticks = 1
						Core.app:post(function()
							Call.pickedUnitPayload(mega, unit)
							assert.equal(mega.payloads.size, 1)
							ticks = 2
						end)
					end
				end
				while ticks < 2 do
					world:step(4)
					take()
				end
				server.writeEntitySnapshotsAll = write
				return out
			end)
			assert.equal(has, {}, `{offset}`)
		end
	end,

	["nor one that goes into a block after a snapshot of the same update"] = function()
		-- The snapshot is in the first ticks of an update of four.
		for offset = 1, 2 do
			local has = left(function(world: any, conveyor: any): { any }
				local unit = Vars.content:unit("dagger"):spawn(Team.sharded, conveyor.x, conveyor.y)
				local out = {}
				local function take()
					for _, one in sorted(world:packets("a")) do
						table.insert(out, one)
					end
				end
				world:step(12 + offset)
				take()
				-- The unit is told to go in once a snapshot was written, two ticks before the update ends.
				local server, gone = Vars.netServer, false
				local write = server.writeEntitySnapshotsAll
				server.writeEntitySnapshotsAll = function(...: any)
					write(...)
					-- The conveyor has carried it on meanwhile.
					unit:set(conveyor.x, conveyor.y)
					unit:command():command(UnitCommand.enterPayloadCommand)
					gone = true
				end
				while not gone do
					world:step(4)
					take()
				end
				server.writeEntitySnapshotsAll = write
				world:step(4)
				take()
				return out
			end)
			assert.equal(has, {}, `{offset}`)
		end
	end,
})
