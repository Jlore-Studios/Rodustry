--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/UnitGroup.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the formation is done when calculateFormation returns; floats rounded per step.

-- Units commanded together, and the places they keep around their destination: where they stand now, squeezed together.
--
-- The translation:
-- - Java works the formation out on Vars.mainExecutor. Here Core.executor, which is the same, runs a task where it is
--   submitted, and an error in it is raised.
-- - A float[] of positions is a Luau array from 1: the unit at index has its x at index * 2 + 1.
-- - updateRaycast's private overload, with a vector to work in, is the local updateRaycastWith.
local Color = require("../arc/graphics/Color")
local ControlPathfinder = require("./ControlPathfinder")
local Core = require("../arc/Core")
local Fx = require("../content/Fx")
local IntQuadTree = require("../arc/math/geom/IntQuadTree")
local IntSeq = require("../arc/struct/IntSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local PhysicsProcess = require("../async/PhysicsProcess")
local Point2 = require("../arc/math/geom/Point2")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32
local tilesize = 8

local UnitGroup = {}
UnitGroup.__index = UnitGroup

type Fields = {
	units: Seq.Seq,
	collisionLayer: number,
	positions: { number }?,
	originalPositions: { number }?,
	valid: boolean,
}

export type UnitGroup = typeof(setmetatable({} :: Fields, UnitGroup))

-- Vars, on first use: requiring it at load would run before the game state exists.
local Vars_: any = nil
local function vars(): any
	if Vars_ == nil then
		Vars_ = (require :: any)("../Vars")
	end
	return Vars_
end

function UnitGroup.new(): UnitGroup
	return setmetatable(
		{
			units = Seq.new(),
			collisionLayer = 0,
			positions = nil,
			originalPositions = nil,
			valid = false,
		} :: Fields,
		UnitGroup
	)
end

local function updateRaycastWith(self: UnitGroup, index: number, dest: Vec2.Vec2, v1: Vec2.Vec2)
	local positions, originalPositions = self.positions, self.originalPositions
	if self.collisionLayer ~= PhysicsProcess.layerFlying and originalPositions ~= nil and positions ~= nil then
		-- coordinates in world space
		local x = f32(originalPositions[index * 2 + 1] + dest.x)
		local y = f32(originalPositions[index * 2 + 2] + dest.y)

		local unit = self.units:get(index)
		local toTile = vars().world.toTile

		local cost = unit.type.pathCost
		local res =
			ControlPathfinder.raycastFastAvoid(unit.team.id, cost, toTile(dest.x), toTile(dest.y), toTile(x), toTile(y))

		-- collision found, make the destination the point right before the collision
		if res ~= 0 then
			v1:set(f32(Point2.x(res) * tilesize - dest.x), f32(Point2.y(res) * tilesize - dest.y))
			v1:setLength(Num.max(f32(f32(v1:len() - tilesize) - 4), 0))
			positions[index * 2 + 1] = v1.x
			positions[index * 2 + 2] = v1.y
		end

		if ControlPathfinder.showDebug then
			Fx.debugLine:at(unit.x, unit.y, 0, Color.green, { Vec2.new(dest.x, dest.y), Vec2.new(x, y) })
		end
	end
end

function UnitGroup.calculateFormation(self: UnitGroup, dest: Vec2.Vec2, collisionLayer: number)
	self.collisionLayer = collisionLayer

	local units = self.units
	local cx, cy = 0, 0
	for _, unit in units do
		cx = f32(cx + unit.x)
		cy = f32(cy + unit.y)
	end
	cx = f32(cx / units.size)
	cy = f32(cy / units.size)
	local positions: { number } = table.create(units.size * 2, 0)
	self.positions = positions

	-- all positions are relative to the center
	for i = 0, units.size - 1 do
		local unit = units:get(i)
		positions[i * 2 + 1] = f32(unit.x - cx)
		positions[i * 2 + 2] = f32(unit.y - cy)
		unit:command().groupIndex = i
	end

	-- run on new thread to prevent stutter
	Core.executor
		:submit(function()
			-- unused space between circles that needs to be reached for compression to end
			local maxSpaceUsage = f32(0.7)
			local compress = true

			local compressionIterations = 0
			local physicsIterations = 0
			local totalIterations = 0
			local maxPhysicsIterations = math.min(1 + Num.toInt(units.size ^ 0.65 / 10), 6)

			local world = vars().world
			local tree = IntQuadTree.new(Rect.new(0, 0, world:unitWidth(), world:unitHeight()), function(index, hitbox)
				hitbox:setCentered(positions[index * 2 + 1], positions[index * 2 + 2], units:get(index).hitSize)
			end)
			local tmpseq = IntSeq.new()
			local v1 = Vec2.new()
			local v2 = Vec2.new()

			-- this algorithm basically squeezes all the circle colliders together, then proceeds to simulate physics to
			-- push them apart across several iterations.
			-- it's rather slow, but shouldn't be too much of an issue when run in a different thread
			while totalIterations < 40 and physicsIterations < maxPhysicsIterations do
				totalIterations += 1
				local spaceUsed = 0

				if compress then
					compressionIterations += 1

					local maxDst, totalArea = 1, 0
					for a = 0, units.size - 1 do
						v1:set(positions[a * 2 + 1], positions[a * 2 + 2]):lerp(v2:set(0, 0), f32(0.3))
						positions[a * 2 + 1] = v1.x
						positions[a * 2 + 2] = v1.y

						local rad = f32(units:get(a).hitSize * vars().unitCollisionRadiusScale)

						maxDst = Num.max(maxDst, f32(v1:dst(0, 0) + rad))
						totalArea = f32(totalArea + f32(f32(Mathf.PI * rad) * rad))
					end

					-- total area of bounding circle
					local boundingArea = f32(f32(Mathf.PI * maxDst) * maxDst)
					spaceUsed = f32(totalArea / boundingArea)

					-- ex: 60% (0.6) of the total area is used, this will not be enough to satisfy a maxSpaceUsage of
					-- 70% (0.7)
					compress = spaceUsed <= maxSpaceUsage and compressionIterations < 20
				end

				-- uncompress units
				if not compress or spaceUsed > 0.5 then
					physicsIterations += 1

					tree:clear()

					for a = 0, units.size - 1 do
						tree:insert(a)
					end

					for a = 0, units.size - 1 do
						local unit = units:get(a)
						local x, y = positions[a * 2 + 1], positions[a * 2 + 2]
						local radius = f32(unit.hitSize / 2)

						tmpseq:clear()
						tree:intersect(f32(x - radius), f32(y - radius), f32(radius * 2), f32(radius * 2), tmpseq)
						for res = 0, tmpseq.size - 1 do
							local b = tmpseq.items[res + 1]

							-- simulate collision physics
							if a ~= b then
								local ox, oy = positions[b * 2 + 1], positions[b * 2 + 2]
								local other = units:get(b)

								local rs = f32(f32(radius + f32(other.hitSize / 2)) * f32(1.2))
								local dst = Mathf.dst(x, y, ox, oy)

								if dst < rs then
									v2:set(f32(x - ox), f32(y - oy)):setLength(f32(rs - dst))
									local mass1, mass2 = unit.hitSize, other.hitSize
									local ms = f32(mass1 + mass2)
									local m1, m2 = f32(mass2 / ms), f32(mass1 / ms)

									-- upstream also multiplies each by a scale of 1
									positions[a * 2 + 1] = f32(positions[a * 2 + 1] + f32(v2.x * m1))
									positions[a * 2 + 2] = f32(positions[a * 2 + 2] + f32(v2.y * m1))

									positions[b * 2 + 1] = f32(positions[b * 2 + 1] - f32(v2.x * m2))
									positions[b * 2 + 2] = f32(positions[b * 2 + 2] - f32(v2.y * m2))
								end
							end
						end
					end
				end
			end

			self.originalPositions = table.clone(positions)

			-- raycast from the destination to the offset to make sure it's reachable
			for a = 0, units.size - 1 do
				updateRaycastWith(self, a, dest, v1)
			end

			self.valid = true

			if ControlPathfinder.showDebug then
				for i = 0, units.size - 1 do
					local x, y = positions[i * 2 + 1], positions[i * 2 + 2]

					Fx.placeBlock:at(f32(x + dest.x), f32(y + dest.y), 1, Color.green)
				end
			end
			return nil
		end)
		:get()
end

function UnitGroup.updateRaycast(self: UnitGroup, index: number, dest: Vec2.Vec2)
	updateRaycastWith(self, index, dest, Vec2.new())
end

return UnitGroup
