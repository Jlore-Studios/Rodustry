--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/EmptyDataAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: an Ability with nothing of its own, as upstream's.

-- An ability with no behavior of its own, as upstream's empty subclass.
local Ability = require("./Ability")

local EmptyDataAbility = setmetatable({}, Ability)
EmptyDataAbility.__index = EmptyDataAbility

export type EmptyDataAbility = any

function EmptyDataAbility.construct(self: EmptyDataAbility)
	Ability.construct(self)
end

function EmptyDataAbility.new(): EmptyDataAbility
	local self = setmetatable({}, EmptyDataAbility)
	EmptyDataAbility.construct(self)
	return self
end

function EmptyDataAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == EmptyDataAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return EmptyDataAbility
