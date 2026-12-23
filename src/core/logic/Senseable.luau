--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/Senseable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: sense(Content) is senseContent.

-- The interface's default methods: a class that implements Senseable copies the ones it doesn't define.
-- sense(LAccess) has none: a class that implements Senseable defines it.
local Senseable = {}

-- What senseObject returns for a sensor the object has nothing for, compared by identity.
Senseable.noSensed = table.freeze({})

function Senseable.senseContent(_self: any, _content: any): number
	return 0
end

function Senseable.senseObject(_self: any, _sensor: any): any
	return Senseable.noSensed
end

-- Java's `x instanceof Senseable`: a class that implements it has senseObject, its own or this module's.
function Senseable.instanceOf(x: any): boolean
	return type(x) == "table" and type(x.senseObject) == "function"
end

return table.freeze(Senseable)
