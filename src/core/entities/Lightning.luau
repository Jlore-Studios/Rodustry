--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Lightning.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: create's overloads by their arguments; floats rounded per step.

-- A branch of lightning: a chain of bullets that jumps from unit to unit, or wanders.
--
-- create is one method for (team, color, damage, x, y, targetAngle, length), the same after a bullet type to create, and
-- (bullet, color, damage, x, y, targetAngle, length). Use Team.derelict to damage everyone.
--
-- The branch's own random source is seeded by a count of the branches so far, as upstream's is, so what a branch does
-- depends on how many the process made before. resetSeed is the port's: whatever replays a world from its start calls it.
local Angles = require("../arc/math/Angles")
local EntityProcess = require("./EntityProcess")
local Fx = require("../content/Fx")
local Geometry = require("../arc/math/geom/Geometry")
local IntSet = require("../arc/struct/IntSet")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rand = require("../arc/math/Rand")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Units = require("./Units")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32

local Lightning = {}

local random = Rand.new()
local rect = Rect.new()
local entities = Seq.new()
local hit = IntSet.new()
local maxChain = 8
local hitRange = 30
local bhit = false
Lightning.lastSeed = 0

-- Vars, World and Bullets need the content, which needs this module's users, so they are required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local worldClassModule: any = nil
local function worldClass(): any
	if worldClassModule == nil then
		worldClassModule = (require :: any)("../core/World")
	end
	return worldClassModule
end

local bulletsClassModule: any = nil
local function bulletsClass(): any
	if bulletsClassModule == nil then
		bulletsClassModule = (require :: any)("../content/Bullets")
	end
	return bulletsClassModule
end

local function damageLightning(): any
	return bulletsClass().damageLightning
end

local function createLightningInternal(
	hitter: any?,
	hitCreate: any,
	seed: number,
	team: any,
	color: any,
	damage: number,
	x: number,
	y: number,
	rotation: number,
	length: number
)
	local Vars, World = vars(), worldClass()
	random:setSeed(seed)
	hit:clear()

	local lines = Seq.new()
	bhit = false

	for _ = 1, Num.idiv(length, 2) do
		hitCreate:create(
			if hitter == nil then nil else hitter.owner,
			team,
			x,
			y,
			rotation,
			f32(damage * (if hitter == nil then 1 else hitter:damageMultiplier())),
			1,
			1,
			nil
		)
		local lx = f32(x + Mathf.range(3))
		lines:add(Vec2.new(lx, f32(y + Mathf.range(3))))

		if lines.size > 1 then
			bhit = false
			local from = lines:get(lines.size - 2)
			local to = lines:get(lines.size - 1)
			World.raycastEach(
				World.toTile(from:getX()),
				World.toTile(from:getY()),
				World.toTile(to:getX()),
				World.toTile(to:getY()),
				function(wx: number, wy: number): boolean
					local tile = Vars.world:tile(wx, wy)
					if tile ~= nil and (tile.build ~= nil and tile.build:isInsulated()) and tile:team() ~= team then
						bhit = true
						--snap it instead of removing
						lines:get(lines.size - 1):set(wx * Vars.tilesize, wy * Vars.tilesize)
						return true
					end
					return false
				end
			)
			if bhit then
				break
			end
		end

		rect:setSize(hitRange):setCenter(x, y)
		entities:clear()
		if hit.size < maxChain then
			Units.nearbyEnemies(team, rect, function(u: any)
				if
					not hit:contains(u.id)
					and (hitter == nil or u:checkTarget(hitter.type.collidesAir, hitter.type.collidesGround))
				then
					entities:add(u)
				end
			end)
		end

		if hitter ~= nil and hitter.type.pierceCap > 0 and hit.size >= hitter.type.pierceCap then
			break
		end

		local furthest: any = Geometry.findFurthest(x, y, entities)

		if furthest ~= nil and furthest:within(x, y, hitRange * 2) then
			hit:add(furthest.id)
			x = furthest.x
			y = furthest.y
		else
			rotation = f32(rotation + random:range(20))
			x = f32(x + Angles.trnsx(rotation, hitRange / 2))
			y = f32(y + Angles.trnsy(rotation, hitRange / 2))
		end
	end

	Fx.lightning:at(x, y, rotation, color, lines)
end

local function nextSeed(): number
	local seed = Lightning.lastSeed
	Lightning.lastSeed = Num.int32(Lightning.lastSeed + 1)
	return seed
end

function Lightning.create(a: any, b: any, c: any, d: number, e: number, f: number, g: number, length: number?)
	if length ~= nil then
		-- (bulletCreated, team, color, damage, x, y, targetAngle, length)
		createLightningInternal(nil, a, nextSeed(), b, c, d, e, f, g, length)
	elseif EntityProcess.is(a, "BulletComp") then
		local create = if a.type.lightningType == nil then damageLightning() else a.type.lightningType
		createLightningInternal(a, create, nextSeed(), a.team, b, c, d, e, f, g)
	else
		createLightningInternal(nil, damageLightning(), nextSeed(), a, b, c, d, e, f, g)
	end
end

function Lightning.resetSeed()
	Lightning.lastSeed = 0
end

return Lightning
