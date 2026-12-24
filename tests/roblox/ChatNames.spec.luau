--!strict
-- Rodustry: original file (GPL-3.0).
-- The names in Roblox's chat window (roblox/client/ChatNames).
local assert = require("../assert")
local host = require("./host")
local NameStyles = require("../../src/net/NameStyles")

return {
	["a player with a style has their name in it, and nothing is touched for the others"] = function()
		local world = host.new()
		local ana = host.attributed({ UserId = 5, DisplayName = "<Al>", Name = "ana" })
		local bo = host.attributed({ UserId = 6, DisplayName = "Bo", Name = "bo" })
		world.services.Players = {
			GetPlayerByUserId = function(_self: any, id: number): any
				return if id == 5 then ana elseif id == 6 then bo else nil
			end,
		}
		function world.makers.TextChatMessageProperties(): any
			return { kind = "properties" }
		end
		local ChatNames = world.load("roblox/client/ChatNames")
		local Remotes = world.load("roblox/shared/Remotes")
		local service: any = {}
		ChatNames.show(service, {})
		assert.equal(service.OnIncomingMessage, nil)
		ChatNames.show(service, NameStyles.check({ gold = { colors = { "ffd700" } } }))
		local function message(from: any): any
			local out = service.OnIncomingMessage({ TextSource = from, PrefixText = "Al:", Text = "hello" })
			return if out ~= nil then out.PrefixText else nil
		end
		assert.equal({ message({ UserId = 5 }), message(nil), message({ UserId = 9 }) }, {})
		ana:SetAttribute(Remotes.NAME_STYLE, "gold")
		bo:SetAttribute(Remotes.NAME_STYLE, "none")
		assert.equal(message({ UserId = 5 }), '<font color="#ffd700">&lt;Al&gt;</font>:')
		assert.equal(message({ UserId = 6 }), nil)
	end,
}
