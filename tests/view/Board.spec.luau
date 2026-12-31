--!strict
-- Rodustry: original file (GPL-3.0).
-- Who stands on the board (Board): all that is drawn, and for a while what is only out of sight, so that a camera that zooms in and out again changes
-- nothing on it.
local assert = require("../assert")
local Board = require("../../src/view/Board") :: any

local REGIONS = { {}, {}, {}, {} }

-- Belts in a row, 8 units apart around 0. draw says from which to which.
local function setup(): any
	local self: any = { board = Board.new(), belts = {}, clock = 0 }
	for n = -20, 20 do
		self.belts[n] = {}
	end
	-- A picture of those in a box so far to either side of `middle` and, as in the game, a tile farther, without those in `gone`. Returns how many joined
	-- and left, and who is on it.
	function self.draw(reach: number, gone: { [number]: boolean }?, middle: number?): (number, number)
		local center = middle or 0
		local board = self.board
		self.clock += 1
		if self.boxed ~= false then
			board.box = { center - reach, -10, center + reach, 10 }
		end
		for n = -20, 20 do
			local x = n * 8
			if math.abs(x - center) - 12 >= reach or gone ~= nil and gone[n] then
				continue
			end
			local member = self.belts[n].standing
			if member ~= nil and member.group ~= nil then
				member.turn, member.group.turn, member.group.frame = board.turn, board.turn, self.clock % 4
			else
				assert.truthy(board:join(self.belts[n], REGIONS, 1, self.clock % 4, x, 0, 8, 8, 0))
			end
		end
		board:sweep()
		local group = board.step.groups[1]
		local changes = #group.ops
		board:next()
		return changes, #group.members
	end
	return self
end

return {
	["a camera that zooms in and out again has nobody join or leave"] = function()
		local set = setup()
		assert.equal({ set.draw(160) }, { 41, 41 })
		for _ = 1, 10 do
			for _, reach in { 120, 80, 40, 40, 80, 120, 160 } do
				assert.equal({ set.draw(reach) }, { 0, 41 }, `{reach}`)
			end
		end
	end,

	["who isn't drawn in sight leaves at once, also one that went while nobody saw it"] = function()
		local set = setup()
		set.draw(160)
		assert.equal({ set.draw(160, { [3] = true }) }, { 1, 40 })
		-- Out of sight they are still there. As the camera comes back, the one that is gone isn't seen for a picture.
		assert.equal({ set.draw(40, { [3] = true, [15] = true }) }, { 0, 40 })
		assert.equal({ set.draw(100, { [3] = true, [15] = true }) }, { 0, 40 })
		-- As soon as any of it would be.
		assert.equal({ set.draw(117, { [3] = true, [15] = true }) }, { 1, 39 })
	end,

	["what a camera flies away from leaves at once"] = function()
		local set = setup()
		set.draw(40, nil, -120)
		for x = -119, 120 do
			local _, count = set.draw(40, nil, x)
			-- 80 units of belts, and a tile more to each side.
			assert.truthy(count <= 13, `{count} at {x}`)
		end
	end,

	["who stays out of sight leaves after a while"] = function()
		local set = setup()
		set.draw(160)
		local left = nil
		for n = 1, 200 do
			local _, count = set.draw(40)
			if count < 41 and left == nil then
				left = n
				-- Those within 52 units.
				assert.equal(count, 13)
			end
		end
		assert.truthy(left ~= nil and left >= 60 and left <= 120, `after {left} pictures`)
	end,

	["without a box, who isn't drawn leaves"] = function()
		local set = setup()
		set.boxed = false
		set.draw(160)
		assert.equal({ set.draw(40) }, { 28, 13 })
	end,
}
