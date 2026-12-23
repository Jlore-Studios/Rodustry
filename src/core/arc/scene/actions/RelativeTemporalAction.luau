--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RelativeTemporalAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Base class for actions that transition over time using the percent complete since the last frame. A subclass has the
-- method updateRelative(percentDelta).
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local RelativeTemporalAction: any = setmetatable({}, TemporalAction)
RelativeTemporalAction.__index = RelativeTemporalAction

export type RelativeTemporalAction = any

function RelativeTemporalAction.construct(self: any)
	TemporalAction.construct(self)
	self.lastPercent = 0
end

function RelativeTemporalAction.begin(self: RelativeTemporalAction)
	self.lastPercent = 0
end

function RelativeTemporalAction.update(self: RelativeTemporalAction, percent: number)
	self:updateRelative(f32(percent - self.lastPercent))
	self.lastPercent = percent
end

Class.define(RelativeTemporalAction, {
	name = "arc.scene.actions.RelativeTemporalAction",
	kind = "abstract",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(RelativeTemporalAction) :: any
