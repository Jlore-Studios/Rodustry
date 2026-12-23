--!strict
-- Rodustry: original file (GPL-3.0).
-- The edge around shields (roblox/client/render/Edges.luau), against what upstream's shield.frag does: a pixel outside
-- every shape, and within the edge's width of one, has the shape's color, and no other pixel has.
local assert = require("../assert")
local Edges = require("../../roblox/client/render/Edges")

type Line = { x: number, y: number, length: number, rotation: number, color: number }

local function linesOf(edges: Edges.Edges, width: number): { Line }
	local lines = {}
	edges:draw(width, function(x: number, y: number, length: number, rotation: number, color: number)
		table.insert(lines, { x = x, y = y, length = length, rotation = rotation, color = color })
	end)
	return lines
end

local function on(line: Line, width: number, x: number, y: number): boolean
	local cos, sin = math.cos(math.rad(line.rotation)), math.sin(math.rad(line.rotation))
	local dx, dy = x - line.x, y - line.y
	return math.abs(dx * cos + dy * sin) <= line.length / 2 and math.abs(dy * cos - dx * sin) <= width / 2
end

-- A regular polygon as Fill.poly makes it: a quad for every two sides, from the middle.
local function poly(edges: Edges.Edges, x: number, y: number, sides: number, radius: number, color: number)
	local function corner(i: number): (number, number)
		local angle = math.rad(360 / sides * i)
		return x + math.cos(angle) * radius, y + math.sin(angle) * radius
	end
	for i = 0, sides - 1, 2 do
		local x1, y1 = corner(i)
		local x2, y2 = corner(i + 1)
		local x3, y3 = corner(i + 2)
		edges:add(x, y, x1, y1, x2, y2, x3, y3, color)
	end
end

return {
	["a square has four sides just outside it, whichever way its corners go"] = function()
		for _, turned in { false, true } do
			local edges = Edges.new()
			if turned then
				edges:add(0, 0, 0, 10, 10, 10, 10, 0, 5)
			else
				edges:add(0, 0, 10, 0, 10, 10, 0, 10, 5)
			end
			local lines = linesOf(edges, 2)
			assert.equal(#lines, 4)
			for _, line in lines do
				assert.near(line.length, 14, 1e-9)
				assert.equal(line.color, 5)
				assert.near(math.max(math.abs(line.x - 5), math.abs(line.y - 5)), 6, 1e-9)
			end
		end
	end,

	["a polygon has its own sides and none between its quads"] = function()
		for _, sides in { 6, 8, 24 } do
			local edges = Edges.new()
			poly(edges, 3, 4, sides, 100, 1)
			local lines = linesOf(edges, 0.5)
			assert.equal(#lines, sides)
			for _, line in lines do
				local away = math.sqrt((line.x - 3) ^ 2 + (line.y - 4) ^ 2)
				assert.near(away, 100 * math.cos(math.pi / sides) + 0.25, 1e-6)
			end
		end
	end,

	["shapes that overlap have one edge around them all"] = function()
		local edges, width = Edges.new(), 1
		local shapes = { { 0, 0, 40, 6 }, { 50, 10, 30, 6 }, { 20, 45, 25, 24 }, { 150, 0, 20, 6 } }
		for i, shape in shapes do
			poly(edges, shape[1], shape[2], shape[4], shape[3], i)
		end
		local lines = linesOf(edges, width)
		-- How far outside a shape a point is, or a negative number.
		local function outside(shape: { number }, x: number, y: number): number
			local sides, far = shape[4], -math.huge
			for i = 0, sides - 1 do
				local angle = math.rad(360 / sides * (i + 0.5))
				far = math.max(
					far,
					(x - shape[1]) * math.cos(angle)
						+ (y - shape[2]) * math.sin(angle)
						- shape[3] * math.cos(math.pi / sides)
				)
			end
			return far
		end
		local seen = 0
		for x = -45, 175, 0.5 do
			for y = -45, 75, 0.5 do
				local least = math.huge
				for _, shape in shapes do
					least = math.min(least, outside(shape, x, y))
				end
				local shown = false
				for _, line in lines do
					shown = shown or on(line, width, x, y)
				end
				if least > 0.05 and least < width - 0.05 then
					seen += 1
					assert.truthy(shown, `no edge at {x}, {y}`)
				elseif least < -width or least > width * 1.5 then
					assert.truthy(not shown, `an edge at {x}, {y}, {least} from the shapes`)
				end
			end
		end
		assert.truthy(seen > 500, tostring(seen))
	end,

	["what covers a shape leaves it no edge, and nothing gives none"] = function()
		local edges = Edges.new()
		edges:add(4, 4, 6, 4, 6, 6, 4, 6, 1)
		edges:add(0, 0, 10, 0, 10, 10, 0, 10, 2)
		edges:add(3, 3, 3, 3, 8, 8, 8, 8, 3)
		for _, line in linesOf(edges, 1) do
			assert.equal(line.color, 2)
		end
		edges:clear()
		assert.equal(linesOf(edges, 1), {})
	end,
}
