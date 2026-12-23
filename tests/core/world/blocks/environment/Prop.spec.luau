--!strict
-- Rodustry: original file (GPL-3.0).
-- The props (src/core/world/blocks/environment/): Prop's breakable defaults, Seaweed's and SeaBush's lobes and
-- timing, StaticProp's cached drawing, and WobbleProp's sway. EnvironmentDraws.spec holds what they draw to Java's.
-- The break sounds are nil, as sounds aren't ported.

local assert = require("../../../../assert")
local drawn = require("../../../../drawn")
local Num = require("../../../../../src/core/java/Num")
local Prop = require("../../../../../src/core/world/blocks/environment/Prop")
local SeaBush = require("../../../../../src/core/world/blocks/environment/SeaBush")
local Seaweed = require("../../../../../src/core/world/blocks/environment/Seaweed")
local StaticProp = require("../../../../../src/core/world/blocks/environment/StaticProp")
local Vars = require("../../../../../src/core/Vars")
local WobbleProp = require("../../../../../src/core/world/blocks/environment/WobbleProp")

local function setup()
	Vars.init()
end

return {
	["a prop breaks as units pass, with no sound yet"] = function()
		setup()
		local rock = Prop.new("rock")
		assert.equal(rock.breakable, true)
		assert.equal(rock.alwaysReplace, true)
		assert.equal(rock.instantDeconstruct, true)
		assert.equal(rock.unitMoveBreakable, true)
		assert.equal(rock.breakSound, nil, "Sounds.rockBreak isn't ported")
		assert.equal(
			drawn.drawnBy({ "rock" }, function()
				rock:load()
				rock:drawBase(drawn.tileOf(nil, nil, rock))
			end),
			{ "rock" }
		)
		rock.variants = 2
		drawn.withAtlas({ "rock1", "rock2" }, function()
			assert.equal(drawn.regionNames(rock:icons()), { "rock1" })
		end)
	end,

	["a static prop draws cached, and seaweed sways without light"] = function()
		setup()
		local static = StaticProp.new("static-rock")
		assert.equal(static.drawDynamic, false)
		assert.equal(static.drawCached, true)
		assert.equal(static.breakable, true, "still a prop")

		local weed = Seaweed.new("seaweed")
		assert.equal(weed.obstructsLight, false)
		assert.equal(
			drawn.drawnBy({ "seaweed" }, function()
				weed:load()
				weed:drawBase(drawn.tileOf(nil, nil, weed))
			end),
			{ "seaweed" }
		)
	end,

	["a sea bush waves seven lobes on a seeded generator"] = function()
		setup()
		local bush = SeaBush.new("seabush")
		assert.equal(bush.lobesMin, 7)
		assert.equal(bush.lobesMax, 7)
		assert.equal(bush.variants, 0)
		assert.equal(bush.obstructsLight, false)
		assert.equal(
			drawn.drawnBy({ "seabush", "seabush-bot", "seabush-center" }, function()
				bush:load()
				bush.botAngle = 0
				bush:drawBase(drawn.tileOf(nil, nil, bush))
			end),
			{ "seabush", "seabush", "seabush", "seabush", "seabush", "seabush", "seabush", "seabush-center" }
		)
	end,

	["a wobble prop sways with its magnitudes, silently"] = function()
		setup()
		local prop = WobbleProp.new("wobble")
		assert.equal(prop.wscl, 25)
		assert.equal(prop.wmag, Num.f32(0.4))
		assert.equal(prop.wtscl, 1)
		assert.equal(prop.wmag2, 1)
		assert.equal(prop.breakSound, nil, "Sounds.plantBreak isn't ported")
		assert.equal(
			drawn.drawnBy({ "wobble" }, function()
				prop:load()
				prop:drawBase(drawn.tileOf(nil, nil, prop))
			end),
			{ "wobble" }
		)
	end,
}
