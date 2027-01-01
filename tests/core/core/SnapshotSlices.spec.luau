--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's frame may end between any two entities of a snapshot, and between any two buildings, and nothing is half read there.
local Blocks: any = require("../../../src/core/content/Blocks")
local IdleSync: any = require("../../../src/core/entities/IdleSync")
local NetClient: any = require("../../../src/core/core/NetClient")
local Threads: any = require("../../../src/core/arc/util/Threads")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local busyworld = require("../../roblox/busyworld")
local keep = require("../../keep")

-- What read and wait do, in turn, as a snapshot is read that a host cuts wherever it may.
local function read(run: () -> (), log: { string }): number
	local waits = 0
	Threads.setSlice(coroutine.yield :: any)
	local thread = coroutine.create(run)
	repeat
		local ok, why = coroutine.resume(thread)
		if not ok then
			Threads.setSlice(nil)
			error(why, 0)
		end
		if coroutine.status(thread) ~= "dead" then
			waits += 1
			table.insert(log, "waits")
		end
	until coroutine.status(thread) == "dead"
	Threads.setSlice(nil)
	return waits
end

return keep({ Vars, NetClient, IdleSync }, {
	["a frame can end before each entity of a snapshot"] = function()
		local world = busyworld.new(0, 100, 100)
		local ok, why = pcall(function()
			Vars.netClient = NetClient.new()
			local log = {}
			function NetClient.readSyncEntity(input: any)
				table.insert(log, `{input:readInt()}`)
			end
			local data = buffer.create(12)
			for n = 0, 2 do
				buffer.writeu32(data, n * 4, bit32.byteswap(n + 7))
			end
			assert.equal(
				read(function()
					NetClient.entitySnapshot(3, data)
				end, log),
				3
			)
			assert.equal(log, { "waits", "7", "waits", "8", "waits", "9" })
		end)
		world.close()
		if not ok then
			error(why, 0)
		end
	end,

	["and before each building of one"] = function()
		local world = busyworld.new(0, 100, 100)
		local ok, why = pcall(function()
			Vars.netClient = NetClient.new()
			local log, data = {}, buffer.create(12)
			for n = 0, 1 do
				local tile = Vars.world:tile(20 + n * 4, 20)
				tile:setBlock(Blocks.titaniumWall, Vars.state.rules.defaultTeam, 0)
				buffer.writeu32(data, n * 6, bit32.byteswap(tile:pos()))
				buffer.writeu16(data, n * 6 + 4, bit32.rshift(bit32.byteswap(tile.build.block.id), 16))
			end
			function IdleSync.read(build: any)
				table.insert(log, `{build.tile.x}`)
			end
			assert.equal(
				read(function()
					NetClient.blockSnapshot(2, data)
				end, log),
				2
			)
			assert.equal(log, { "waits", "20", "waits", "24" })
		end)
		world.close()
		if not ok then
			error(why, 0)
		end
	end,
})
