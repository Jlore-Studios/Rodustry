--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Separator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and setStats; no building or drawer.

-- Extracts a random item from its results (weighted by their amounts) from an input item
-- and an input liquid, one every craftTime ticks.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SeparatorBuild, upstream's inner class, comes with the buildings, and
--     with it the seeded pick and its save pair.
--   - The drawer: DrawDefault (world/draw) isn't ported, so drawer stays nil in a
--     hand-made separator and load, icons and drawPlanRegion error. A content build's
--     dumped drawer replaces it, as PowerGenerator's does.
--   - Stats: the output value's display needs the UI tables, as every StatValue's does.
local Block = require("../../Block")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local Separator = setmetatable({}, Block)
Separator.__index = Separator

export type Separator = any

local function notPorted(what: string): never
	error(`Separator: not yet ported ({what})`, 3)
end

function Separator.construct(self: Separator, name: string)
	Block.construct(self, name)
	self.consItems = nil

	self.results = nil
	self.craftTime = 0

	self.drawer = nil -- new DrawDefault() (world/draw isn't ported)

	self.update = true
	self.solid = true
	self.hasItems = true
	self.hasLiquids = true
	self.sync = true
end

function Separator.new(name: string): Separator
	local self = setmetatable({}, Separator)
	Separator.construct(self, name)
	return self
end

function Separator.setStats(self: Separator)
	self.stats.timePeriod = self.craftTime
	Block.setStats(self)

	local sum = 0
	for _, r in self.results do
		sum += r.amount
	end

	-- The value is a StatValue (a function) over the weighted results; displaying it needs
	-- the UI tables, as every StatValue's does. It captures sum, as upstream's does.
	self.stats:add(Stat.output, function(_table: any)
		local _sum = sum
		notPorted("UI")
	end)
	self.stats:add(Stat.productionTime, Num.f32(self.craftTime / 60), StatUnit.seconds)
end

function Separator.init(self: Separator)
	Block.init(self)
	self.consItems = self:findConsumer(function(c: any): boolean
		return ConsumeItems.instanceOf(c)
	end)
end

function Separator.load(_self: Separator)
	notPorted("drawer")
end

function Separator.drawPlanRegion(_self: Separator, _plan: any, _list: any)
	notPorted("drawer")
end

function Separator.icons(_self: Separator): { any }
	return notPorted("drawer")
end

-- Whether x is a Separator: its class, or a superclass of its class, is Separator.
function Separator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Separator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Separator
