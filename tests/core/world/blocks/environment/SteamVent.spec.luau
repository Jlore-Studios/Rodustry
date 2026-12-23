--!strict
-- Rodustry: original file (GPL-3.0).
-- SteamVent and Cliff (src/core/world/blocks/environment/): the vent's shifted offsets, its steam flag and
-- defaults, and the cliff's split size. EnvironmentDraws.spec holds what they draw to Java's; the content check
-- holds the base game's vents and cliffs after init, but for block/cliff.size, which the port keeps as cliffSize.

local assert = require("../../../../assert")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local Cliff = require("../../../../../src/core/world/blocks/environment/Cliff")
local drawn = require("../../../../drawn")
local EnumSet = require("../../../../../src/core/arc/struct/EnumSet")
local Floor = require("../../../../../src/core/world/blocks/environment/Floor")
local Fx = require("../../../../../src/core/content/Fx")
local Pal = require("../../../../../src/core/graphics/Pal")
local SteamVent = require("../../../../../src/core/world/blocks/environment/SteamVent")
local Tile = require("../../../../../src/core/world/Tile")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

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

	["a vent draws its parent floor, and steams only where the nine tiles are vents"] = function()
		setup()
		Vars.content:createBaseContent()
		local vent = SteamVent.new("test-vent")
		vent.variants = 0
		local floor = Floor.new("test-stone", 0)
		vent.parent = floor
		local delta = Time.delta
		assert.equal(
			drawn.drawnBy({ "test-stone", "test-vent" }, function()
				local air = drawn.tileOf():block()
				for x = 0, 7 do
					for y = 0, 7 do
						Vars.world.tiles:set(x, y, Tile.new(x, y, if x < 3 and y < 3 then vent else floor, air, air))
					end
				end
				local corner, other = Vars.world.tiles:get(2, 2), Vars.world.tiles:get(1, 1)
				floor:load()
				vent:load()
				vent:drawMain(corner)
				vent:drawMain(other)
				assert.equal(vent:updateRender(corner), true)
				assert.equal(vent:updateRender(other), false)
				local state = Floor.UpdateRenderState.new(corner, vent)
				vent:renderUpdate(state)
				assert.equal(state.data, delta, "it counts the ticks since it last steamed")
			end),
			{ "test-stone", "test-vent", "test-stone" }
		)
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
		assert.equal(
			drawn.drawnBy({ "cliffmask255" }, function()
				cliff:load()
				local tile: any = drawn.tileOf(Floor.new("stone"), nil, cliff)
				tile.data = -1
				cliff:drawBase(tile)
			end),
			{ "cliffmask255" },
			"by its byte, from 0 to 255"
		)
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
