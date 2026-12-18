--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemExplode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: update(build) is updateBuilding, as Consume's is.

-- Causes a block to explode when explosive items are moved into it.
--
-- The translation: update(build) is updateBuilding, as Consume's is. The filter reads threshold live, as
-- upstream's lambda does, and upstream sets it after the lambda, so the port does too. The spark goes
-- through Effect.at, which errors until the effect entities land (M9), as upstream's path can't be taken
-- before then either way.
local ConsumeItemFilter = require("./ConsumeItemFilter")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")

local f32 = Num.f32

local ConsumeItemExplode = setmetatable({}, ConsumeItemFilter)
ConsumeItemExplode.__index = ConsumeItemExplode

export type ConsumeItemExplode = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda.
function ConsumeItemExplode.installFilter(self: ConsumeItemExplode)
	self.filter = function(item: any): boolean
		return item.explosiveness >= self.threshold
	end
end

-- new(threshold) and new(), whose threshold is 0.5.
function ConsumeItemExplode.construct(self: ConsumeItemExplode, threshold: number?)
	ConsumeItemFilter.construct(self)
	self.damage = 4
	self.threshold = 0
	self.baseChance = f32(0.06)
	self.explodeEffect = Fx.generatespark
	ConsumeItemExplode.installFilter(self)
	self.threshold = f32(if threshold ~= nil then threshold else 0.5)
end

function ConsumeItemExplode.new(threshold: number?): ConsumeItemExplode
	local self = setmetatable({}, ConsumeItemExplode)
	ConsumeItemExplode.construct(self, threshold)
	return self
end

function ConsumeItemExplode.updateBuilding(self: ConsumeItemExplode, build: any)
	local item = self:getConsumed(build)

	if item ~= nil then
		if
			Vars.state.rules.reactorExplosions
			and Mathf.chance(
				f32(f32(build:delta() * self.baseChance) * Mathf.clamp(f32(item.explosiveness - self.threshold)))
			)
		then
			build:damage(self.damage)
			self.explodeEffect:at(
				f32(build.x + Mathf.range(f32(build.block.size * Vars.tilesize / 2))),
				f32(build.y + Mathf.range(f32(build.block.size * Vars.tilesize / 2)))
			)
			Events.fire(EventType.Trigger.blastGenerator)
		end
	end
end

-- as this consumer doesn't actually consume anything, all methods below are empty

function ConsumeItemExplode.build(_self: ConsumeItemExplode, _build: any, _table: any) end

function ConsumeItemExplode.trigger(_self: ConsumeItemExplode, _build: any) end

function ConsumeItemExplode.display(_self: ConsumeItemExplode, _stats: any) end

function ConsumeItemExplode.apply(_self: ConsumeItemExplode, _block: any) end

function ConsumeItemExplode.efficiency(_self: ConsumeItemExplode, _build: any): number
	return 1
end

function ConsumeItemExplode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemExplode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemExplode
