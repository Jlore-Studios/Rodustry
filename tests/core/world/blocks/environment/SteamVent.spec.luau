--!strict
-- Rodustry: original file (GPL-3.0).
-- SteamVent and Cliff (src/core/world/blocks/environment/): the vent's shifted offsets, its steam flag and
-- defaults, and the cliff's split size. World, Tile and rendering paths error "not yet ported"; the content check
-- holds the base game's vents and cliffs after init, but for block/cliff.size, which the port keeps as cliffSize.

local assert = require("../../../../assert")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local Cliff = require("../../../../../src/core/world/blocks/environment/Cliff")
local EnumSet = require("../../../../../src/core/arc/struct/EnumSet")
local Fx = require("../../../../../src/core/content/Fx")
local Pal = require("../../../../../src/core/graphics/Pal")
local SteamVent = require("../../../../../src/core/world/blocks/environment/SteamVent")
local Vars = require("../../../../../src/core/Vars")

local function setup()
	Vars.init()
end

return {
	["the vent's offsets shift by (-1, -1), as Java's static block does"] = function()
		setup()
		local points = {}
		for _, p in SteamVent.offsets do
			table.insert(points, `{p.x},{p.y}`)
		end
		assert.equal(points, {
			"-1,-1",
			"0,-1",
			"0,0",
			"-1,0",
			"-2,0",
			"-2,-1",
			"-2,-2",
			"-1,-2",
			"0,-2",
		})
	end,

	["a vent steams from its floor, flagged for vent condensers"] = function()
		setup()
		local vent = SteamVent.new("stone-vent")
		assert.equal(vent.variants, 2)
		assert.equal(vent.effect, Fx.ventSteam)
		assert.equal(vent.effectColor, Pal.vent)
		assert.equal(vent.effectSpacing, 15)
		assert.equal(vent.flags, EnumSet.of(BlockFlag.steamVent))
	end,

	["a vent's centre is where its floor fills the 3x3 around it"] = function()
		setup()
		local vent = SteamVent.new("stone-vent")
		local tiles: { [number]: any } = {}
		local before = Vars.world
		Vars.world = {
			tile = function(_self: any, x: number, y: number): any
				return tiles[x + y * 100]
			end,
		} :: any
		for x = 0, 6 do
			for y = 0, 4 do
				tiles[x + y * 100] = {
					x = x,
					y = y,
					floor = function(_self: any): any
						return if x <= 5 and y <= 3 then vent else nil
					end,
					nearby = function(_self: any, dx: number, dy: number): any
						return tiles[x + dx + (y + dy) * 100]
					end,
				}
			end
		end
		local ok, err = pcall(function()
			for x = 0, 5 do
				for y = 0, 3 do
					local tile = tiles[x + y * 100]
					local centre = x >= 1 and x <= 4 and y >= 1 and y <= 2
					assert.equal(vent:isCenterVent(tile), centre, `centre at {x}, {y}`)
					assert.equal(vent:shouldIndex(tile), centre, `indexed at {x}, {y}`)
					-- Seen from the top right tile of the nine.
					assert.equal(vent:checkAdjacent(tile), x >= 2 and y >= 2, `adjacent at {x}, {y}`)
					assert.equal(vent:updateRender(tile), x >= 2 and y >= 2)
				end
			end
		end)
		Vars.world = before
		if not ok then
			error(err, 0)
		end
	end,

	["rendering errors not yet ported"] = function()
		setup()
		local vent = SteamVent.new("stone-vent")
		assert.errors(function()
			vent:drawMain(nil)
		end, "SteamVent: not yet ported (rendering)")
		assert.errors(function()
			vent:renderUpdate(nil)
		end, "SteamVent: not yet ported (rendering)")
	end,

	["a cliff is a wall the generator places, eleven units of its own size"] = function()
		setup()
		local cliff = Cliff.new("cliff")
		assert.equal(cliff.cliffSize, 11)
		assert.equal(cliff.size, 1, "Block's size until init swaps the dump's in")
		assert.equal(cliff.breakable, false)
		assert.equal(cliff.alwaysReplace, false)
		assert.equal(cliff.solid, true)
		assert.equal(cliff.fillsTile, false)
		assert.equal(cliff.hasShadow, false)
		assert.errors(function()
			cliff:drawBase(nil)
		end, "Cliff: not yet ported (rendering)")
		assert.errors(function()
			cliff:minimapColor(nil)
		end, "Cliff: not yet ported (Tile)")
	end,

	["Cliff.init swaps the dump's two sizes into place"] = function()
		setup()
		local cliff = Cliff.new("cliff")
		cliff.size = 11
		rawset(cliff, "size@mindustry.world.Block", 1)
		cliff:init()
		assert.equal(cliff.size, 1, "Block's methods read Block's size")
		assert.equal(cliff.cliffSize, 11, "Cliff's own size is kept")
		assert.equal(rawget(cliff, "size@mindustry.world.Block"), 1, "the dump's key keeps its value")

		local modded = Cliff.new("modded")
		modded.size = 7
		rawset(modded, "size@mindustry.world.Block", 1)
		modded:init()
		assert.equal(modded.size, 1)
		assert.equal(modded.cliffSize, 7, "Cliff's own size survives, whatever it is")

		local bare = Cliff.new("bare")
		bare:init()
		assert.equal(bare.size, 1)
		assert.equal(bare.cliffSize, 11)
	end,
}
