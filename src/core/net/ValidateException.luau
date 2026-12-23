--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/ValidateException.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: it is a Throwable with a player.

-- Thrown when a client sends invalid information: error(ValidateException.new(player, message), 0).
local Throwable = require("../java/Throwable")

local ValidateException: { [string]: any } = setmetatable({}, Throwable) :: any
ValidateException.__index = ValidateException
ValidateException.__tostring = (Throwable :: any).__tostring

export type ValidateException = Throwable.Throwable & { player: any }

function ValidateException.new(player: any, s: string): ValidateException
	local self: any = Throwable.new("mindustry.net.ValidateException", s)
	self.player = player
	return setmetatable(self, ValidateException) :: any
end

return ValidateException
