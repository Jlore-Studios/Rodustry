--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RelativeTemporalAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Base class for actions that transition over time using the percent complete since the last frame. updateRelative(delta)
-- is abstract, and is given that percent.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local RelativeTemporalAction = setmetatable({}, TemporalAction)
RelativeTemporalAction.__index = RelativeTemporalAction

export type RelativeTemporalAction = any

RelativeTemporalAction.className = "RelativeTemporalAction"

function RelativeTemporalAction.construct(self: RelativeTemporalAction)
	TemporalAction.construct(self)
	self.lastPercent = 0
end

function RelativeTemporalAction.new(): RelativeTemporalAction
	local self: any = setmetatable({}, RelativeTemporalAction)
	RelativeTemporalAction.construct(self)
	return self
end

function RelativeTemporalAction.begin(self: RelativeTemporalAction)
	self.lastPercent = 0
end

function RelativeTemporalAction.update(self: RelativeTemporalAction, percent: number)
	self:updateRelative(f32(percent - self.lastPercent))
	self.lastPercent = percent
end

return RelativeTemporalAction
