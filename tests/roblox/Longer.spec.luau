--!strict
-- Rodustry: original file (GPL-3.0).
-- When a frame of a slow client's game may hold more time than upstream's (roblox/client/Longer).
local Vars = require("../../src/core/Vars") :: any
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")

-- The module on a client that is in a server's game, or isn't, and Pace.
local function setup(client: boolean): (any, any)
	local world = host.new()
	Vars.net = {
		client = function(): boolean
			return client
		end,
	}
	local Longer = world.load("roblox/client/Longer")
	Longer.reset()
	return Longer, world.load("roblox/client/Pace")
end

return keep({ Vars }, {
	["frames that come too far apart may hold all that went by, until they come sooner again"] = function()
		local Longer, Pace = setup(true)
		assert.equal(Longer.longest(), Pace.LONGEST)
		for _, step in
			{
				{ 0.02, false },
				{ 0.04, false },
				{ 0.05, true },
				{ 0.2, true },
				{ 0.04, true },
				{ 0.03, false },
				{ 0.04, false },
			}
		do
			Longer.frame(step[1])
			assert.equal(Longer.longest(), if step[2] then Longer.LONGEST else Pace.LONGEST, `{step[1]} s apart`)
		end
		-- Before Pace.LONGEST, since they aren't all alike.
		assert.truthy(Longer.LONGEST > 3 * Pace.LONGEST)
	end,

	["never in a world of one's own, nor in the one after a server's"] = function()
		local Longer, Pace = setup(false)
		Longer.frame(0.3)
		assert.equal(Longer.longest(), Pace.LONGEST)
		local other = setup(true)
		other.frame(0.3)
		assert.equal(other.longest(), other.LONGEST)
		Vars.net.client = function(): boolean
			return false
		end
		other.frame(0.3)
		assert.equal(other.longest(), Pace.LONGEST)
	end,
})
