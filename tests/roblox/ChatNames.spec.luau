--!strict
-- Rodustry: original file (GPL-3.0).
-- The names in Roblox's chat window (roblox/client/ChatNames).
local assert = require("../assert")
local host = require("./host")
local NameStyles = require("../../src/net/NameStyles")

-- A chat window's client with Ana, Bo and whoever comes later, and what stands before a message.
local function chat(): any
	local world = host.new()
	local self: any = { service = {} }
	self.ana = host.attributed({ UserId = 5, DisplayName = "<Al>", Name = "ana" })
	self.bo = host.attributed({ UserId = 6, DisplayName = "Bo", Name = "bo" })
	local here = { self.ana, self.bo }
	world.services.Players = {
		PlayerAdded = host.signal(),
		GetPlayers = function(): { any }
			return here
		end,
		GetPlayerByUserId = function(_self: any, id: number): any
			for _, player in here do
				if player.UserId == id then
					return player
				end
			end
			return nil
		end,
	}
	function world.makers.TextChatMessageProperties(): any
		return { kind = "properties" }
	end
	self.ChatNames = world.load("roblox/client/ChatNames")
	self.Remotes = world.load("roblox/shared/Remotes")
	function self.enter(player: any)
		table.insert(here, player)
		world.services.Players.PlayerAdded:fire(player)
	end
	function self.before(from: any): any
		local out = self.service.OnIncomingMessage({ TextSource = from, PrefixText = "Al:", Text = "hello" })
		return if out ~= nil then out.PrefixText else nil
	end
	return self
end

return {
	["a title is behind the name, from the first that a player has"] = function()
		local self = chat()
		self.ChatNames.show(self.service, {})
		assert.equal(self.service.OnIncomingMessage, nil)
		self.ana:SetAttribute(self.Remotes.NAME_STYLE, "gold")
		assert.equal(self.service.OnIncomingMessage, nil)
		self.ana:SetAttribute(self.Remotes.TITLE, "V&P")
		local before = '&lt;Al&gt; <font color="#bfbfbf">V&amp;P</font>:'
		assert.equal(self.before({ UserId = 5 }), before)
		assert.equal(self.before({ UserId = 6 }), nil)
		self.ana:SetAttribute(self.Remotes.TITLE, nil)
		assert.equal(self.before({ UserId = 5 }), nil)
		-- One who comes later, with it and before it.
		for _, early in { true, false } do
			self = chat()
			self.ChatNames.show(self.service, {})
			local cy = host.attributed({ UserId = 7, DisplayName = "Cy" })
			if early then
				cy:SetAttribute(self.Remotes.TITLE, "New")
			end
			self.enter(cy)
			cy:SetAttribute(self.Remotes.TITLE, "New")
			assert.equal(self.before({ UserId = 7 }), 'Cy <font color="#bfbfbf">New</font>:')
		end
		-- One who had it before this began, and with a style.
		self = chat()
		self.ana:SetAttribute(self.Remotes.TITLE, "VIP")
		self.ChatNames.show(self.service, {})
		assert.truthy(self.before({ UserId = 5 }))
		self.ana:SetAttribute(self.Remotes.NAME_STYLE, "gold")
		self.ChatNames.show(self.service, NameStyles.check({ gold = { colors = { "ffd700" } } }))
		assert.equal(
			self.before({ UserId = 5 }),
			'<font color="#ffd700">&lt;Al&gt;</font> <font color="#bfbfbf">VIP</font>:'
		)
	end,

	["a player with a style has their name in it, and nothing is touched for the others"] = function()
		local self = chat()
		self.ChatNames.show(self.service, NameStyles.check({ gold = { colors = { "ffd700" } } }))
		assert.equal({ self.before({ UserId = 5 }), self.before(nil), self.before({ UserId = 9 }) }, {})
		self.ana:SetAttribute(self.Remotes.NAME_STYLE, "gold")
		self.bo:SetAttribute(self.Remotes.NAME_STYLE, "none")
		assert.equal(self.before({ UserId = 5 }), '<font color="#ffd700">&lt;Al&gt;</font>:')
		assert.equal(self.before({ UserId = 6 }), nil)
	end,
}
