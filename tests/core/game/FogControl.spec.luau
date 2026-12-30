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
local Rand: any = require("../../../src/core/arc/math/Rand")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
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

local Unit = {}
Unit.__index = Unit
function Unit.tileX(self: any): number
	return World.toTile(self.x)
end
function Unit.tileY(self: any): number
	return World.toTile(self.y)
end

-- Makes the world and its fog, and loads it. A caller that replaces Groups.build runs in withGroups.
local function load(w: any, before: (() -> ())?): any
	pathworlds.load(w)
	local rules = Vars.state.rules
	rules.fog, rules.staticFog, rules.pvp = w.rules[1], w.rules[2], w.rules[3]
	Vars.headless = true
	Vars.fogControl = FogControl.new()
	if before ~= nil then
		before()
	end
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
				Vars.state.rules.fog, Vars.state.rules.staticFog = step.rules[1], step.rules[2]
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
				fog:run()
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

	["a client's fog reaches its renderer, and its buildings are looked at in turn"] = withGroups(function()
		local handled, looked = {}, {}
		local function view()
			Vars.headless = false
			Vars.player = {
				team = Team.sharded,
			}
			Vars.renderer = {
				fog = {
					handleEvent = function(_self: any, hi: number, lo: number)
						table.insert(handled, { FogControl.FogEvent.x(hi, lo), FogControl.FogEvent.y(hi, lo) })
					end,
				},
				blocks = { recacheBuilding = function() end },
			}
		end
		local fog = load(vectors.worlds[5], view)
		assert.equal(handled, {}, "a world's first fog isn't an event")
		local size = Groups.build:size()
		-- The real group, but for what the fog asks of it.
		local all = Groups.build
		local builds = setmetatable({}, { __index = all }) :: any
		function builds.size(_self: any): number
			return size
		end
		function builds.index(_self: any, i: number): any
			return {
				updateFogVisibility = function()
					table.insert(looked, i)
				end,
			}
		end
		Groups.build = builds
		-- A fifth of them each frame, and on from there in the next.
		local each = math.max(1, size // 5)
		for frame = 1, 7 do
			fog:update()
			assert.equal(#looked, frame * each)
		end
		for n, i in looked do
			assert.equal(i, (n - 1) % size, tostring(n))
		end
		size = 3
		table.clear(looked)
		fog.lastEntityUpdateIndex = 2
		fog:update()
		fog:update()
		assert.equal(looked, { 2, 0 })
		size = 1
		fog:update()
		assert.equal(looked, { 2, 0, 0 }, "a world of one building")
		size = 0
		fog:update()
		assert.equal(#looked, 3, "and of none")
		assert.equal(handled, {})

		-- Its own team's events, and no other's.
		local duo = Vars.world:build(20, 12)
		fog:forceUpdate(duo.team, duo)
		assert.equal(handled, { { 20, 12 } })
		local lancer = Vars.world:build(40, 30)
		fog:forceUpdate(lancer.team, lancer)
		assert.equal(#handled, 1)
		-- Nor for a team without fog, beside one that has it.
		local waiting = fog.staticEvents.size
		fog:forceUpdate(Team.get(254), duo)
		assert.equal(fog.staticEvents.size, waiting)
		pathworlds.apply({ "block", "duo", 22, 12, 1 } :: { any })
		assert.equal(handled[2], { 22, 12 })

		size = 0
		-- A unit's, when it comes to another tile.
		local unit = setmetatable({ x = 80, y = 64, team = Team.sharded, lastFogPos = 0 }, Unit) :: any
		local unitType = { fogRadius = 3 }
		unit.type = unitType
		local data = Team.sharded:data()
		data.units:clear()
		data.units:add(unit)
		Vars.state.teams.present:add(data)
		fog:update()
		fog:update()
		assert.equal(#handled, 3)
		assert.equal(handled[3], { 10, 8 })
		assert.equal(unit.lastFogPos, 10 + 8 * Vars.world:width())
		-- One that sees nothing has no fog, and one that sees one tile has.
		unit.x, unitType.fogRadius = 160, 0
		fog:update()
		assert.equal(#handled, 3)
		unitType.fogRadius = 1
		fog:update()
		assert.equal(handled[4], { 20, 8 })

		-- Static fog that starts later is news to the renderer, and nothing is when fog is off.
		Groups.build = setmetatable({
			size = function(): number
				return 0
			end,
		}, {
			__iter = function(): any
				return next, all.array.items
			end,
		})
		fog.loadedStatic = false
		table.clear(handled)
		fog:update()
		assert.truthy(#handled > 3, "every building of its team's")
		table.clear(handled)
		Vars.state.rules.fog = false
		fog:forceUpdate(duo.team, duo)
		assert.equal(handled, {})
	end),

	["an event of no radius draws nothing, and one of 1 sees 2 tiles"] = withGroups(function()
		local fog = load(vectors.worlds[2])
		local mine = fog:data(Team.sharded)
		mine.read:clear()
		mine.write:clear()
		fog.dynamicEvents:add(FogControl.FogEvent.get(30, 0, 0, Team.sharded.id))
		fog:updateDynamic(Bits.new(256))
		assert.equal(mine.read:isEmpty(), true)
		fog.dynamicEvents:add(FogControl.FogEvent.get(30, 0, 1, Team.sharded.id))
		fog:updateDynamic(Bits.new(256))
		assert.equal(fog:isVisibleTile(Team.sharded, 32, 0), true)
		assert.equal(fog:isVisibleTile(Team.sharded, 33, 0), false)
		-- Past the edge is the edge.
		mine.read:clear()
		mine.read:set(32)
		assert.equal(fog:isVisibleTile(Team.sharded, 32, -5), true)
		assert.equal(fog:isVisibleTile(Team.sharded, 32, 1), false)
	end),

	["a team is redrawn once 40 ms have passed"] = withGroups(function()
		local fog = load(vectors.worlds[2])
		Vars.state.teams.present:clear()
		local data = Team.sharded:data()
		Vars.state.teams.present:add(data)
		fog:update()
		local mine = fog:data(Team.sharded)
		assert.equal(mine.dynamicUpdated, false, "its first is always due")
		assert.equal(mine.lastDynamicMs, Time.millis())
		for since, due in { [39] = true, [40] = true, [41] = false } do
			mine.dynamicUpdated = true
			mine.lastDynamicMs = Time.millis() - since
			fog:update()
			assert.equal(mine.dynamicUpdated, due, `{since} ms`)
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

	["a crowd sees what each circle by itself would, and few bits are set for it"] = function()
		local fog, rand = FogControl.new(), Rand.new(9)
		local width, height = 130, 90
		local bytes = ByteArrayOutputStream.new()
		local out = DataOutputStream.new(bytes)
		out:writeByte(0)
		out:writeShort(width)
		out:writeShort(height)
		fog:read(DataInputStream.new(ByteArrayInputStream.new(bytes:toByteArray())))
		local set = Bits.set
		for round = 1, 60 do
			local want = {}
			for id = 1, 2 do
				fog.fogField[id + 1] = FogControl.FogData.new()
				want[id] = Bits.new(width * height)
				-- What was there before is gone.
				fog.fogField[id + 1].write:set(rand:random(0, 100) // 1, width * height)
			end
			-- Close together, or all over the map and its edges.
			local wide = if round % 2 == 0 then 12 else 70
			local widest = if round % 3 == 0 then 4 else 24
			for id = 1, 2 do
				for _ = 1, 60 do
					local x = math.clamp(65 + rand:range(wide) // 1, 0, width - 1)
					local y = math.clamp(45 + rand:range(wide) // 1, 0, height - 1)
					local radius = rand:random(0, widest) // 1
					fog.dynamicEvents:add(FogControl.FogEvent.get(x, y, radius, id))
					if radius > 0 then
						FogControl.circle(want[id], x, y, radius + 1)
					end
				end
			end
			local calls = 0
			function Bits.set(...: any)
				calls += 1
				set(...)
			end
			local ok, fault = pcall(fog.updateDynamic, fog, Bits.new(256))
			Bits.set = set
			assert.truthy(ok, tostring(fault))
			for id = 1, 2 do
				assert.equal(runs(fog.fogField[id + 1].read, width * height), runs(want[id], width * height), `{round}`)
			end
			if wide == 12 and widest == 24 then
				-- One for each row and team, or a few more. Circle by circle it was over 5,000.
				assert.truthy(calls < 2 * height + 40, `{calls} calls`)
			end
		end
	end,
})
