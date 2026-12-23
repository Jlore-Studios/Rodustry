--!strict
-- Rodustry: original file (GPL-3.0).
-- What the units lane calls that no lane has ported yet (docs/lanes/units.md, Needs), in one place. The callers are
-- whole: each reads its class here when it runs, Needs.Units.nearby(...), and the call errors "not yet ported" until its
-- lane lands it. Then the class here becomes that lane's module, and nothing else changes.
local function missing(class: string): any
	return setmetatable({}, {
		__index = function(_, method: string): any
			return function()
				error(`not yet ported ({class}.{method})`, 2)
			end
		end,
	})
end

local Needs = {
	-- mindustry.gen.EntityMapping, which the processor generates too, is nil until it lands: map(name), mapInt(id) and
	-- nameMap. Without it a unit type makes no units, and its init makes no example (src/core/type/UnitType.luau).
	EntityMapping = nil :: any,
	-- mindustry.gen.Call, which upstream's annotation processor generates.
	Call = missing("Call"),
	-- mindustry.entities.
	Damage = missing("Damage"),
	Lightning = missing("Lightning"),
	Puddles = missing("Puddles"),
	Units = missing("Units"),
}

return Needs
