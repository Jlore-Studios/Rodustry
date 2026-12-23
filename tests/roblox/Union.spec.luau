--!strict
-- Rodustry: original file (GPL-3.0).
-- Shapes that lie over each other as one (roblox/client/render/Union), as upstream's shield.frag shows the shields.
local assert = require("../assert")
local Rand = require("../../src/core/arc/math/Rand")
local Union = require("../../roblox/client/render/Union")

type Quad = { number }

local function add(union: any, quad: Quad, color: number, alpha: number?)
	union:add(quad[1], quad[2], quad[3], quad[4], quad[5], quad[6], quad[7], quad[8], color, alpha or 1)
end

local function square(x: number, y: number, size: number): Quad
	return { x, y, x, y + size, x + size, y + size, x + size, y }
end

-- What Fill.poly draws: quads from the middle over two sides each.
local function fan(union: any, x: number, y: number, sides: number, radius: number, turn: number, color: number)
	local function corner(n: number): (number, number)
		local angle = math.rad(turn + 360 / sides * n)
		return x + math.cos(angle) * radius, y + math.sin(angle) * radius
	end
	for n = 0, sides - 1, 2 do
		local x1, y1 = corner(n)
		local x2, y2 = corner(n + 1)
		local x3, y3 = corner(n + 2)
		add(union, { x, y, x1, y1, x2, y2, x3, y3 }, color)
	end
end

local function inside(quad: Quad, x: number, y: number): boolean
	local left, right = false, false
	local ax, ay = quad[7], quad[8]
	for n = 1, 8, 2 do
		local bx, by = quad[n], quad[n + 1]
		local side = (bx - ax) * (y - ay) - (by - ay) * (x - ax)
		left, right = left or side > 0, right or side < 0
		ax, ay = bx, by
	end
	return left ~= right
end

local function area(quad: Quad): number
	local sum, ax, ay = 0, quad[7], quad[8]
	for n = 1, 8, 2 do
		sum += ax * quad[n + 1] - quad[n] * ay
		ax, ay = quad[n], quad[n + 1]
	end
	return math.abs(sum) / 2
end

type Piece = { quad: Quad, color: number, alpha: number }

local function pieces(union: any): { Piece }
	local out: { Piece } = {}
	union:pieces(function(x1, y1, x2, y2, x3, y3, x4, y4, color, alpha)
		table.insert(out, { quad = { x1, y1, x2, y2, x3, y3, x4, y4 }, color = color, alpha = alpha })
	end)
	return out
end

local function border(union: any, thickness: number): ({ Piece }, number)
	local out: { Piece }, length = {}, 0
	union:border(thickness, function(x1, y1, x2, y2, x3, y3, x4, y4, color, alpha)
		local quad = { x1, y1, x2, y2, x3, y3, x4, y4 }
		table.insert(out, { quad = quad, color = color, alpha = alpha })
		length += area(quad) / thickness
	end)
	return out, length
end

return {
	["one shape is itself, with a border outside it"] = function()
		for _, quad in { square(10, 20, 8), { 18, 20, 18, 28, 10, 28, 10, 20 } } do
			local union = Union.new()
			add(union, quad, 5, 0.95)
			local all = pieces(union)
			assert.equal(#all, 1)
			assert.near(area(all[1].quad), 64, 1e-9)
			assert.equal(all[1].alpha, 0.95)
			local lines, length = border(union, 0.5)
			assert.equal(#lines, 4)
			assert.near(length, 32, 1e-6)
			for _, line in lines do
				assert.equal(line.color, 5)
				assert.equal(line.alpha, 1)
				local x = (line.quad[1] + line.quad[3] + line.quad[5] + line.quad[7]) / 4
				local y = (line.quad[2] + line.quad[4] + line.quad[6] + line.quad[8]) / 4
				assert.equal(inside(quad, x, y), false)
				assert.near(math.max(math.abs(x - 14), math.abs(y - 24)), 4.25, 1e-6)
			end
			union:clear()
			assert.equal(#pieces(union), 0)
		end
	end,

	["a border goes around all of them, not along where they meet"] = function()
		-- A polygon's own quads meet along its spokes.
		local union = Union.new()
		fan(union, 0, 0, 6, 40, 30, 1)
		local lines, length = border(union, 0.5)
		assert.equal(#lines, 6)
		assert.near(length, 240, 0.5)
		-- Two that overlap: 4 + 4 of each one's 32 are in the other.
		union = Union.new()
		add(union, square(0, 0, 8), 1)
		add(union, square(4, 4, 8), 2)
		lines, length = border(union, 0.5)
		assert.near(length, 48, 0.5)
		assert.equal(#lines, 8)
		-- Walls side by side.
		union = Union.new()
		for n = 0, 3 do
			add(union, square(n * 16, 0, 16), 1)
		end
		_, length = border(union, 0.5)
		assert.near(length, 2 * 64 + 2 * 16, 0.5)
		-- Two with a side in the same place have one border there.
		union = Union.new()
		add(union, square(0, 0, 8), 1)
		add(union, square(4, 0, 8), 2)
		_, length = border(union, 0.5)
		assert.near(length, 2 * 12 + 2 * 8, 0.5)
		-- One in another has none.
		union = Union.new()
		add(union, square(0, 0, 20), 1)
		add(union, square(5, 5, 4), 2)
		assert.equal(#border(union, 0.5), 4)
	end,

	["what is fainter has no border"] = function()
		local union = Union.new()
		add(union, square(0, 0, 8), 1, 0.89)
		assert.equal(#border(union, 0.5), 0)
		assert.equal(#pieces(union), 1)
	end,

	["shapes with no area are nothing"] = function()
		local union = Union.new()
		add(union, { 0, 0, 5, 5, 10, 10, 0, 0 }, 1)
		add(union, square(3, 3, 0), 1)
		assert.equal(#pieces(union), 0)
		assert.equal(#border(union, 1), 0)
	end,

	["wherever shapes overlap, one piece shows, in the last one's color"] = function()
		local rand = Rand.new(5) :: any
		for _ = 1, 30 do
			local union, shapes = Union.new(), {}
			for color = 1, 6 do
				if rand:chance(0.5) then
					fan(
						union,
						rand:random(-40, 40),
						rand:random(-40, 40),
						6,
						rand:random(10, 40),
						rand:random(0, 60),
						color
					)
				else
					add(union, square(rand:random(-50, 20), rand:random(-50, 20), rand:random(5, 40)), color)
				end
			end
			for _, shape in union.shapes do
				table.insert(shapes, { quad = shape.corners, color = shape.color })
			end
			local all = pieces(union)
			local lines = border(union, 0.2)
			for _ = 1, 200 do
				local x, y = rand:random(-90, 90), rand:random(-90, 90)
				local want, found, count = 0, 0, 0
				for _, shape in shapes do
					if inside(shape.quad, x, y) then
						want = shape.color
					end
				end
				for _, piece in all do
					if inside(piece.quad, x, y) then
						found = piece.color
						count += 1
					end
				end
				assert.equal(count, if want == 0 then 0 else 1)
				assert.equal(found, want)
			end
			-- A border has nothing of a shape under its middle.
			assert.truthy(#lines > 0)
			for _, line in lines do
				local x = (line.quad[1] + line.quad[3] + line.quad[5] + line.quad[7]) / 4
				local y = (line.quad[2] + line.quad[4] + line.quad[6] + line.quad[8]) / 4
				for _, shape in shapes do
					if inside(shape.quad, x, y) then
						error(`a border at {x}, {y} is in a shape`)
					end
				end
			end
		end
	end,
}
