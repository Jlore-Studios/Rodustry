--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Wall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- A wall: a solid, destructible block that stops units and bullets. It can throw lightning back at what
-- shoots it, deflect bullets, and flash when hit.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (load, icons, and
-- the building's draw and drawCached, whose flash also decays there). The sounds are nil, as every block's are, but
-- their random pitch is still drawn from the game's random numbers.
local Blending = require("../../../arc/graphics/Blending")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Env = require("../../meta/Env")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Geometry = require("../../../arc/math/geom/Geometry")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local TileBitmask = require("../TileBitmask")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Wall = setmetatable({}, Block)
Wall.__index = Wall

export type Wall = any

-- Lightning is the bullets lane's, and required on first use.
local function lightning(): any
	return (require :: any)("../../../entities/Lightning")
end

function Wall.construct(self: Wall, name: string)
	Block.construct(self, name)
	-- Lightning chance. -1 to disable
	self.lightningChance = f32(-1)
	self.lightningDamage = 20
	self.lightningLength = 17
	self.lightningColor = Pal.surge
	self.lightningSound = nil -- Sounds.shootArc (sounds aren't ported)

	-- Bullet deflection chance. -1 to disable
	self.chanceDeflect = f32(-1)
	self.flashHit = false
	self.flashColor = Color.white
	self.deflectSound = nil -- Sounds.none (sounds aren't ported)
	-- If true, this block uses autotiling; variants are not supported.
	self.autotile = false

	self.autotileRegions = nil

	self.solid = true
	self.destructible = true
	self.group = BlockGroup.walls
	self.buildCostMultiplier = 6
	self.canOverdrive = false
	self.drawDisabled = false
	self.crushDamageMultiplier = 5
	self.priority = TargetPriority.wall

	--it's a wall of course it's supported everywhere
	self.envEnabled = Env.any
end

function Wall.new(name: string): Wall
	local self = setmetatable({}, Wall)
	Wall.construct(self, name)
	return self
end

function Wall.setStats(self: Wall)
	Block.setStats(self)

	if self.chanceDeflect > 0 then
		self.stats:add(Stat.baseDeflectChance, self.chanceDeflect, StatUnit.none)
	end
	if self.lightningChance > 0 then
		self.stats:add(Stat.lightningChance, f32(self.lightningChance * 100), StatUnit.percent)
		self.stats:add(Stat.lightningDamage, self.lightningDamage, StatUnit.none)
	end
end

function Wall.load(self: Wall)
	Block.load(self)

	if self.autotile then
		self.autotileRegions = TileBitmask.load(self.name)
	end
end

function Wall.init(self: Wall)
	-- Upstream: a size-2 wall with an unset destroy sound takes Sounds.blockExplodeWall; sounds aren't
	-- ported, so there is nothing to take.
	if not self.flashHit then
		self.drawDynamic = false
	end
	self.drawCached = true
	Block.init(self)
end

function Wall.icons(self: Wall): { any }
	local atlas: any = Core.atlas
	return { atlas:find(if atlas:has(self.name) then self.name else self.name .. "1") }
end

-- Upstream's inner class WallBuild.
local WallBuild: any = setmetatable({}, Building)
WallBuild.__index = WallBuild
Wall.WallBuild = WallBuild
Wall.buildClass = WallBuild

function WallBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.autotileBits = 0
	self.hit = 0
end

-- The neighbour a whole block away in the eight directions, from 1: Geometry.d8 scaled by the block's size.
local function neighbour(self: any, i: number): any
	local offset, size = Geometry.d8(i - 1), self.block.size
	return self.tile:nearby(offset.x * size, offset.y * size)
end

function WallBuild.updateAutotileBits(self: any)
	local prev = self.autotileBits
	self.autotileBits = 0
	for i = 1, 8 do
		local other = neighbour(self, i)
		if
			other ~= nil
			and other.build ~= nil
			and other.build.block == self.block
			and other.build.team == self.team
		then
			self.autotileBits = bit32.bor(self.autotileBits, bit32.lshift(1, i - 1))
		end
	end
	if prev ~= self.autotileBits then
		self:recache()
	end
end

function WallBuild.updateOtherBits(self: any)
	for i = 1, 8 do
		local other = neighbour(self, i)
		if
			other ~= nil
			and other.build ~= nil
			and other:isCenter()
			and other.build.block == self.block
			and other.build.team == self.team
			and Building.instanceOf(other.build, WallBuild)
		then
			other.build:updateAutotileBits()
		end
	end
end

function WallBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)

	if self.block.autotile and not Vars.headless then
		self:updateAutotileBits()
	end
end

function WallBuild.onProximityRemoved(self: any)
	Building.onProximityRemoved(self)

	if self.block.autotile and not Vars.headless then
		self:updateOtherBits()
	end
end

function WallBuild.onProximityAdded(self: any)
	Building.onProximityAdded(self)

	if self.block.autotile and not Vars.headless and not Vars.world:isGenerating() then
		self:updateOtherBits()
	end
end

function WallBuild.drawCached(self: any)
	local block = self.block
	if block.autotile then
		Draw.rect(block.autotileRegions[TileBitmask.values[self.autotileBits + 1] + 1], self.x, self.y)
	else
		Building.draw(self)
	end
end

function WallBuild.draw(self: any)
	local block = self.block

	--draw flashing white overlay if enabled
	if block.flashHit and self.hit >= f32(0.001) then
		Draw.color(block.flashColor)
		Draw.alpha(self.hit * 0.5)
		Draw.blend(Blending.additive)
		Fill.rect(self.x, self.y, Vars.tilesize * block.size, Vars.tilesize * block.size)
		Draw.blend()
		Draw.reset()

		if not (Vars :: any).state:isPaused() then
			self.hit = Mathf.clamp(f32(self.hit - f32(Time.delta / 10)))
		end
	end
end

function WallBuild.collision(self: any, bullet: any): boolean
	Building.collision(self, bullet)

	local block = self.block
	self.hit = 1

	--create lightning if necessary
	if block.lightningChance > 0 then
		if Mathf.chance(block.lightningChance) then
			lightning().create(
				self.team,
				block.lightningColor,
				block.lightningDamage,
				self.x,
				self.y,
				f32(bullet:rotation() + 180),
				block.lightningLength
			)
			-- The pitch is drawn from the game's random numbers, whether or not there is a sound to play.
			local pitch = Mathf.random(f32(0.9), f32(1.1))
			if block.lightningSound ~= nil then
				block.lightningSound:at(self.tile, pitch)
			end
		end
	end

	--deflect bullets if necessary
	if block.chanceDeflect > 0 then
		--slow bullets are not deflected
		if bullet.vel:len() <= f32(0.1) or not bullet.type.reflectable then
			return true
		end

		--bullet reflection chance depends on bullet damage
		if not Mathf.chance(f32(block.chanceDeflect / bullet.damage)) then
			return true
		end

		--make sound
		local pitch = Mathf.random(f32(0.9), f32(1.1))
		if block.deflectSound ~= nil then
			block.deflectSound:at(self.tile, pitch)
		end

		--translate bullet back to where it was upon collision
		bullet:trns(-bullet.vel.x, -bullet.vel.y)

		local penX, penY = math.abs(f32(self.x - bullet.x)), math.abs(f32(self.y - bullet.y))

		if penX > penY then
			bullet.vel.x *= -1
		else
			bullet.vel.y *= -1
		end

		bullet.owner = self
		bullet.team = self.team
		bullet.time = f32(bullet.time + 1)

		--disable bullet collision by returning false
		return false
	end

	return true
end

-- Whether x is a Wall: its class, or a superclass of its class, is Wall.
function Wall.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Wall then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Wall
