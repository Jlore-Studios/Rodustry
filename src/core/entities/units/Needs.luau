--!strict
-- Rodustry: original file (GPL-3.0).
-- The classes the units lane calls that need its own modules back, or that no lane has ported yet (docs/lanes/units.md,
-- Needs), in one place. The callers read each here when they run, Needs.Units.nearby(...): a ported class is required
-- then, and a call to one that isn't errors "not yet ported" until its lane lands it.
local function missing(class: string): any
	return setmetatable({}, {
		__index = function(_, method: string): any
			return function()
				error(`not yet ported ({class}.{method})`, 2)
			end
		end,
	})
end

-- A ported class, required at the first call: it may be loading what asks for it, and a require can't run in __index.
local function ported(class: string, load: () -> any): any
	return setmetatable({}, {
		__index = function(self: any, method: string): any
			local function call(...: any): ...any
				local found = load()[method]
				if found == nil then
					error(`{class} has no {method}`, 2)
				end
				self[method] = found
				return found(...)
			end
			return call
		end,
	})
end

local Needs = {
	-- mindustry.gen.EntityMapping, which the processor generates too, is nil until it lands: map(name), mapInt(id) and
	-- nameMap. Without it a unit type makes no units, and its init makes no example (src/core/type/UnitType.luau).
	EntityMapping = nil :: any,
	-- mindustry.gen.Call, which upstream's annotation processor generates.
	Call = ported("Call", function()
		return (require :: any)("../../gen/Call")
	end),
	-- mindustry.entities.
	Damage = ported("Damage", function()
		return (require :: any)("../Damage")
	end),
	Lightning = missing("Lightning"),
	Puddles = ported("Puddles", function()
		return (require :: any)("../Puddles")
	end),
	Units = ported("Units", function()
		return (require :: any)("../Units")
	end),
}

return Needs
