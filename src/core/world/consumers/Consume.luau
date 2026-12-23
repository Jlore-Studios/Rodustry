--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/Consume.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the field-named builders are optionalBool and updateBool, and update(Building) is updateBuilding.

-- An abstract class that defines a type of resource that a block can consume.
--
-- The translation:
--   - The fields keep their names, which the content dump and Block use (consume.optional, consume.update), so the
--     methods named for them take their parameter's type as a suffix (CLAUDE.md, rule 3): optional(optional, boost)
--     is optionalBool, update(update) is updateBool, and the per-tick hook update(build) is updateBuilding.
--   - multiplier (Floatf<Building>) is a Luau function taking a building. Java's default lambda is one function
--     shared by every instance, as a non-capturing lambda is; the content dump's $lambda entry keeps it.
--   - build(build, table) and display(stats) are empty here, as upstream's are; Arc's Table and Mindustry's Stats
--     aren't ported, and no body here reads them. Subclasses that do (ConsumePower.display) say what they wait for.
local Consume = {}
Consume.__index = Consume

export type Consume = any

-- The default multiplier, which Block puts back where the content dump has its marker.
local function one(_build: any): number
	return 1
end
Consume.one = one

function Consume.construct(self: Consume)
	-- If true, this consumer will not influence consumer validity.
	self.optional = false
	-- If true, this consumer will be displayed as a boost input.
	self.booster = false
	-- If false, this consumer will still be checked, but it will need to updated manually.
	self.update = true
	-- Multiplier for costs. Does not work for power consumers.
	self.multiplier = one
end

function Consume.new(): Consume
	local self = setmetatable({}, Consume)
	Consume.construct(self)
	return self
end

-- Apply extra filters to a block.
function Consume.apply(_self: Consume, _block: any) end

-- optional(optional, boost): the builder, beside the optional field.
function Consume.optionalBool(self: Consume, optional: boolean, boost: boolean): Consume
	self.optional = optional
	self.booster = boost
	return self
end

function Consume.boost(self: Consume): Consume
	return self:optionalBool(true, true)
end

-- update(update): the builder, beside the update field.
function Consume.updateBool(self: Consume, update: boolean): Consume
	self.update = update
	return self
end

-- @return if true, this consumer will be ignored in the consumer list (no updates or valid() checks)
function Consume.ignore(_self: Consume): boolean
	return false
end

function Consume.build(_self: Consume, _build: any, _table: any) end

-- Called when a consumption is triggered manually.
function Consume.trigger(_self: Consume, _build: any) end

-- update(build): the per-tick hook, beside the update field.
function Consume.updateBuilding(_self: Consume, _build: any) end

-- @return [0, 1] efficiency multiplier based on input. Returns 0 if not valid in subclasses. Should return fraction if needs are partially met.
function Consume.efficiency(_self: Consume, _build: any): number
	return 1
end

-- @return multiplier for efficiency - this can be above 1. Will not influence a building's base efficiency value.
function Consume.efficiencyMultiplier(_self: Consume, _build: any): number
	return 1
end

function Consume.display(_self: Consume, _stats: any) end

function Consume.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Consume then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Consume
