--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/mirror takes for seen (tools/mirror/seen.luau): a round sprite is as wide as it is however it is turned, so one that a unit's kept
-- picture turns is out of the view where the same one is that upstream draws straight.
local assert = require("../assert")
local DrawList: any = require("../../src/view/DrawList")
local seen = require("../../tools/mirror/seen")

local VIEW = { 0, 0, 100, 100 }

-- A list with one sprite, 20 by 20 at this place.
local function list(name: string, x: number, y: number, turn: number): any
	local texture = { name = name }
	local region = { texture = texture, u = 0, v = 0, u2 = 1, v2 = 1, width = 80, height = 80 }
	local one = DrawList.new()
	one:begin()
	one:draw(region, x - 10, y - 10, 10, 10, 20, 20, turn)
	one:finish()
	return one
end

local function count(name: string, x: number, y: number, turn: number): number
	local n = 0
	for _, all in seen.of(list(name, x, y, turn), VIEW, { blocks = {}, fog = {} }) do
		n += #all
	end
	return n
end

return {
	["a circle that ends beside the view isn't in it, however it is turned"] = function()
		for _, turn in { 0, 30, 45, 300 } do
			assert.equal(count("circle-shadow", 50, 112, turn), 0, `{turn}`)
			assert.equal(count("circle-shadow", 50, 108, turn), 1, `{turn}`)
		end
		-- a square one's corner may be
		assert.equal(count("square-shadow", 50, 112, 45), 1)
		assert.equal(count("square-shadow", 50, 112, 0), 0)
	end,

	["so a kept one and one drawn from nothing are the same in view and beside it"] = function()
		for _, y in { 108, 112 } do
			local out = {}
			local renderer = { blocks = {}, fog = {} }
			seen.compare(
				seen.of(list("circle-shadow", 50, y, 330), VIEW, renderer),
				seen.of(list("circle-shadow", 50, y, 0), VIEW, renderer),
				out
			)
			assert.equal(out, {})
		end
	end,
}
