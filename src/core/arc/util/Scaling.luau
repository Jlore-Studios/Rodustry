--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Scaling.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Various scaling types for fitting one rectangle into another. A JavaEnum whose constants also have Java's apply,
-- through their metatable; all is values(), in ordinal order: iterate that.
-- @author Nathan Sweet
local JavaEnum = require("../../java/JavaEnum")
local Num = require("../../java/Num")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32

local Scaling: { [string]: any } = {}

local Methods = {}
Methods.__index = Methods

local function value(name: string, ordinal: number): any
	return table.freeze(setmetatable({ name = name, ordinal = ordinal }, Methods))
end

-- Scales the source to fit the target while keeping the same aspect ratio. This may cause the source to be smaller than
-- the target in one direction.
Scaling.fit = value("fit", 0)
-- Scales the source to fit the target if it is larger, otherwise does not scale.
Scaling.bounded = value("bounded", 1)
-- Scales the source to fill the target while keeping the same aspect ratio. This may cause the source to be larger than
-- the target in one direction.
Scaling.fill = value("fill", 2)
-- Scales the source to fill the target in the x direction while keeping the same aspect ratio. This may cause the source
-- to be smaller or larger than the target in the y direction.
Scaling.fillX = value("fillX", 3)
-- Scales the source to fill the target in the y direction while keeping the same aspect ratio. This may cause the source
-- to be smaller or larger than the target in the x direction.
Scaling.fillY = value("fillY", 4)
-- Scales the source to fill the target. This may cause the source to not keep the same aspect ratio.
Scaling.stretch = value("stretch", 5)
-- Scales the source to fill the target in the x direction, without changing the y direction. This may cause the source to
-- not keep the same aspect ratio.
Scaling.stretchX = value("stretchX", 6)
-- Scales the source to fill the target in the y direction, without changing the x direction. This may cause the source to
-- not keep the same aspect ratio.
Scaling.stretchY = value("stretchY", 7)
-- The source is not scaled.
Scaling.none = value("none", 8)

-- values(): computed before the all field joins the table, which JavaEnum.values would trip on.
Scaling.all = table.freeze(JavaEnum.values(Scaling :: any))

local temp = Vec2.new()

-- The size of the source scaled to the target. Note the same Vec2 instance is always returned and should never be cached.
function Methods.apply(
	self: any,
	sourceWidth: number,
	sourceHeight: number,
	targetWidth: number,
	targetHeight: number
): Vec2.Vec2
	if self == Scaling.bounded then
		self = if sourceHeight > targetHeight or sourceWidth > targetWidth then Scaling.fit else Scaling.none
	end
	if self == Scaling.fit or self == Scaling.fill then
		local targetRatio = f32(targetHeight / targetWidth)
		local sourceRatio = f32(sourceHeight / sourceWidth)
		local wide
		if self == Scaling.fit then
			wide = targetRatio > sourceRatio
		else
			wide = targetRatio < sourceRatio
		end
		local scale = f32(if wide then targetWidth / sourceWidth else targetHeight / sourceHeight)
		temp.x = f32(sourceWidth * scale)
		temp.y = f32(sourceHeight * scale)
	elseif self == Scaling.fillX then
		local scale = f32(targetWidth / sourceWidth)
		temp.x = f32(sourceWidth * scale)
		temp.y = f32(sourceHeight * scale)
	elseif self == Scaling.fillY then
		local scale = f32(targetHeight / sourceHeight)
		temp.x = f32(sourceWidth * scale)
		temp.y = f32(sourceHeight * scale)
	elseif self == Scaling.stretch then
		temp.x = targetWidth
		temp.y = targetHeight
	elseif self == Scaling.stretchX then
		temp.x = targetWidth
		temp.y = sourceHeight
	elseif self == Scaling.stretchY then
		temp.x = sourceWidth
		temp.y = targetHeight
	else
		temp.x = sourceWidth
		temp.y = sourceHeight
	end
	return temp
end

return table.freeze(Scaling)
