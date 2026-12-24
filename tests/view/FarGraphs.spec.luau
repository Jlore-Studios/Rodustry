--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's power graph keeps what a consumer needs that stands still (src/view/Horizon, PowerGraph.apart). What it needs and what each
-- in the view has are what they would be on the server, whatever happens to one that stands still.
local Api = require("../../src/api")
local ByteArrayOutputStream: any = require("../../src/core/java/ByteArrayOutputStream")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local DataInputStream: any = require("../../src/core/java/DataInputStream")
local DataOutputStream: any = require("../../src/core/java/DataOutputStream")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local IdleSync = require("../../src/core/entities/IdleSync")
local LAccess: any = require("../../src/core/logic/LAccess")
local Reads: any = require("../../src/core/arc/util/io/Reads")
local ReusableByteInStream: any = require("../../src/core/arc/util/io/ReusableByteInStream")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local Writes: any = require("../../src/core/arc/util/io/Writes")
local assert = require("../assert")
local keep = require("../keep")

type At = (x: number, y: number) -> any

-- Nodes from 80 to 155 with a mender at each, a smelter at the far end, and a panel that makes too little for them. The view is 20 by 20 tiles
-- around the first. `after` is asked when a frame is over.
local function play(client: boolean, frames: number, before: (frame: number, at: At) -> (), after: (at: At) -> ())
	keep({ Core, Vars, Idle, Horizon }, {
		play = function()
			local blocks: { any } = { { block = "core-shard", x = 200, y = 50, team = "sharded" } }
			local function place(block: string, x: number, y: number)
				table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
			end
			-- the first in the group, whose place another takes when it goes
			place("mender", 170, 40)
			for x = 80, 155, 15 do
				place("power-node-large", x, 20)
				place("mender", x, 25)
			end
			place("silicon-smelter", 155, 15)
			-- without a node, and so without power
			place("mender", 155, 30)
			place("solar-panel-large", 80, 15)
			local world = Api.createWorld({
				map = { width = 220, height = 60, blocks = blocks } :: any,
				mode = "survival",
				seed = 3,
			})
			local net = Vars.net
			local clientOf, was, internal = rawget(net, "client"), Time.delta, Time.getInternalTime()
			local function at(x: number, y: number): any
				local build = Vars.world:build(x, y)
				assert.truthy(build, `nothing stands at {x}, {y}`)
				return build
			end
			local ok, why = pcall(function()
				for x = 80, 155, 15 do
					local node = at(x, 20)
					node:configured(nil, at(x, 25):pos())
					if x < 155 then
						node:configured(nil, at(x + 15, 20):pos())
					end
				end
				at(155, 20):configured(nil, at(155, 15):pos())
				at(80, 20):configured(nil, at(80, 15):pos())
				if client then
					function net.client(): boolean
						return true
					end
				end
				Core.camera = Camera.new()
				Core.camera:resize(160, 160)
				Core.camera.position:set(80 * 8, 20 * 8)
				Time.delta = 1
				for frame = 1, frames do
					before(frame, at)
					Time.update()
					Vars.state.updateId += 1
					Groups.powerGraph:update()
					Turrets.update(frame % 2 == 0)
					after(at)
				end
			end)
			net.client, Time.delta = clientOf, was
			Time.setInternalTime(internal)
			world:close()
			if not ok then
				error(why, 0)
			end
		end,
	}).play()
end

-- When stir does what changes who should have power.
local CHANGES: { [number]: boolean } = { [60] = true, [100] = true, [180] = true, [260] = true }

-- What changes the balance of the graph from afar, one after another. Each lasts to the end of a run.
local function stir(frame: number, at: At)
	if frame == 60 then
		at(140, 25):control(LAccess.enabled, 0, 0, 0, 0)
	elseif frame == 100 then
		at(140, 25):control(LAccess.enabled, 1, 0, 0, 0)
	elseif frame == 130 then
		-- the last of the group takes its place there
		at(170, 40).tile:remove()
	elseif frame == 150 then
		at(125, 25):applyBoost(2, 1000)
	elseif frame == 180 then
		local smelter = at(155, 15)
		local stream = ByteArrayOutputStream.new()
		smelter.items:add(Vars.content:item("coal"), 5)
		smelter.items:add(Vars.content:item("sand"), 5)
		smelter:writeSync(Writes.new(DataOutputStream.new(stream)))
		smelter.items:clear()
		local bytes, input = stream:toByteArray(), ReusableByteInStream.new()
		input:setBytes(bytes)
		IdleSync.read(smelter, Reads.new(DataInputStream.new(input)), smelter:version(), input, bytes)
	elseif frame == 185 then
		-- those who come into the view are told what they have
		Core.camera.position:set(140 * 8, 20 * 8)
	elseif frame == 190 then
		Core.camera.position:set(80 * 8, 20 * 8)
	elseif frame == 230 then
		at(110, 25).tile:remove()
	elseif frame == 260 then
		-- a consumer that comes
		Vars.world:tile(110, 25):setBlock(Vars.content:block("mender"), Vars.state.rules.defaultTeam, 0)
		at(110, 20):configured(nil, at(110, 25):pos())
	elseif frame == 300 then
		-- a node goes, and with it all behind it
		at(125, 20).tile:remove()
	end
end

return {
	["what it needs, and the status of all in the view, are the server's"] = function()
		local function lines(client: boolean): { string }
			local out = {}
			play(client, 340, stir, function(at)
				local graph = at(80, 25).power.graph
				local shown = {}
				local view = Core.camera.position.x // 8
				for x = 80, 155, 15 do
					local build = Vars.world:build(x, 25)
					if build ~= nil and math.abs(x - view) <= 15 then
						table.insert(shown, build.power.status)
					end
				end
				table.insert(
					out,
					`{#out + 1}: {graph.lastPowerNeeded} {graph.lastPowerProduced} {graph:getSatisfaction()} `
						.. table.concat(shown, " ")
				)
			end)
			return out
		end
		local expected, actual = lines(false), lines(true)
		local kinds: { [string]: boolean } = {}
		for i, line in expected do
			-- a server's graph hears of a change only from the update after it, a tick later
			if i > 2 and not CHANGES[i] and not CHANGES[i - 1] then
				assert.equal(actual[i], line)
			end
			kinds[(string.gsub(string.match(line, ": ([%d%.e%-]+)") :: string, " ", ""))] = true
		end
		local count = 0
		for _ in kinds do
			count += 1
		end
		assert.truthy(count >= 7, `each of them changed what the graph needs: {count}`)
	end,

	["one that stands still isn't asked again, and has its status once it is live"] = function()
		local asked, kept = 0, 0
		play(true, 200, function(frame, at)
			local far = at(155, 25)
			if frame == 50 then
				assert.truthy(Idle.stands(far), "it stands still")
				local update = far.updateConsumption
				far.updateConsumption = function(self: any)
					asked += 1
					update(self)
				end
				far.power.status = 0.123
			elseif frame == 100 then
				-- another one that needs more is no reason either
				at(140, 25):applyBoost(2, 1000)
			elseif frame == 150 then
				assert.equal(asked, 0)
				assert.equal(far.power.status, 0.123, "nobody tells it")
				kept = far.power.graph.coverage
				assert.truthy(kept > 0 and kept < 1, `there is too little: {kept}`)
				Idle.raise(Groups.build.idle, far)
				assert.equal(far.power.status, kept, "it knows before its first update")
			end
		end, function() end)
		assert.truthy(kept > 0)
	end,

	["one whose graph went into another isn't told of the old one's power"] = function()
		play(true, 60, function(frame, at)
			if frame == 60 then
				local far = at(155, 30)
				local old = far.power.graph
				assert.equal(old.coverage, 0)
				assert.truthy(old.apart[1], "it stands still")
				at(155, 20):configured(nil, far:pos())
				assert.truthy(far.power.graph ~= old)
				far.power.status = 0.123
				Idle.raise(Groups.build.idle, far)
				assert.equal(far.power.status, 0.123)
			end
		end, function() end)
	end,

	["one in the view that takes the place of one that stood still is told of its power"] = function()
		play(true, 61, function(frame, at)
			local near, far = at(80, 25), at(155, 25)
			local consumers = near.power.graph.consumers
			local items = consumers.items
			if frame == 1 then
				local last, was = consumers.size, table.find(items, near) :: number
				items[was], items[last] = items[last], near
			elseif frame == 60 then
				assert.equal(items[consumers.size], near)
				assert.truthy(near.power.graph.apart[table.find(items, far) :: number], "it stands still")
				near.power.graph:removeList(far)
				near.power.status = 0.123
			elseif frame == 61 then
				assert.equal(near.power.status, near.power.graph.coverage)
				assert.truthy(near.power.status ~= 0.123)
			end
		end, function() end)
	end,

	["what stood still has its status when all are live again"] = function()
		play(true, 80, function(frame, at)
			if frame == 60 then
				local far = at(155, 25)
				far.power.status = 0.123
				Horizon.none()
				assert.equal(far.power.status, far.power.graph.coverage)
				assert.truthy(far.power.status ~= 0.123)
			end
		end, function() end)
	end,
}
