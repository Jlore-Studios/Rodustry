--!strict
-- Rodustry: original file (GPL-3.0).
-- Publishable's default methods.
local assert = require("../../assert")
local Publishable = require("../../../src/core/type/Publishable")
local Vars = require("../../../src/core/Vars")

return {
	["the defaults: no extra tags, publishable, and on the Workshop only with Steam"] = function()
		local item = {
			getSteamID = function(_self: any): string?
				return "123"
			end,
		}
		assert.equal(Publishable.extraTags(item).size, 0)
		assert.equal(Publishable.prePublish(item), true)
		assert.equal(Publishable.hasSteamID(item), false, "without Steam")
		Vars.steam = true
		local withSteam = Publishable.hasSteamID(item)
		Vars.steam = false
		assert.equal(withSteam, true, "with Steam")
	end,
}
