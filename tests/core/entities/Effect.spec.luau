--!strict
-- Rodustry: original file (GPL-3.0).
-- Effect (src/core/entities/Effect.luau): the data, the builders, the container and render dispatch; every path
-- that needs the entity, the renderer, the camera, the world or the clock errors.

local assert = require("../../assert")
local Effect = require("../../../src/core/entities/Effect")
local Layer = require("../../../src/core/graphics/Layer")

return {
	["new takes life, clip size and renderer, or life and renderer, or nothing"] = function()
		local seen = {}
		local e = Effect.new(40, 30, function(c)
			table.insert(seen, c)
		end)
		assert.equal(e.id, 0)
		assert.equal(e.lifetime, 40)
		assert.equal(e.clip, 30)
		assert.equal(e.startDelay, 0)
		assert.equal(e.baseRotation, 0)
		assert.equal(e.followParent, true)
		assert.equal(e.rotWithParent, false)
		assert.equal(e.layer, Layer.effect)
		assert.equal(e.layerDuration, 0)
		e:renderContainer("C")
		assert.equal(seen, { "C" })

		local f = Effect.new(40, function(_c) end)
		assert.equal(f.lifetime, 40)
		assert.equal(f.clip, 50)

		local g = Effect.new()
		assert.equal(g.lifetime, 50)
		assert.equal(g.clip, 0)
		assert.equal(g.id, 2)
		assert.equal(#Effect.all, 3)
		assert.equal(Effect.get(0), e)
		assert.equal(Effect.get(2), g)
		assert.equal(Effect.get(3), nil)
		assert.equal(Effect.get(-1), nil)

		-- The ids count up from the first effect, so a later run sees the same ones.
		for _, x in Effect.all do
			assert.truthy(Effect.instanceOf(x))
		end
		assert.truthy(not Effect.instanceOf({}))
	end,

	["the builders return the effect"] = function()
		local e = Effect.new()
		assert.equal(e:setStartDelay(5), e)
		assert.equal(e.startDelay, 5)
		assert.equal(e:setFollowParent(false), e)
		assert.equal(e.followParent, false)
		assert.equal(e:setRotWithParent(true), e)
		assert.equal(e.rotWithParent, true)
		assert.equal(e:setLayer(3), e)
		assert.equal(e.layer, 3)
		assert.equal(e.layerDuration, 0)
		assert.equal(e:setLayer(3, 7), e)
		assert.equal(e.layerDuration, 7)
		assert.equal(e:setBaseRotation(45), e)
		assert.equal(e.baseRotation, 45)
		e:init()
	end,

	["renderContainer runs the renderer"] = function()
		local got = {}
		local e = Effect.new(10, function(c)
			table.insert(got, c)
		end)
		local box = Effect.EffectContainer.new()
		e:renderContainer(box)
		assert.equal(#got, 1)
		assert.equal(got[1], box)
	end,

	["the entity, renderer, world and sound paths error"] = function()
		local e = Effect.new()
		assert.errors(function()
			e:at(1, 2)
		end, "EffectState")
		assert.errors(function()
			e:create(1, 2, 0, nil, nil)
		end, "EffectState")
		assert.errors(function()
			e:shouldCreate()
		end, "not yet ported (Vars.renderer)")
		assert.errors(function()
			e:render(0, nil, 0, 1, 0, 0, 0, nil)
		end, "rendering")
		assert.errors(function()
			e:wrap(nil)
		end, "WrapEffect")
		assert.errors(function()
			Effect.shake(1, 1)
		end, "renderer")
		assert.errors(function()
			Effect.floorDust(1, 2, 3)
		end, "world")
		assert.errors(function()
			Effect.decal(nil, 1, 2, 3)
		end, "rendering")
	end,

	["the container sets, reads back, chains and scales"] = function()
		local box = Effect.EffectContainer.new()
		box:set(4, "red", 10, 40, 90, 1, 2, "D")
		assert.equal(box.id, 4)
		assert.equal(box.color, "red")
		assert.equal(box.time, 10)
		assert.equal(box.lifetime, 40)
		assert.equal(box.rotation, 90)
		assert.equal(box.x, 1)
		assert.equal(box.y, 2)
		assert.equal(box:getData(), "D")
		assert.equal(box:fin(), 0.25)
		assert.equal(box:fout(), 0.75)
		assert.equal(box:fslope(), 0.5)

		assert.equal(box:inner(), box:inner())
		local inner = box:inner()
		assert.truthy(inner ~= box)

		local seen = {}
		box:scaled(20, function(c)
			table.insert(seen, c)
		end)
		assert.equal(#seen, 1)
		assert.equal(seen[1], inner)
		assert.equal(inner.time, 10)
		assert.equal(inner.lifetime, 20)

		local none = {}
		box:scaled(5, function(c)
			table.insert(none, c)
		end)
		assert.equal(none, {})
	end,

	["with a headless server, no effect is created and nothing shakes, and Fx.none is never created"] = function()
		-- Loading Vars and Fx makes every effect, so this runs after the ids are checked (tests run in name order).
		local Vars = require("../../../src/core/Vars")
		local Fx = require("../../../src/core/content/Fx")
		assert.equal(Fx.none:shouldCreate(), false)
		Fx.none:at(1, 2)
		Vars.headless = true
		local e = Effect.new()
		assert.equal(e:shouldCreate(), false)
		e:at(1, 2)
		e:create(1, 2, 0, nil, nil)
		Effect.shake(1, 1, 2, 3)
		Vars.headless = false
	end,
}
