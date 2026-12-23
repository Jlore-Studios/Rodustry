--!strict
-- Rodustry: original file (GPL-3.0).
-- SoundEffect (src/core/entities/effect/SoundEffect.luau): the effect it makes, its delay, and that playing a sound
-- isn't ported.
local assert = require("../../../assert")
local Color = require("../../../../src/core/arc/graphics/Color")
local Effect = require("../../../../src/core/entities/Effect")
local SoundEffect = require("../../../../src/core/entities/effect/SoundEffect")
local Time = require("../../../../src/core/arc/util/Time")

-- Creates effect at 1, 2 as a listener hears it (Effect.listener).
local function create(effect: any): { any }
	local heard: { any } = {}
	Effect.listener = {
		create = function(e: any, x: number, y: number, rotation: number, _color: any, data: any)
			table.insert(heard, { e, x, y, rotation, data } :: { any })
		end,
	}
	local ok, message = pcall(effect.create, effect, 1, 2, 3, Color.white, "data")
	Effect.listener = nil
	return if ok then heard else { message }
end

return {
	["creates its effect, silent without a sound"] = function()
		local inner = Effect.new(10)
		assert.equal(create(SoundEffect.new(nil, inner)), { { inner, 1, 2, 3, "data" } :: { any } })
		-- Without a view nothing is created, sound or not.
		SoundEffect.new({}, inner):create(1, 2, 3, Color.white, nil)
	end,

	["takes its effect's delay, unless it has one"] = function()
		local inner = Effect.new(10):setStartDelay(7)
		local e = SoundEffect.new(nil, inner)
		e:init()
		assert.equal(e.startDelay, 7)
		e:setStartDelay(3)
		e:init()
		assert.equal(e.startDelay, 3)
	end,

	["a sound isn't ported, at once or after the delay"] = function()
		local inner = Effect.new(10)
		assert.truthy(
			string.find(create(SoundEffect.new({}, inner))[1], "not yet ported (arc.audio.Sound)", 1, true) ~= nil
		)
		local delta = Time.delta
		Time.clear()
		assert.equal(#create(SoundEffect.new({}, inner):setStartDelay(5)), 1)
		Time.delta = 10
		assert.errors(Time.update, "not yet ported (arc.audio.Sound)")
		Time.delta = delta
		Time.clear()
	end,
}
