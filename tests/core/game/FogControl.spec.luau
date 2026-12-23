--!strict
-- Rodustry: original file (GPL-3.0).
-- FogControl (src/core/game/FogControl.luau) against Java's: game-fog.json, by tools/extract/VectorsGameWorld.java, has
-- what each team has discovered and sees on small worlds, as they load and after each of a run of operations.
local assert = require("../../assert")
local base64 = require("../../base64")
local calls = require("../../calls")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local Bits = require("../../../src/core/arc/struct/Bits")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream") :: any
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream") :: any
local DataInputStream = require("../../../src/core/java/DataInputStream") :: any
local DataOutputStream = require("../../../src/core/java/DataOutputStream") :: any
local EventType = require("../../../src/core/game/EventType") :: any
local Events = require("../../../src/core/arc/Events")
local FogControl = require("../../../src/core/game/FogControl") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/game-fog.json"))

-- VectorsGameWorld.runs.
local function runs(bits: any, length: number): { number }
	local out, on, run = {}, false, 0
	for i = 0, length - 1 do
		if bits:get(i) ~= on then
			table.insert(out, run)
			on = not on
			run = 0
		end
		run += 1
	end
	table.insert(out, run)
	return out
end

local function check(fog: any, want: any, where: string)
	local length = Vars.world:width() * Vars.world:height()
	local teams = {}
	for i = 0, 255 do
		local data = fog:data(Team.get(i))
		if data ~= nil then
			table.insert(teams, i)
		end
	end
	local wanted = {}
	for _, t in want.teams do
		table.insert(wanted, t.team)
	end
	assert.equal(teams, wanted, `{where}: teams with fog`)
	for _, t in want.teams do
		local data = fog:data(Team.get(t.team))
		local name = `{where}, team {t.team}`
		assert.equal(runs(data.staticData, length), t.static, `{name}: discovered`)
		assert.equal(runs(data.read, length), t.read, `{name}: seen`)
		assert.equal(runs(data.write, length), t.write, `{name}: the other buffer`)
		assert.equal(data.dynamicUpdated, t.due, `{name}: due`)
		assert.truthy(fog:getDiscovered(Team.get(t.team)) == data.staticData)
	end
	for i, ask in want.asks do
		local team = if ask[1] == -1 then nil else Team.get(ask[1])
		assert.equal({
			fog:isDiscovered(team, ask[2], ask[3]),
			fog:isVisibleTile(team, ask[2], ask[3]),
			fog:isVisible(team, calls.float(ask[4]), calls.float(ask[5])),
		}, { ask[6], ask[7], ask[8] }, `{where}, question {i}`)
	end
	assert.equal(fog.staticEvents.size, want.events, `{where}: events waiting`)
end

local function groupBuildings()
	Groups.build = Seq.new()
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile:isCenter() then
			local class = getmetatable(tile.build)
			class.checkAllowUpdate = function() end
			class.fogRadius = function(self: any): number
				return self.block.fogRadius
			end
			Groups.build:add(tile.build)
		end
	end
end

local Unit = {}
Unit.__index = Unit
function Unit.tileX(self: any): number
	return World.toTile(self.x)
end
function Unit.tileY(self: any): number
	return World.toTile(self.y)
end

-- Makes the world and its fog, and loads it. Groups.build is put back by the caller.
local function load(w: any): any
	pathworlds.load(w)
	local rules = Vars.state.rules
	rules.fog, rules.staticFog, rules.pvp = w.rules[1], w.rules[2], w.rules[3]
	Vars.headless = true
	Vars.fogControl = FogControl.new()
	groupBuildings()
	pathworlds.loaded()
	return Vars.fogControl
end

local function withGroups(fn: () -> ()): () -> ()
	return function()
		local build = Groups.build
		local ok, err = pcall(fn)
		Groups.build = build
		if not ok then
			error(err, 0)
		end
	end
end

return pathworlds.tests({
	["an event packs into a long as Java's does"] = function()
		local FogEvent = FogControl.FogEvent
		for i, case in vectors.events do
			local hi, lo = FogEvent.get(case[1], case[2], case[3], case[4])
			local got =
				{ hi, lo, FogEvent.x(hi, lo), FogEvent.y(hi, lo), FogEvent.radius(hi, lo), FogEvent.team(hi, lo) }
			assert.equal(got, { table.unpack(case, 5) }, tostring(i))
		end
	end,

	["teams discover and see what Java's do, after every operation"] = withGroups(function()
		for c, w in vectors.worlds do
			local fog = load(w)
			check(fog, w.steps[1].after, `world {c}, loaded`)
			local units: { any } = {}
			for i = 2, #w.steps do
				local step = w.steps[i]
				local op, where = step.op, `world {c}, step {i} ({step.op[1]})`
				if op[1] == "unit" then
					local unit = setmetatable(
						{ x = op[4] * 8, y = op[5] * 8, team = Team.get(op[3]), lastFogPos = 0 },
						Unit
					) :: any
					unit.type = Vars.content:unit(op[2])
					assert.equal(unit.type.fogRadius, calls.float(op[6]), `{where}: its radius`)
					table.insert(units, unit)
				elseif op[1] == "move" then
					units[op[2] + 1].x, units[op[2] + 1].y = op[3] * 8, op[4] * 8
				elseif op[1] == "kill" then
					Events.fire(EventType.UnitDestroyEvent.new(table.remove(units, op[2] + 1)))
				elseif op[1] == "force" then
					local build = Vars.world:build(op[2], op[3])
					fog:forceUpdate(build.team, build)
				elseif op[1] ~= "nothing" then
					pathworlds.apply(op)
				end
				groupBuildings()

				Vars.state.teams.present:clear()
				for _, present in step.present do
					local data = Team.get(present[1]):data()
					data.units:clear()
					for _, at in present[2] do
						data.units:add(units[at + 1])
					end
					Vars.state.teams.present:add(data)
				end
				for team = 0, 255 do
					local data = fog:data(Team.get(team))
					if data ~= nil then
						data.lastDynamicMs = if step.due then -math.huge else math.huge
					end
				end
				fog:update()
				check(fog, step.after, where)
			end

			local bytes = ByteArrayOutputStream.new()
			fog:write(DataOutputStream.new(bytes))
			local should = fog:shouldWrite()
			fog:resetFog()
			assert.equal({ should, fog:shouldWrite() }, w.should, `world {c}: whether it's saved`)
			local want = base64(w.bytes)
			assert.equal(buffer.tostring(bytes:toByteArray()), buffer.tostring(want), `world {c}: its bytes`)
			fog:read(DataInputStream.new(ByteArrayInputStream.new(want)), buffer.len(want))
			check(fog, w.back, `world {c}, read back`)
		end
	end),

	["a circle is Java's, over a world's edges too"] = function()
		local fog = FogControl.new()
		for i, case in vectors.circles do
			-- A chunk without teams, which sets the world's size.
			local bytes = ByteArrayOutputStream.new()
			local out = DataOutputStream.new(bytes)
			out:writeByte(0)
			out:writeShort(case[1])
			out:writeShort(case[2])
			fog:read(DataInputStream.new(ByteArrayInputStream.new(bytes:toByteArray())))
			local bits = Bits.new(case[1] * case[2])
			FogControl.circle(bits, case[3], case[4], case[5])
			assert.equal(runs(bits, case[1] * case[2]), case[6], tostring(i))
		end
	end,
})
