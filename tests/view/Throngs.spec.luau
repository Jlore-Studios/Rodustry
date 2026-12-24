--!strict
-- Rodustry: original file (GPL-3.0).
-- The effects of a crowd (src/view/Throngs): once a view is full of them, few of a kind are at one place, and what is left out comes again as
-- soon as the one that is there ends.
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Effect: any = require("../../src/core/entities/Effect")
local Fx: any = require("../../src/core/content/Fx")
local Groups: any = require("../../src/core/gen/Groups")
local Throngs = require("../../src/view/Throngs")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

-- As if there were so many effects at once.
local function crowd(count: number, run: () -> ())
	local group, time, spares = Groups.effect, Time.time, Effect.spares
	Groups.effect = {
		size = function(): number
			return count
		end,
	}
	Time.time = 1000
	Throngs.reset()
	local ok, why = pcall(run)
	Groups.effect, Time.time, Effect.spares = group, time, spares
	Throngs.reset()
	if not ok then
		error(why, 0)
	end
end

-- How many of ten are made there.
local function made(effect: any, x: number, y: number): number
	local count = 0
	for _ = 1, 10 do
		count += if Throngs.spares(effect, x, y) then 0 else 1
	end
	return count
end

return keep({ Core, Vars }, {
	["the fuller the view, the fewer of a kind at a place"] = function()
		for _, case in
			{ { 0, 10 }, { 250, 10 }, { 251, 3 }, { 450, 3 }, { 451, 2 }, { 700, 2 }, { 701, 1 }, { 5000, 1 } }
		do
			crowd(case[1], function()
				assert.equal(made(Fx.burning, 100, 100), case[2], `{case[1]} effects`)
			end)
		end
	end,

	["another place and another kind have their own"] = function()
		crowd(1000, function()
			assert.equal(made(Fx.burning, 100, 100), 1)
			assert.equal(made(Fx.melting, 100, 100), 1)
			assert.equal(made(Fx.burning, 112, 100), 1)
			assert.equal(made(Fx.burning, 100, 112), 1)
			-- Off the map's edge too.
			assert.equal(made(Fx.burning, -5, 100), 1)
			assert.equal(made(Fx.burning, 5, 100), 1)
			assert.equal(made(Fx.burning, 101, 101), 0)
		end)
	end,

	["a place is free again when the one that is there ends"] = function()
		crowd(1000, function()
			assert.equal(made(Fx.burning, 100, 100), 1)
			Time.time += Fx.burning.lifetime - 1
			assert.equal(made(Fx.burning, 100, 100), 0)
			Time.time += 1
			assert.equal(made(Fx.burning, 100, 100), 1)
		end)
	end,

	["what is kept of an earlier world, whose time was later, holds nothing back"] = function()
		crowd(1000, function()
			Time.time = 90000
			assert.equal(made(Fx.burning, 100, 100), 1)
			Time.time = 10
			assert.equal(made(Fx.burning, 100, 100), 1)
		end)
	end,

	["it stays right over more places than are kept"] = function()
		crowd(1000, function()
			for round = 1, 3 do
				for i = 0, 5999 do
					assert.equal(Throngs.spares(Fx.burning, i % 100 * 12, i // 100 * 12), false)
				end
				for i = 0, 5999, 97 do
					assert.equal(Throngs.spares(Fx.burning, i % 100 * 12, i // 100 * 12), true)
				end
				Time.time += Fx.burning.lifetime
			end
		end)
	end,

	["what happens once is always shown"] = function()
		crowd(5000, function()
			for _, name in
				{
					"dynamicExplosion",
					"massiveExplosion",
					"healWaveMend",
					"chainLightning",
					"placeBlock",
				}
			do
				assert.truthy(Fx[name], name)
				assert.equal(made(Fx[name], 100, 100), 10, name)
			end
		end)
	end,

	["an effect that is left out isn't in the world"] = function()
		local busy = busyworld.new(0, 900, 400)
		local spares = Effect.spares
		local ok, why = pcall(function()
			Core.camera.position:set(360, 360)
			Core.camera:resize(4000, 4000)
			Throngs.reset()
			Effect.spares = Throngs.spares
			local before = Groups.effect:size()
			for _ = 1, 2000 do
				Fx.burning:at(360, 360, 0, Color.white)
			end
			local added = Groups.effect:size() - before
			-- 251 as upstream has them, and three more at the one place.
			assert.truthy(added >= 1 and added <= 254, `{added} effects`)
			for _ = 1, 20 do
				Fx.dynamicExplosion:at(360, 360, 1, Color.white)
			end
			assert.equal(Groups.effect:size() - before - added, 20)
		end)
		Effect.spares = spares
		Throngs.reset()
		busy.close()
		if not ok then
			error(why, 0)
		end
	end,
})
