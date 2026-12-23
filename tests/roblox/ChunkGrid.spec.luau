--!strict
-- Rodustry: original file (GPL-3.0).
-- The floor's chunks (roblox/client/render/ChunkGrid): what is baked, in what order, and what is dropped.

local assert = require("../assert")
local Assets = require("../../roblox/client/render/Assets")
local ChunkGrid = require("../../roblox/client/render/ChunkGrid")

local SIZE = 240

local function names(chunks: { ChunkGrid.Chunk }): string
	local out = {}
	for _, chunk in chunks do
		table.insert(out, `{chunk.x},{chunk.y}`)
	end
	return table.concat(out, " ")
end

return {
	["what is on the screen is baked once, the nearest first, a few a frame"] = function()
		local grid = ChunkGrid.new(100, 61, 100)
		assert.equal(grid.width, 4)
		assert.equal(grid.height, 3)
		-- Over chunks 0 to 2 across and 0 to 1 up, closest to 1,0.
		local left, bottom, right, top = 100, 10, 600, 300
		local bake, drop = grid:update(left, bottom, right, top, 2)
		assert.equal(names(bake), "1,0 1,1")
		assert.equal(#drop, 0)
		assert.equal(names((grid:update(left, bottom, right, top, 2))), "0,0 2,0")
		assert.equal(names((grid:update(left, bottom, right, top, 9))), "0,1 2,1")
		assert.equal(names((grid:update(left, bottom, right, top, 9))), "")
		-- Past the map there is nothing.
		assert.equal(names((grid:update(-5000, -5000, -4000, -4000, 9))), "")
		assert.equal(names((grid:update(-5000, -5000, 5000, 5000, 99))), "0,2 1,2 2,2 3,0 3,1 3,2")
	end,

	["a changed tile bakes its chunk again, and its neighbor's at an edge"] = function()
		local grid = ChunkGrid.new(90, 90, 100)
		-- The view's middle is at 495, 495: nearest to chunk 2,2 (its center is at 596), then 1,1 (356).
		local all = -10
		grid:markTile(5, 5) -- never seen: nothing to mark
		assert.equal(#grid:update(all, all, 1000, 1000, 99), 9)
		grid:markTile(45, 45)
		assert.equal(names((grid:update(all, all, 1000, 1000, 99))), "1,1")
		grid:markTile(30, 45)
		assert.equal(names((grid:update(all, all, 1000, 1000, 99))), "1,1 0,1")
		grid:markTile(59, 59)
		assert.equal(names((grid:update(all, all, 1000, 1000, 99))), "2,2 2,1 1,2 1,1")
		grid:markTile(0, 0)
		grid:markTile(89, 89)
		assert.equal(names((grid:update(all, all, 1000, 1000, 99))), "2,2 0,0")
		-- One on the map's right edge has no neighbor there, nor one on its top edge.
		grid:markTile(89, 45)
		assert.equal(names((grid:update(all, all, 1000, 1000, 99))), "2,1")
		grid:markTile(45, 89)
		assert.equal(names((grid:update(all, all, 1000, 1000, 99))), "1,2")
		-- The rows and columns on either side of each edge, and the ones past those.
		for _, case in { { 29, 1 }, { 30, 1 }, { 28, 0 }, { 31, 0 } } do
			grid:markTile(case[1], 15)
			assert.equal(#grid:update(all, all, 1000, 1000, 99), case[2] + 1, `column {case[1]}`)
			grid:markTile(15, case[1])
			assert.equal(#grid:update(all, all, 1000, 1000, 99), case[2] + 1, `row {case[1]}`)
		end
		-- One without an image goes before a nearer one that has an old one.
		local other = ChunkGrid.new(90, 30, 100)
		other:update(0, 0, 100, 100, 9)
		other:markTile(15, 15)
		assert.equal(names((other:update(0, 0, SIZE + 20, 100, 1))), "1,0")
		assert.equal(names((other:update(0, 0, SIZE + 20, 100, 1))), "0,0")
	end,

	["a chunk is wanted from half a tile before its first tile to half a tile before the next one's"] = function()
		local function seen(left: number, bottom: number, right: number, top: number): string
			return names((ChunkGrid.new(90, 90, 100):update(left, bottom, right, top, 99)))
		end
		assert.equal(seen(236, 236, 240, 240), "1,1")
		assert.equal(seen(235, 236, 236, 240), "0,1 1,1")
		assert.equal(seen(236, 235, 240, 236), "1,0 1,1")
		assert.equal(seen(300, 300, 475, 475), "1,1")
		assert.equal(seen(300, 300, 476, 475), "1,1 2,1")
		assert.equal(seen(300, 300, 475, 476), "1,1 1,2")
		assert.equal(seen(-300, -300, -5, -5), "")
	end,

	["several over the limit go at once, by when they were seen, then by place"] = function()
		local grid = ChunkGrid.new(90, 90, 9)
		grid:update(0, 0, 700, 700, 99)
		grid:update(300, 300, 310, 310, 99)
		grid.limit = 5
		local _, drop = grid:update(0, 500, 10, 510, 99)
		assert.equal(names(drop), "0,0 1,0 2,0 0,1")
		assert.equal(#grid.baked, 5)
		grid.limit = 1
		_, drop = grid:update(0, 500, 10, 510, 99)
		assert.equal(names(drop), "2,1 1,2 2,2 1,1")
		assert.equal(names(grid.baked), "0,2")
		-- Exactly at the limit nothing goes.
		_, drop = grid:update(0, 0, -50, -50, 99)
		assert.equal(#drop, 0)
	end,

	["over the limit, the longest unseen are dropped, but nothing on the screen"] = function()
		local grid = ChunkGrid.new(300, 30, 2)
		local function look(chunk: number): (string, string)
			local x = chunk * SIZE
			local bake, drop = grid:update(x + 10, 10, x + 100, 100, 9)
			return names(bake), names(drop)
		end
		look(0)
		look(1)
		look(0)
		local bake, drop = look(2)
		assert.equal(bake, "2,0")
		assert.equal(drop, "1,0")
		-- Back to the dropped one: it is baked again.
		bake, drop = look(1)
		assert.equal(bake, "1,0")
		assert.equal(drop, "0,0")
		-- Five on the screen at once: they all stay, and the rest go.
		bake, drop = grid:update(4 * SIZE, 10, 8.5 * SIZE, 100, 9) :: any, nil :: any
		assert.equal(#(bake :: any), 5)
		assert.equal(#grid.baked, 5)
		-- Chunks lie from half a tile before their first tile.
		local x, y = ChunkGrid.center({ x = 1, y = 0, dirty = false, baked = false, seen = 0 })
		assert.equal(x, 356)
		assert.equal(y, 116)
	end,

	["a pack adds images by name, and a later one replaces them"] = function()
		local assets = Assets.new()
		assert.equal(assets:get("duo"), nil)
		assets:add({ duo = { image = "rbxassetid://1", width = 32, height = 32 } })
		assets:add({ duo = { image = "rbxassetid://2", width = 64, height = 32 } })
		assert.equal((assets:get("duo") :: any).image, "rbxassetid://2")
		assert.equal(assets.version, 2)
	end,
}
