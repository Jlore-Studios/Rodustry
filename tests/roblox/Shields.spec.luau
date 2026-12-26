--!strict
-- Rodustry: original file (GPL-3.0).
-- Shields in one buffer (roblox/client/render/Shields.luau), against what upstream's shield.frag does: a pixel in some
-- shape has the last one's color, once. One outside every shape, and within the edge's width of one, has that shape's,
-- and no other pixel has.
local assert = require("../assert")
local Shields = require("../../roblox/client/render/Shields")

type Line = { x: number, y: number, length: number, rotation: number, color: number }

local function linesOf(shields: Shields.Shields, width: number): { Line }
	local lines = {}
	shields:draw(width, function(x: number, y: number, length: number, rotation: number, color: number)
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
local function poly(shields: Shields.Shields, x: number, y: number, sides: number, radius: number, color: number)
	local function corner(i: number): (number, number)
		local angle = math.rad(360 / sides * i)
		return x + math.cos(angle) * radius, y + math.sin(angle) * radius
	end
	for i = 0, sides - 1, 2 do
		local x1, y1 = corner(i)
		local x2, y2 = corner(i + 1)
		local x3, y3 = corner(i + 2)
		shields:add(x, y, x1, y1, x2, y2, x3, y3, color)
	end
end

return {
	["a square has four sides just outside it, whichever way its corners go"] = function()
		for _, turned in { false, true } do
			local shields = Shields.new()
			if turned then
				shields:add(0, 0, 0, 10, 10, 10, 10, 0, 5)
			else
				shields:add(0, 0, 10, 0, 10, 10, 0, 10, 5)
			end
			local lines = linesOf(shields, 2)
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
			local shields = Shields.new()
			poly(shields, 3, 4, sides, 100, 1)
			local lines = linesOf(shields, 0.5)
			assert.equal(#lines, sides)
			for _, line in lines do
				local away = math.sqrt((line.x - 3) ^ 2 + (line.y - 4) ^ 2)
				assert.near(away, 100 * math.cos(math.pi / sides) + 0.25, 1e-6)
			end
		end
	end,

	["a polygon's quads are one shape again, and an open fan's stay quads"] = function()
		for _, sides in { 6, 8, 24 } do
			for _, way in { 1, -1 } do
				local shields = Shields.new()
				-- Two around the same middle, as a field that is hit has, and then a part of a third.
				for k = 1, 2 do
					for i = 0, sides - 1, 2 do
						local at = {}
						for c = 0, 2 do
							local angle = math.rad(360 / sides * (i + c)) * way
							at[c * 2 + 1], at[c * 2 + 2] = 3 + math.cos(angle) * 40 * k, 4 + math.sin(angle) * 40 * k
						end
						shields:add(3, 4, at[1], at[2], at[3], at[4], at[5], at[6], k)
					end
				end
				assert.equal(#shields.shapes, 2)
				for k, shape in shields.shapes do
					assert.equal({ #shape.at, shape.color }, { sides * 2, k })
					local area = 0
					for i = 1, #shape.at, 2 do
						local j = (i + 1) % #shape.at + 1
						area += (shape.at[i] * shape.at[j + 1] - shape.at[j] * shape.at[i + 1]) / 2
					end
					-- Counterclockwise, and all of it.
					assert.near(area, sides / 2 * (40 * k) ^ 2 * math.sin(math.pi * 2 / sides), 1e-6)
				end
				shields:add(3, 4, 43, 4, 23, 40, -17, 40, 1)
				shields:add(3, 4, -17, 40, -37, 4, -17, -30, 2)
				assert.equal(#shields.shapes, 4)
			end
		end
	end,

	["shapes that overlap have one edge around them all"] = function()
		local shields, width = Shields.new(), 1
		local shapes = { { 0, 0, 40, 6 }, { 50, 10, 30, 6 }, { 20, 45, 25, 24 }, { 150, 0, 20, 6 } }
		for i, shape in shapes do
			poly(shields, shape[1], shape[2], shape[4], shape[3], i)
		end
		local lines = linesOf(shields, width)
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

	["a place is filled once, in the color of the last shape over it"] = function()
		local shields = Shields.new()
		local shapes = { { 0, 0, 40, 6 }, { 50, 10, 30, 6 }, { 20, 45, 25, 24 }, { 10, 5, 12, 6 }, { 150, 0, 20, 6 } }
		for i, shape in shapes do
			poly(shields, shape[1], shape[2], shape[4], shape[3], i)
		end
		local pieces = {}
		shields:fill(function(points: { number }, color: number)
			table.insert(pieces, { points = table.clone(points), color = color })
		end)
		assert.truthy(#pieces < 80, `{#pieces} pieces`)
		-- Whether a convex shape has a point in it, if it isn't too close to a side to tell.
		local function has(points: { number }, x: number, y: number): boolean?
			local least = math.huge
			for i = 1, #points, 2 do
				local ax, ay = points[i], points[i + 1]
				local dx, dy = points[(i + 1) % #points + 1] - ax, points[(i + 1) % #points + 2] - ay
				local long = math.sqrt(dx * dx + dy * dy)
				if long > 1e-6 then
					least = math.min(least, (dx * (y - ay) - dy * (x - ax)) / long)
				end
			end
			return if math.abs(least) < 0.05 then nil else least > 0
		end
		local function corners(shape: { number }): { number }
			local out = {}
			for i = 0, shape[4] - 1 do
				local angle = math.rad(360 / shape[4] * i)
				table.insert(out, shape[1] + math.cos(angle) * shape[3])
				table.insert(out, shape[2] + math.sin(angle) * shape[3])
			end
			return out
		end
		local outlines, seen = {}, 0
		for i, shape in shapes do
			outlines[i] = corners(shape)
		end
		for x = -44.7, 175, 1.1 do
			for y = -44.6, 75, 1.1 do
				local expected, clear = 0, true
				for i, outline in outlines do
					local inside = has(outline, x, y)
					clear = clear and inside ~= nil
					expected = if inside then i else expected
				end
				local count, color = 0, 0
				for _, piece in pieces do
					local inside = has(piece.points, x, y)
					clear = clear and inside ~= nil
					if inside then
						count += 1
						color = piece.color
					end
				end
				if clear then
					seen += 1
					assert.equal(count, if expected > 0 then 1 else 0, `at {x}, {y}`)
					assert.equal(color, expected, `at {x}, {y}`)
				end
			end
		end
		assert.truthy(seen > 5000, tostring(seen))
	end,

	["shapes that don't meet stay whole"] = function()
		local shields = Shields.new()
		shields:add(0, 0, 10, 0, 10, 10, 0, 10, 1)
		shields:add(10, 0, 20, 0, 20, 10, 10, 10, 2)
		-- Its box is over the first one's, and it isn't.
		shields:add(-3, 9, 1, 13, -3, 13, -3, 11, 3)
		local count = 0
		shields:fill(function(points: { number }, color: number)
			count += 1
			if color == 1 then
				assert.equal(points, { 0, 0, 10, 0, 10, 10, 0, 10 })
			end
		end)
		assert.equal(count, 3)
	end,

	["what covers a shape leaves it no edge, and nothing gives none"] = function()
		local shields = Shields.new()
		shields:add(4, 4, 6, 4, 6, 6, 4, 6, 1)
		shields:add(0, 0, 10, 0, 10, 10, 0, 10, 2)
		shields:add(3, 3, 3, 3, 8, 8, 8, 8, 3)
		for _, line in linesOf(shields, 1) do
			assert.equal(line.color, 2)
		end
		shields:clear()
		assert.equal(linesOf(shields, 1), {})
	end,
}
