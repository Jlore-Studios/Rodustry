--!strict
-- Rodustry: original file (GPL-3.0).
-- What marks something in a world with lines, for tools/corners: each around x, y, about 2 * size wide. Drawf.selected is around 0, 0.
local Color = require("../../src/core/arc/graphics/Color") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Drawf = require("../../src/core/graphics/Drawf") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local Lines = require("../../src/core/arc/graphics/g2d/Lines") :: any
local Pal = require("../../src/core/graphics/Pal") :: any
local Time = require("../../src/core/arc/util/Time") :: any

export type Shape = {
	name: string,
	-- Whether its stroke, its angle and how clear it is are what is asked for, or its own.
	stroked: boolean?,
	turned: boolean?,
	clear: boolean?,
	draw: (x: number, y: number, size: number, stroke: number, angle: number, alpha: number) -> (),
}

local function set(stroke: number, alpha: number)
	Lines.stroke(stroke, Pal.accent)
	Draw.alpha(alpha)
end

local shapes: { Shape } = {
	{
		name = "Lines.rect",
		stroked = true,
		clear = true,
		draw = function(x, y, size, stroke, _angle, alpha)
			set(stroke, alpha)
			Lines.rect(x - size, y - size, size * 2, size * 2)
		end,
	},
	{
		name = "Lines.square",
		stroked = true,
		clear = true,
		turned = true,
		draw = function(x, y, size, stroke, angle, alpha)
			set(stroke, alpha)
			Lines.square(x, y, size, angle)
		end,
	},
	{
		name = "Lines.line, two that meet",
		stroked = true,
		clear = true,
		turned = true,
		draw = function(x, y, size, stroke, angle, alpha)
			set(stroke, alpha)
			Lines.lineAngle(x, y, angle, size)
			Lines.lineAngle(x, y, angle + 90, size)
		end,
	},
	{
		name = "Lines.poly of 6",
		stroked = true,
		clear = true,
		turned = true,
		draw = function(x, y, size, stroke, angle, alpha)
			set(stroke, alpha)
			Lines.poly(x, y, 6, size, angle)
		end,
	},
	{
		name = "Lines.circle",
		stroked = true,
		clear = true,
		draw = function(x, y, size, stroke, _angle, alpha)
			set(stroke, alpha)
			Lines.circle(x, y, size)
		end,
	},
	{
		name = "Lines.quad",
		stroked = true,
		clear = true,
		draw = function(x, y, size, stroke, _angle, alpha)
			set(stroke, alpha)
			Lines.quad(x - size, y - size, x - size, y + size, x + size, y + size, x + size, y - size)
		end,
	},
	{
		name = "the selection of an area",
		draw = function(x, y, size)
			Lines.stroke(2)
			Draw.color(Pal.accentBack)
			Lines.rect(x - size, y - size - 1, size * 2, size * 2)
			Draw.color(Pal.accent)
			Lines.rect(x - size, y - size, size * 2, size * 2)
		end,
	},
	{
		name = "Drawf.dashRect",
		draw = function(x, y, size)
			Drawf.dashRect(Pal.accent, x - size, y - size, size * 2, size * 2)
		end,
	},
	{
		name = "Drawf.select",
		draw = function(x, y, size)
			Drawf.select(x, y, size, Pal.accent)
		end,
	},
	{
		name = "Drawf.square",
		turned = true,
		draw = function(x, y, size, _stroke, angle)
			Drawf.square(x, y, size, angle, Pal.accent)
		end,
	},
	{
		name = "Drawf.square, half clear",
		turned = true,
		draw = function(x, y, size, _stroke, angle)
			Drawf.square(x, y, size, angle, Color.new(1, 0.8, 0.4, 0.5))
		end,
	},
	{
		name = "Drawf.poly of 6",
		turned = true,
		draw = function(x, y, size, _stroke, angle)
			Drawf.poly(x, y, 6, size, angle, Pal.accent)
		end,
	},
	{
		name = "Drawf.circles",
		draw = function(x, y, size)
			Drawf.circles(x, y, size, Pal.accent)
		end,
	},
	{
		name = "Drawf.dashCircle",
		draw = function(x, y, size)
			Drawf.dashCircle(x, y, size, Pal.accent)
		end,
	},
	{
		name = "Drawf.cross",
		draw = function(x, y, size)
			Drawf.cross(x, y, size, Pal.remove)
		end,
	},
	{
		name = "Drawf.target",
		turned = true,
		draw = function(x, y, size, _stroke, angle)
			local before = Time.time
			Time.time = angle / 1.5
			Drawf.target(x, y, size, Pal.remove)
			Time.time = before
		end,
	},
	{
		name = "Drawf.selected",
		draw = function(_x, _y, size)
			-- A block as wide as the box, whose middle is where it is asked for.
			local wide = math.max(1, size * 2 // 8)
			Drawf.selected(0, 0, { size = wide, offset = 0 } :: any, Color.white)
			Draw.reset()
		end,
	},
	{
		name = "Fill.poly of 6",
		clear = true,
		turned = true,
		draw = function(x, y, size, _stroke, angle, alpha)
			set(1, alpha)
			Fill.poly(x, y, 6, size, angle)
		end,
	},
}

return shapes
