--!strict
-- Rodustry: original file (GPL-3.0).
-- Draws one of tools/corners/shapes in every stroke, angle, zoom and place asked for, and counts what is wrong at its corners.
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local Shapes = require("./shapes")

-- What each is drawn in. heap is how many sprites lie under one side of it, as a building's do, which lifts what is drawn over them.
export type Ways = {
	heaps: { number },
	strokes: { number },
	angles: { number },
	alphas: { number },
	scales: { number },
	sizes: { number },
	offs: { number },
}

-- holes and doubles are pixels in all the looks together, and worst is how much of one is wrong at most, and where it is so.
export type Result = {
	looks: number,
	sprites: number,
	holes: number,
	doubles: number,
	worst: number,
	where: string,
}

-- Off the screen's middle in pixels, where what lies higher is drawn further out.
local RIGHT, DOWN = 600, 300
local ONE = { 1 }
local NONE = { 0 }

-- A pixel counts from `least` of it on.
return function(look: any, shape: Shapes.Shape, ways: Ways, least: number): Result
	local out: Result = { looks = 0, sprites = 0, holes = 0, doubles = 0, worst = 0, where = "" }
	local function one(
		heap: number,
		stroke: number,
		angle: number,
		alpha: number,
		scale: number,
		size: number,
		off: number
	)
		local view = { width = 1600, height = 900, scale = scale, x = off - RIGHT / scale, y = off + DOWN / scale }
		look:draw(view, function()
			for _ = 1, heap do
				-- As far in as the side of a square goes that stands on none of its corners.
				Draw.rect("under", -size * 0.75, 0, size / 2 + 6, size * 2 + 6)
			end
		end, function()
			shape.draw(0, 0, size, stroke, angle, alpha)
		end)
		out.looks += 1
		out.sprites += look.sprites
		for _, fault in look:faults(view, least) do
			if fault.much > 0 then
				out.holes += 1
			else
				out.doubles += 1
			end
			if math.abs(fault.much) > math.abs(out.worst) then
				out.worst = fault.much
				out.where =
					`heap {heap} stroke {stroke} angle {angle} alpha {alpha} zoom {scale} size {size} off {off}, pixel {fault.x}, {fault.y}`
			end
		end
	end
	for _, heap in ways.heaps do
		for _, stroke in if shape.stroked then ways.strokes else ONE do
			for _, angle in if shape.turned then ways.angles else NONE do
				for _, alpha in if shape.clear then ways.alphas else ONE do
					for _, scale in ways.scales do
						for _, size in ways.sizes do
							for _, off in ways.offs do
								one(heap, stroke, angle, alpha, scale, size, off)
							end
						end
					end
				end
			end
		end
	end
	return out
end
