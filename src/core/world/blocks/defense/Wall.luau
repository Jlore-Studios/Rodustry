--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Wall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and setStats; no building or drawing.

-- A wall: a solid, destructible block that stops units and bullets. It can throw lightning back at what
-- shoots it, deflect bullets, and flash when hit.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: WallBuild, upstream's inner class, comes with the buildings; Block's buildType
--     errors until then, as it does for every block.
--   - Rendering: load (the autotile regions), icons. The sounds are nil, as every block's
--     are, so init's choice of the size-2 destroy sound does nothing.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local Wall = setmetatable({}, Block)
Wall.__index = Wall

export type Wall = any

local function notPorted(what: string): never
	error(`Wall: not yet ported ({what})`, 3)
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

function Wall.load(_self: Wall)
	notPorted("rendering")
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

function Wall.icons(_self: Wall): { any }
	return notPorted("rendering")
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
