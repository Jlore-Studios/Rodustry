--!strict
-- Rodustry: original file (GPL-3.0).
-- AvoidanceProcess (src/core/async/AvoidanceProcess.luau) against Java's (data/upstream/vectors/entity-async.json):
-- the tiles an AI team's ground units mark, frame by frame, with its two buffers. Then AsyncCore, which runs it.

local assert = require("../../assert")
local keep = require("../../keep")
local entities = require("../../entities")
local AsyncCore = require("../../../src/core/async/AsyncCore")
local AsyncProcess = require("../../../src/core/async/AsyncProcess")
local AvoidanceProcess = require("../../../src/core/async/AvoidanceProcess")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local function unit(id: number, hitSize: number, x: number, y: number, layer: number): any
	return {
		id = id,
		hitSize = hitSize,
		tileX = function()
			return World.toTile(x)
		end,
		tileY = function()
			return World.toTile(y)
		end,
		collisionLayer = function()
			return layer
		end,
	}
end

-- Runs with a fresh state whose AI team is present, in a 30 by 20 world.
local function withTeam(run: (any) -> ())
	local before = Vars.state
	local state = GameState.new()
	Vars.state = state
	local ok, err = pcall(function()
		state.rules.waves = true
		local data = state.teams:get(state.rules.waveTeam)
		state.teams.present:add(data)
		entities.withWorld(30, 20, {}, function()
			run(data)
		end)
	end)
	Vars.state = before
	if not ok then
		error(err, 0)
	end
end

return keep({}, {
	["marks the tiles Java marks"] = function()
		withTeam(function(data: any)
			local avoidance = AvoidanceProcess.new()
			avoidance:init()
			for frame, row in entities.vectors("async").avoidance do
				data.units:clear()
				for _, made in row[1] do
					local hitSize, x, y = entities.floats({ table.unpack(made, 2, 4) })
					data.units:add(unit(made[1], hitSize, x, y, made[5]))
				end
				local ran = avoidance:shouldProcess()
				avoidance:begin()
				if ran then
					avoidance:process()
				end
				local marks = avoidance:getAvoidance()
				assert.equal(marks ~= nil, row[2] == 1, `frame {frame}`)
				local marked = {}
				if marks ~= nil then
					for i = 0, buffer.len(marks) / 4 - 1 do
						local mark = buffer.readi32(marks, i * 4)
						if mark ~= 0 then
							table.insert(marked, i)
							table.insert(marked, mark)
						end
					end
				end
				assert.equal(marked, row[3], `frame {frame}: marks`)
			end
			avoidance:reset()
			assert.equal({ avoidance:shouldProcess(), avoidance.requests.size }, { false, 0 } :: { any })
		end)
	end,

	["a team without an AI, or with RTS AI, marks nothing"] = function()
		withTeam(function(data: any)
			data.units:add(unit(7, 8, 40, 40, 0))
			local avoidance = AvoidanceProcess.new()
			avoidance:init()
			avoidance:getAvoidance()
			local function requests(): number
				avoidance:begin()
				return avoidance.requests.size
			end
			assert.equal(requests(), 3)
			data.team:rules().rtsAi = true
			assert.equal(requests(), 0)
			data.team:rules().rtsAi = false
			Vars.state.rules.waves = false
			assert.equal(requests(), 0)
		end)
	end,

	["AsyncCore runs its processes while the game plays, and follows the world"] = function()
		local before = { Vars.unitPhysics, Vars.avoidance }
		local calls: { string } = {}
		local function process(name: string, should: boolean): any
			local p: any = {}
			for method, default in AsyncProcess :: any do
				p[method] = function(self: any)
					table.insert(calls, `{name}.{method}`)
					return default(self)
				end
			end
			function p.shouldProcess(_self: any): boolean
				return should
			end
			return p
		end
		withTeam(function()
			local core = AsyncCore.new()
			assert.truthy(core.processes:get(0) == Vars.unitPhysics and core.processes:get(1) == Vars.avoidance)
			core.processes = Seq.with(process("a", true), process("b", false), process("c", true))
			core:begin()
			core:end_()
			assert.equal(calls, {}, "nothing runs outside a game")
			Vars.state:set(GameState.State.playing)
			core:begin()
			core:end_()
			assert.equal(
				calls,
				{ "a.begin", "b.begin", "c.begin", "a.process", "c.process", "a.end_", "b.end_", "c.end_" }
			)
			table.clear(calls)
			Events.fire(EventType.WorldLoadEvent.new())
			Events.fire(EventType.ResetEvent.new())
			assert.equal(calls, { "a.init", "b.init", "c.init", "a.reset", "b.reset", "c.reset" })
			assert.equal(AsyncProcess.shouldProcess(nil), true)
			core.processes = Seq.new()
		end)
		Vars.unitPhysics, Vars.avoidance = before[1], before[2]
	end,
})
