--!strict
-- Rodustry: original file (GPL-3.0).
-- What is left out while frames are late (roblox/client/Detail): small dust and smoke, by steps, until there is time again.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local host = require("./host")
local ingame = require("./ingame")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local function setup(): (any, any)
	local world = host.new()
	local Detail = world.load("roblox/client/Detail")
	Detail.reset()
	return Detail, require("../../src/core/content/Fx") :: any
end

return keep({ Core, Vars }, {
	["late frames leave out dust, and more of it the later they are"] = function()
		local Detail, Fx = setup()
		local function run(fps: number, seconds: number)
			for _ = 1, fps * seconds do
				Detail.frame(1 / fps)
			end
		end
		-- How many of twelve are made.
		local function made(effect: any): number
			local count = 0
			for _ = 1, 12 do
				count += if Detail.spares(effect) then 0 else 1
			end
			return count
		end
		run(60, 3)
		assert.equal({ Detail.step(), made(Fx.unitLandSmall) }, { 0, 12 })
		run(31, 9)
		assert.equal(Detail.step(), 0)
		run(28, 5)
		assert.equal({ Detail.step(), made(Fx.unitLandSmall), made(Fx.casing1) }, { 1, 6, 6 })
		-- What tells of a hit, a shot or a blast is always there.
		for _, name in { "hitBulletColor", "shootSmall", "flakExplosion", "artilleryTrail", "dynamicExplosion" } do
			assert.equal(made(Fx[name]), 12, name)
		end
		run(20, 5)
		assert.equal({ Detail.step(), made(Fx.shootSmallSmoke) }, { 2, 3 })
		-- It comes back once there is time to spare, not at once.
		run(26, 9)
		assert.equal(Detail.step(), 2)
		run(32, 5)
		assert.equal(Detail.step(), 1)
		run(60, 0.5)
		assert.equal(Detail.step(), 0)
	end,

	["a single long frame, as when a world loads, leaves out nothing"] = function()
		local Detail = setup()
		Detail.frame(5)
		for _ = 1, 10 do
			Detail.frame(1 / 60)
		end
		assert.equal(Detail.step(), 0)
	end,

	["a client in the game has few of a kind at one place once its view is full of them"] = ingame(function()
		local Fx = require("../../src/core/content/Fx") :: any
		local at = Core.camera.position
		local before = Groups.effect:size()
		for _ = 1, 600 do
			Fx.burning:at(at.x, at.y)
		end
		-- As many as upstream makes of a usual fight's, and three more (src/view/Throngs).
		assert.equal(Groups.effect:size(), math.max(before, 251) + 3)
	end),
})
