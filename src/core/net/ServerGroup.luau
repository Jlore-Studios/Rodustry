--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/ServerGroup.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A community's servers, and whether the player hid them or marked them as a favorite.
local Core = require("../arc/Core") :: any

local ServerGroup = {}
ServerGroup.__index = ServerGroup

export type ServerGroup = typeof(setmetatable(
	{} :: { name: string, addresses: { string }, prioritized: boolean },
	ServerGroup
))

function ServerGroup.new(name: string?, addresses: { string }?, prioritized: boolean?): ServerGroup
	return setmetatable({
		name = name :: string,
		addresses = addresses :: { string },
		prioritized = prioritized == true,
	}, ServerGroup)
end

function ServerGroup.hidden(self: ServerGroup): boolean
	return Core.settings:getBool(self:key() .. "-hidden", false)
end

function ServerGroup.favorite(self: ServerGroup): boolean
	return Core.settings:getBool(self:key() .. "-favorite", false)
end

function ServerGroup.setHidden(self: ServerGroup, hidden: boolean)
	Core.settings:put(self:key() .. "-hidden", hidden)
end

function ServerGroup.setFavorite(self: ServerGroup, favorite: boolean)
	Core.settings:put(self:key() .. "-favorite", favorite)
end

function ServerGroup.key(self: ServerGroup): string
	return "server-" .. (if self.name == "" then self.addresses[1] or "" else self.name)
end

return ServerGroup
