--!strict
-- Rodustry: original file (GPL-3.0).
-- A late client's long frames (src/view/LongFrames): the player's own unit goes where it does in short ones, shoots as often and does once
-- what a key is pressed for, and belts pass on as much. On the ground it goes along a wall and around its corner as in short ones, and never
-- into it.
local Core: any = require("../../src/core/arc/Core")
local FarUnits = require("../../src/view/FarUnits")
local Groups: any = require("../../src/core/gen/Groups")
local LongFrames = require("../../src/view/LongFrames")
local Player: any = require("../../src/core/entities/Player")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local Vec2: any = require("../../src/core/arc/math/geom/Vec2")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

type Way = { x: number, y: number, rotation: number, walk: number, shots: number, moves: number, taps: number }

-- A wall that stops whoever walks, on legs too, which go over walls: a floor that is solid, across the way.
local WALL = { x1 = 40, y1 = 10, x2 = 48, y2 = 24 }

local function wall()
	local space = Vars.content:block("space")
	for x = WALL.x1, WALL.x2 do
		for y = WALL.y1, WALL.y2 do
			local tile = Vars.world:tile(x, y)
			tile:setAir()
			tile:setFloor(space)
		end
	end
end

-- The player's unit for so many ticks in frames of so many, steered to the right and up while it shoots ahead. change: before each frame.
-- seen: after each, with whether there is a wall in its way.
local function steered(
	name: string,
	ticks: number,
	delta: number,
	change: ((unit: any, tick: number) -> ())?,
	seen: ((unit: any, tick: number) -> ())?
): Way
	local busy = busyworld.new(0, 900, 400)
	local net = Vars.net
	local clientOf, before, internal, global =
		rawget(net, "client"), Time.delta, Time.getInternalTime(), Time.globalTime
	local out: Way = { x = 0, y = 0, rotation = 0, walk = 0, shots = 0, moves = 0, taps = 0 }
	local ok, why = pcall(function()
		busyworld.look(300, 160, 3)
		if seen ~= nil then
			wall()
		end
		local unit = Vars.content:unit(name):spawn(Team.sharded, 260, 130)
		local player = Player.create()
		player.team = Team.sharded
		Vars.player = player
		player:add()
		player:setUnit(unit)
		player.shooting = true
		-- What it hears of a unit that is gone.
		Vars.netClient = { addRemovedEntity = function() end }
		function net.client(): boolean
			return true
		end
		Core.input = {
			keyTap = function(): boolean
				return true
			end,
		}
		local weapons = unit.type.weapons
		for i = 0, weapons.size - 1 do
			local weapon = weapons:get(i)
			local shoot = weapon.shootUnit
			weapon.shootUnit = function(...: any)
				out.shots += 1
				shoot(...)
			end
		end
		Vars.control.input = {
			updateMovement = LongFrames.moves(function(_: any, own: any)
				out.moves += 1
				if Core.input:keyTap() then
					out.taps += 1
				end
				own:movePref(Vec2.new(own.type.speed, own.type.speed / 2))
				own:lookAt(30)
				own:aim(own.x + 90, own.y + 50, true)
				own:controlWeapons(true, true)
			end),
		}
		Time.delta = delta
		Vars.control.input:updateMovement(unit)
		for tick = delta, ticks, delta do
			Time.globalTime = global + tick
			Time.update()
			if change ~= nil then
				change(unit, tick)
			end
			Groups.unit:updatePhysics()
			player:set(unit)
			FarUnits.update(false)
			assert.equal(Time.delta, delta)
			if unit:isAdded() then
				Vars.control.input:updateMovement(unit)
			end
			assert.equal(Time.delta, delta)
			if seen ~= nil then
				seen(unit, tick)
			end
		end
		out.x, out.y, out.rotation, out.walk = unit.x, unit.y, unit.rotation, unit.walkTime or 0
		for i = 0, weapons.size - 1 do
			weapons:get(i).shootUnit = nil
		end
	end)
	net.client, Time.delta, Time.globalTime = clientOf, before, global
	Time.setInternalTime(internal)
	busy.close()
	if not ok then
		error(why, 0)
	end
	return out
end

local function walk(...: any): Way
	local arguments, out = table.pack(...), nil :: any
	keep({ Core, Vars, Time }, {
		play = function()
			out = (steered :: any)(table.unpack(arguments, 1, arguments.n))
		end,
	}).play()
	return out
end

return keep({ Core, Vars, Time }, {
	["a frame's parts are no longer than an upstream client's frame, and add up to it"] = function()
		assert.equal(LongFrames.PART, Vars.maxDeltaClient)
		for _, delta in { 0.5, 4, 4.01, 7, 8, 12.3, 16 } do
			local count, part = LongFrames.parts(delta)
			assert.near(count * part, delta, 1e-9)
			assert.truthy(part <= LongFrames.PART + 1e-5, `{part}`)
			assert.equal(count == 1, delta <= 4)
		end
	end,

	["the player's unit goes, turns, walks and shoots in long frames as in short ones"] = function()
		for _, name in { "alpha", "dagger", "nova", "flare", "atrax" } do
			local want = walk(name, 240, 4)
			assert.truthy(want.x > 300 and want.shots >= 3, `{name}: at {want.x}, with {want.shots} shots`)
			for _, delta in { 8, 12, 16 } do
				local got = walk(name, 240, delta)
				assert.equal({ got.shots, got.moves }, { want.shots, want.moves }, `{name} at {delta}`)
				assert.near(got.x, want.x, 1e-3, `{name} at {delta}`)
				assert.near(got.y, want.y, 1e-3, `{name} at {delta}`)
				assert.near(got.rotation, want.rotation, 1e-3, `{name} at {delta}`)
				-- Its legs go by what it went until this frame.
				assert.near(got.walk, want.walk, delta / 2, `{name} at {delta}`)
				-- Once in a frame.
				assert.equal(got.taps, 1 + 240 / delta)
			end
		end
	end,

	["a mech and one on legs go along a wall and around its corner in long frames as in short ones"] = function()
		for _, name in { "dagger", "nova", "fortress", "atrax" } do
			-- Where it was after each 16 ticks, in frames of 4.
			local places: { [number]: { x: number, y: number } } = {}
			local along, around = 0, false
			local left, top = WALL.x1 * 8 - 4, WALL.y2 * 8 + 4
			walk(name, 640, 4, nil, function(unit: any, tick: number)
				if tick % 16 == 0 then
					places[tick] = { x = unit.x, y = unit.y }
				end
				local last = places[tick - 16]
				-- Held by the wall's left side, on its way up.
				if tick % 16 == 0 and last ~= nil and unit.y > last.y + 1 and unit.y < top then
					along += if unit.x > left - 16 and unit.x < left and math.abs(unit.x - last.x) < 0.01 then 1 else 0
				end
				around = around or (along > 0 and unit.y > top and unit.x > left + 16)
			end)
			-- It did meet the wall, went up along it and past its corner.
			assert.truthy(along >= 3, `{name} went along the wall for {along} times 16 ticks`)
			assert.truthy(around, `{name} went around the corner`)
			for _, delta in { 8, 16 } do
				walk(name, 640, delta, nil, function(unit: any, tick: number)
					assert.equal(
						unit:solidity()(unit:tileX(), unit:tileY()),
						false,
						`{name} at {delta} is in the wall after {tick} ticks`
					)
					if tick % 16 == 0 then
						local want = places[tick]
						assert.near(unit.x, want.x, 1e-3, `{name} at {delta} after {tick} ticks`)
						assert.near(unit.y, want.y, 1e-3, `{name} at {delta} after {tick} ticks`)
					end
				end)
			end
		end
	end,

	["it stops with a unit that dies or is left in the middle of a frame"] = function()
		local died = walk("dagger", 48, 16, function(unit: any, tick: number)
			if tick == 32 then
				local update, count = unit.update, 0
				unit.update = function(self: any)
					count += 1
					update(self)
					if count == 2 then
						self:remove()
					end
				end
			end
		end)
		-- One before the first frame, four in it, one in the second, and none after that.
		assert.equal(died.moves, 6)
	end,
})
