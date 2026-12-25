--!strict
-- Rodustry: original file (GPL-3.0).
-- Building.findClosestEdge measures in place: it finds the tile that upstream's loop finds, which asks dst2 for each.
local assert = require("../../assert")
local Api = require("../../../src/api")
local Edges: any = require("../../../src/core/world/Edges")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Tile: any = require("../../../src/core/world/Tile")
local Vars: any = require("../../../src/core/Vars")
local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")

-- As upstream has it.
local function plain(build: any, to: any, solid: (any) -> boolean): any
	local best: any, mindst = nil, 0
	for _, point in Edges.getEdges(build.block.size) do
		local other = Vars.world:tile(build.tile.x + point.x, build.tile.y + point.y)
		if other ~= nil and not solid(other) and (best == nil or to:dst2(other) < mindst) then
			best = other
			mindst = other:dst2(to)
		end
	end
	return best
end

return {
	["the nearest edge that isn't solid, for blocks of any size and from anywhere"] = function()
		local rand = Rand.new(5)
		local blocks: { any } = {
			{ block = "core-shard", x = 10, y = 10, team = "sharded" },
			{ block = "core-nucleus", x = 25, y = 12, team = "crux" },
			-- at the side of the map, where some edges aren't
			{ block = "container", x = 1, y = 1, team = "sharded" },
			{ block = "router", x = 0, y = 20, team = "sharded" },
		}
		for _ = 1, 60 do
			local x, y = 5 + rand:randomInt(28), 5 + rand:randomInt(14)
			if
				math.max(math.abs(x - 10), math.abs(y - 10)) > 1
				and math.max(math.abs(x - 25), math.abs(y - 12)) > 3
			then
				table.insert(blocks, { block = "copper-wall", x = x, y = y, team = "sharded" })
			end
		end
		-- a block whose middle is between two tiles, so that where it is drawn differs from where it is
		table.insert(blocks, { block = "scrap-wall-large", x = 12, y = 8, team = "sharded" })
		local world =
			Api.createWorld({ map = { width = 36, height = 24, blocks = blocks }, mode = "sandbox", seed = 1 })
		local ok, err = pcall(function()
			local function never(): boolean
				return false
			end
			local found = 0
			for _, at in { { 10, 10 }, { 25, 12 }, { 1, 1 }, { 0, 20 }, { 12, 8 } } do
				local build = Vars.world:build(at[1], at[2])
				for i = 1, 200 do
					-- half of them on the grid, where two edges are as near
					local x, y = rand:random(-40, 320), rand:random(-40, 220)
					local to = if i % 2 == 0 then Vec2.new(x, y) else Vec2.new(x // 4 * 4, y // 4 * 4)
					for _, solid in { Tile.solid, never } do
						local tile = plain(build, to, solid)
						assert.truthy(rawequal(build:findClosestEdge(to, solid), tile), `{at[1]},{at[2]} from {to}`)
						found += if tile == nil then 0 else 1
					end
				end
				-- and from another building's or a tile's place
				local tile = Vars.world:tile(20, 20)
				assert.truthy(rawequal(build:findClosestEdge(tile, never), plain(build, tile, never)))
			end
			assert.truthy(found > 1500, `{found}`)
			assert.equal(Vars.world:build(10, 10):findClosestEdge(nil, never), nil)
		end)
		world:close()
		assert.truthy(ok, err)
	end,
}
