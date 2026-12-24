--!strict
-- Rodustry: original file (GPL-3.0).
-- What a campaign's server says to everyone is for the clients: it has no chat of its own to show it in. A vote to kick
-- somebody says something as it begins, with each voice and as it ends, half a minute later in the game's own time.
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

-- Ana's campaign, with two guests, one of whom wants the other out. Returns the world and what says something for a player.
local function voted(): (any, (id: string, message: string) -> { any })
	local world = hostcampaign.create()
	world:join({ id = "a", name = "Ana", owner = true })
	world:join({ id = "b", name = "Ben" })
	world:join({ id = "c", name = "Cleo" })
	-- Nobody chats in the moment in which they join.
	world:step(120)
	local function say(id: string, message: string): { any }
		return { world:apply(id, { type = "sendChatMessage", message = message }) }
	end
	assert.equal(say("b", "/votekick Cleo dull"), { true })
	assert.truthy(Vars.netServer.currentlyKicking ~= nil, "the vote is on")
	return world, say
end

return keep({ Core, Vars, FileSystem }, {
	["a vote to kick somebody out of a campaign passes"] = hostcampaign.closing(function()
		local world, say = voted()
		assert.equal(say("a", "/vote y"), { true })
		world:step(2)
		local left = {}
		for _, event in hostcampaign.events(world, "left") do
			table.insert(left, event.player)
		end
		assert.equal(left, { "c" })
		assert.equal(Vars.netServer.currentlyKicking, nil)
	end),

	["a vote that nobody joins ends by itself, and the campaign goes on"] = hostcampaign.closing(function()
		local world = voted()
		world:step(Vars.netServer.voteDuration * 60 + 60)
		assert.equal(Vars.netServer.currentlyKicking, nil)
		assert.equal(#world:players(), 3)
	end),
})
