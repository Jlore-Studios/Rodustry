--!strict
-- Rodustry: original file (GPL-3.0).
-- What the port's turrets don't look at though upstream's do, to save time, and that it changes nothing.
-- LiquidTurret.findTarget looks for a fire only in the world and only where one burns, where upstream looks at every tile
-- in range. So it is held here to upstream's own loop, with a fire at each tile near a turret in the middle of a map, at
-- its edges and in its corners, and with several at once.

local assert = require("../../../../../assert")
local entities: any = require("../../../../../entities")
local keep = require("../../../../../keep")
local Fires: any = require("../../../../../../src/core/entities/Fires")
local LiquidTurret: any = require("../../../../../../src/core/world/blocks/defense/turrets/LiquidTurret")
local Num = require("../../../../../../src/core/java/Num")
local Rand = require("../../../../../../src/core/arc/math/Rand")
local Turret: any = require("../../../../../../src/core/world/blocks/defense/turrets/Turret")
local Vars: any = require("../../../../../../src/core/Vars")
local World: any = require("../../../../../../src/core/core/World")

local f32 = Num.f32

local WIDTH, HEIGHT = 17, 13
-- 3 tiles, and a bit: a fire right on the last column or row in range is near enough.
local RANGE = 29

local NONE = "what turrets look for otherwise"

local water = {
	canExtinguish = function(): boolean
		return true
	end,
}

-- As much of a turret as findTarget asks for. It is as far off its tile's middle as a turret of 2 by 2.
local function turret(x: number, y: number): any
	local self: any = { x = x * 8 + 4, y = y * 8 + 4, team = "ours", target = nil }
	self.block = { extinguish = true, range = RANGE }
	self.liquids = {
		current = function(): any
			return water
		end,
	}
	function self.dst2(at: any, fire: any): number
		local dx, dy = f32(at.x - fire.x), f32(at.y - fire.y)
		return f32(f32(dx * dx) + f32(dy * dy))
	end
	-- Turret's own findTarget, when nothing burns
	function self.trackingRange(): number
		return RANGE
	end
	function self.range(): number
		return RANGE
	end
	function self.findEnemy(): any
		return NONE
	end
	function self.canHeal(): boolean
		return false
	end
	return self
end

-- What upstream's loop finds: every tile in range, one after another, and the first of the nearest.
local function upstream(self: any): any
	local tx, ty, tr = World.toTile(self.x), World.toTile(self.y), RANGE // 8
	local result: any, mindst = nil, 0
	for x = -tr, tr do
		for y = -tr, tr do
			local other = Vars.world:tile(x + tx, y + ty)
			local fire = Fires.get(x + tx, y + ty)
			local dst = if fire == nil then 0 else self:dst2(fire)
			if
				other ~= nil
				and fire ~= nil
				and other.build ~= self
				and Fires.has(other.x, other.y)
				and dst <= RANGE * RANGE
				and (result == nil or dst < mindst)
				and (other.build == nil or other:team() == self.team)
			then
				result, mindst = fire, dst
			end
		end
	end
	return if result == nil then NONE else result
end

local function burn(x: number, y: number): any
	local fire: any = { tile = Vars.world:tile(x, y), x = x * 8, y = y * 8 }
	function fire.isAdded(): boolean
		return true
	end
	function fire.fin(): number
		return 0
	end
	Fires.register(fire)
	return fire
end

local AT = { { 8, 6 }, { 0, 0 }, { 16, 12 }, { 0, 12 }, { 16, 0 }, { 1, 6 }, { 15, 6 }, { 8, 1 }, { 8, 11 } }

return keep({ Vars }, {
	["a turret finds a fire wherever upstream's does, up to the edge of its range and of the map"] = function()
		entities.withWorld(WIDTH, HEIGHT, {}, function()
			local found = 0
			for _, at in AT do
				for x = math.max(at[1] - 5, 0), math.min(at[1] + 5, WIDTH - 1) do
					for y = math.max(at[2] - 5, 0), math.min(at[2] + 5, HEIGHT - 1) do
						local fire = burn(x, y)
						local self = turret(at[1], at[2])
						LiquidTurret.LiquidTurretBuild.findTarget(self)
						local want = upstream(self)
						assert.truthy(
							rawequal(self.target, want),
							`a turret at {at[1]}, {at[2]} and a fire at {x}, {y}: found {self.target == fire}`
						)
						found += if want == fire then 1 else 0
						Fires.remove(fire.tile)
					end
				end
			end
			assert.truthy(found > 100, `only {found} of the fires are in range`)
		end)
	end,

	["of several fires it takes the one upstream's does"] = function()
		entities.withWorld(WIDTH, HEIGHT, {}, function()
			local rand: any = Rand.new(5)
			for round = 1, 150 do
				local fires = {}
				for _ = 1, 1 + rand:randomInt(8) do
					table.insert(fires, burn(rand:randomInt(WIDTH - 1), rand:randomInt(HEIGHT - 1)))
				end
				for _, at in AT do
					local self = turret(at[1], at[2])
					LiquidTurret.LiquidTurretBuild.findTarget(self)
					assert.truthy(rawequal(self.target, upstream(self)), `round {round}, at {at[1]}, {at[2]}`)
				end
				for _, fire in fires do
					Fires.remove(fire.tile)
				end
			end
		end)
	end,

	-- Asking an ItemTurret whether it has ammo can put another of its ammos first, so it is asked as often as upstream's.
	["a turret that heals is asked for its ammo though it has no target, and no other is"] = function()
		for _, heals in { true, false } do
			local asked = 0
			local self: any = { x = 0, y = 0, team = "ours", target = nil, block = { targetHealing = heals } }
			self.canHeal = Turret.TurretBuild.canHeal
			function self.hasAmmo(): boolean
				asked += 1
				return false
			end
			function self.controlled(): boolean
				return false
			end
			self.logicControlled = self.controlled
			assert.equal(Turret.TurretBuild.validateTarget(self), false)
			assert.equal(asked, if heals then 1 else 0)
		end
	end,
})
