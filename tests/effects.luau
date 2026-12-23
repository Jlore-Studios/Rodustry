--!strict
-- Rodustry: original file (GPL-3.0).
-- For the effect specs: renders an effect at one of tools/extract/VectorsView.java's moments, with the data it was
-- given, and says how it differs from Java.
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawcases = require("./drawcases")
local drawn = require("./drawn")
local Num = require("../src/core/java/Num")

local f32 = Num.f32

local effects = {}

-- One case of effects.json or effectclasses.json: the difference, or nil.
function effects.difference(list: any, effect: any, case: any, data: any): string?
	list:begin()
	Draw.blend()
	local lifetime = effect:render(
		case.id,
		drawcases.color(case.color),
		f32(case.life),
		effect.lifetime,
		f32(case.rotation),
		3,
		5,
		data
	)
	list:finish()
	local difference = drawn.difference(list, case.drawn)
	if difference == nil and not drawn.near(lifetime, case.lifetime) then
		difference = `lifetime {lifetime}, Java {case.lifetime}`
	end
	-- The lights go even after a difference, so they don't end up in the next case.
	list:begin()
	drawn.lights()
	list:finish()
	if difference ~= nil then
		return difference
	end
	difference = drawn.difference(list, case.lights)
	return if difference ~= nil then `lights: {difference}` else nil
end

return effects
