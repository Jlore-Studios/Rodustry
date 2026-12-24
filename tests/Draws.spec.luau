--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/draws: which sprites share a draw call, by the rules that its lib's head gives.
local assert = require("./assert")
local lib = require("../tools/draws/lib")

local next = 0
-- A part 1 stud wide in a view of 20 by 10 around 0, at a height.
local function part(x: number, y: number, image: string?): any
	next += 1
	return {
		id = next,
		at = { x, y, 0 },
		wide = 1,
		deep = 1,
		clear = if image == nil then 0 else 1,
		moved = false,
		decals = if image == nil then {} else { { order = 1, image = image, clear = 0, cell = { 0, 0, 0.5, 0.25 } } },
		guis = {},
	}
end
local function count(...: any): lib.Count
	return lib.count({ parts = { ... }, view = { 0, 5, 0, 90 } }, 2)
end
local A, B, MADE = "rbxassetid://1", "rbxassetid://2", "made 1"

return {
	["neighbors in height with one image share a call"] = function()
		assert.equal(count(part(0, 1, A), part(1, 2, A), part(2, 3, A)).calls, 1)
		assert.equal(count(part(0, 1, A), part(1, 3, A), part(2, 2, B)).calls, 3, "one between them")
	end,

	["at one height the order they were made in says it, and at best their image"] = function()
		local of = count(part(0, 1, A), part(1, 1, B), part(2, 1, A), part(3, 1, B))
		assert.equal({ of.calls, of.fewest, of.heights, of.images }, { 4, 2, 1, 2 })
	end,

	["solid parts are one call, and a half clear one is one each"] = function()
		local faint, other = part(0, 2), part(0, 3)
		faint.clear, other.clear = 0.5, 0.5
		local of = count(part(0, 1), part(1, 5), faint, other)
		assert.equal({ of.calls, of.solid, of.faint }, { 3, 2, 2 })
	end,

	["labels share calls within their gui only"] = function()
		local function gui(y: number): any
			local one = part(0, y)
			one.clear = 1
			one.guis = {
				{
					{ order = 1, image = A, clear = 0, cell = { 0, 0, 512, 256 } },
					{ order = 2, image = B, clear = 1, cell = { 0, 0, 512, 256 } },
					{ order = 3, image = A, clear = 0, cell = { 0, 0, 512, 256 } },
					{ order = 4, image = B, clear = 0, cell = { 0, 0, 512, 256 } },
				},
			}
			return one
		end
		local of = count(gui(1), gui(2))
		assert.equal({ of.guiCalls, of.calls, of.labels, of.onePage }, { 4, 4, 6, 2 }, "a clear label is none")
	end,

	["a sprite takes room once, on a Decal or on a label"] = function()
		local label = part(0, 1)
		label.clear, label.guis = 1, { { { order = 1, image = A, clear = 0, cell = { 0, 0, 512, 256 } } } }
		local of = count(part(0, 1, A), part(1, 1, A), part(2, 1, B), label, part(0, 1, MADE))
		assert.equal(of.sprites, 2)
		assert.near(of.room, 2 * 516 * 260 / (1024 * 1024), 1e-9)
	end,

	["one page has the uploaded images on it, and none made by the game"] = function()
		assert.equal(count(part(0, 1, A), part(0, 2, B), part(0, 3, MADE), part(0, 4, A)).onePage, 3)
	end,

	["what is beside the view isn't drawn, and what shows nothing is told"] = function()
		local clear = part(0, 2, A)
		clear.decals[1].clear = 1
		local of = count(part(10.4, 1, A), part(10.6, 1, B), clear)
		assert.equal({ of.parts, of.seen, of.nothing }, { 3, 2, 1 })
		assert.near(of.layers, (0.1 + 1) / 200, 1e-9, "only what is in the view covers it")
	end,
}
