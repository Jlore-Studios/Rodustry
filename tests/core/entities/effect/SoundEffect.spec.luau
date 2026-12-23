--!strict
-- Rodustry: original file (GPL-3.0).
-- SoundEffect (src/core/entities/effect/SoundEffect.luau): the effect it makes, its delay, and its sound.
local assert = require("../../../assert")
local Color = require("../../../../src/core/arc/graphics/Color")
local Effect = require("../../../../src/core/entities/Effect")
local SoundEffect = require("../../../../src/core/entities/effect/SoundEffect")
local Sounds = require("../../../../src/core/gen/Sounds")
local sounds = require("../../../sounds")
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
		local silent = sounds.heard(function()
			SoundEffect.new(Sounds.shootDuo, inner):create(1, 2, 3, Color.white, nil)
		end)
		assert.equal(silent, {} :: { sounds.Heard })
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

	["plays its sound where it is, at once or after the delay"] = function()
		local inner = Effect.new(10)
		local e = SoundEffect.new(Sounds.shootDuo, inner)
		e.minPitch, e.maxPitch, e.minVolume, e.maxVolume = 2, 2, 0.5, 0.5
		local want: { sounds.Heard } = { { "shootDuo", 1, 2, 2, 0.5 } }
		assert.equal(
			sounds.heard(function()
				assert.equal(#create(e), 1)
			end),
			want
		)
		local delta = Time.delta
		Time.clear()
		local heard = sounds.heard(function()
			e:setStartDelay(5)
			assert.equal(#create(e), 1)
			Time.delta = 4
			Time.update()
			assert.equal(Time.getRuns()[1] ~= nil, true, "not yet")
			Time.delta = 10
			Time.update()
		end)
		Time.delta = delta
		Time.clear()
		assert.equal(heard, want)
	end,
}
