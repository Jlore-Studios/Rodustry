--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/SectorDamage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the float[][] of damage is one buffer.

-- What an attack does to a sector while no one plays it: buildings go along the path from each spawn to the core, up to
-- a share of their health, and damage spreads from the spawns over the rest.
local Astar = require("../ai/Astar")
local Blocks = require("../content/Blocks")
local CoreBlock = require("../world/blocks/storage/CoreBlock")
local Effect: any = require("../entities/Effect")
local Geometry = require("../arc/math/geom/Geometry")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Queue = require("../arc/struct/Queue")
local Seq = require("../arc/struct/Seq")
local Vars = require("../Vars")

local f32 = Num.f32

local SectorDamage = {}

local rubble = true

local function cost(tile: any): number
	local build = tile.build
	return f32(
		f32(
			(1 + (if tile:block():isStatic() and tile:solid() then 200 else 0))
				+ (if build ~= nil then f32(f32(build.health / (build.block.size * build.block.size)) / 20) else 0)
		) + (if tile:floor().isLiquid then 10 else 0)
	)
end

function SectorDamage.apply(fraction: number)
	local state: any = Vars.state
	local world: any = Vars.world
	local tiles = world.tiles
	local width, height = tiles.width, tiles.height
	local defaultTeam = state.rules.defaultTeam

	local frontier: any = Queue.new()
	local values = buffer.create(width * height * 4)

	--phase one: find all spawnpoints
	for _, tile in tiles do
		if
			(CoreBlock.instanceOf(tile:block()) and tile:team() == state.rules.waveTeam)
			or tile:overlay() == Blocks.spawn
		then
			frontier:add(tile)
			buffer.writef32(values, (tile.x * height + tile.y) * 4, fraction * 24)
		end
	end

	local core = defaultTeam:core()
	if core ~= nil and not frontier:isEmpty() then
		for _, spawner in frontier do
			--find path from spawn to core
			local path = Astar.pathfind(spawner, core.tile, cost, function(t: any): boolean
				return not (t:block():isStatic() and t:solid())
			end)
			local removal: any = Seq.new()

			local radius = 3

			--only penetrate a certain % by health, not by distance
			local totalHealth = if fraction >= 1
				then 1
				else path:sumf(function(t: any): number
					local s = 0
					for dx = -radius, radius do
						for dy = -radius, radius do
							local wx, wy = dx + t.x, dy + t.y
							if wx >= 0 and wy >= 0 and wx < width and wy < height and Mathf.within(dx, dy, radius) then
								local other = world:rawTile(wx, wy)
								local block = other:block()
								if not CoreBlock.instanceOf(block) and other:team() == defaultTeam then
									s = f32(s + f32(other.build.health / (block.size * block.size)))
								end
							end
						end
					end
					return s
				end)
			local targetHealth = f32(totalHealth * fraction)
			local healthCount = 0

			-- Whether the damage is done, as Java's break of the outer loop.
			local function clear(t: any): boolean
				for dx = -radius, radius do
					for dy = -radius, radius do
						local wx, wy = dx + t.x, dy + t.y
						if wx >= 0 and wy >= 0 and wx < width and wy < height and Mathf.within(dx, dy, radius) then
							local other = world:rawTile(wx, wy)
							local build = other.build

							--just remove all the buildings in the way - as long as they're not cores
							if
								build ~= nil
								and other:team() == defaultTeam
								and not CoreBlock.instanceOf(other:block())
							then
								if
									rubble
									and not other:floor().solid
									and not other:floor().isLiquid
									and Mathf.chance(0.4)
								then
									Effect.rubble(build.x, build.y, other:block().size)
								end

								--since the whole block is removed, count the whole health
								healthCount = f32(healthCount + build.health)

								removal:add(build)

								if healthCount >= targetHealth and fraction < f32(0.999) then
									return true
								end
							end
						end
					end
				end
				return false
			end

			local i = 0
			while i < path.size and (healthCount < targetHealth or fraction >= 1) do
				if clear(path:get(i)) then
					break
				end
				i += 1
			end

			for _, r in removal do
				if r.tile.build == r then
					r:addPlan(false)
					r.tile:remove()
				end
			end
		end
	end

	--kill every core if damage is maximum
	if fraction >= 1 then
		for _, c in defaultTeam:cores():copy() do
			c.tile:remove()
		end
	end

	local falloff = f32(fraction / f32(math.max(width, height) * Mathf.sqrt2))
	-- Upstream also counts the frontier's peak, which nothing reads.

	if fraction > f32(0.15) then
		--phase two: propagate the damage
		while not frontier:isEmpty() do
			local tile = frontier:removeFirst()
			local currDamage = f32(buffer.readf32(values, (tile.x * height + tile.y) * 4) - falloff)

			for i = 0, 3 do
				local cx, cy = tile.x + Geometry.d4x(i), tile.y + Geometry.d4y(i)

				--propagate to new tiles
				local at = (cx * height + cy) * 4
				if tiles:inInt(cx, cy) and buffer.readf32(values, at) < currDamage then
					local other = tiles:getn(cx, cy)
					local build = other.build
					local resultDamage = currDamage

					--damage the tile if it's the player team (derelict blocks get ignored)
					if build ~= nil and other:team() == defaultTeam then
						resultDamage = f32(resultDamage - build.health)

						build.health = f32(build.health - currDamage)
						if Vars.indexer ~= nil then
							Vars.indexer:notifyHurt(build)
						end
						--don't kill the core!
						if CoreBlock.instanceOf(other:block()) then
							build.health = math.max(build.health, 1)
						end

						--remove the block when destroyed
						if build.health < 0 then
							--rubble
							if
								rubble
								and not other:floor().solid
								and not other:floor().isLiquid
								and Mathf.chance(0.4)
							then
								Effect.rubble(build.x, build.y, other:block().size)
							end

							build:addPlan(false)
							other:remove()
						else
							Vars.indexer:notifyHealthChanged(build)
						end
					elseif other:solid() and not other:synthetic() then --skip damage propagation through solid blocks
						continue
					end

					if resultDamage > 0 and buffer.readf32(values, at) < resultDamage then
						frontier:addLast(other)
						buffer.writef32(values, at, resultDamage)
					end
				end
			end
		end
	end
end

return SectorDamage
