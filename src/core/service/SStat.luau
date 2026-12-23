--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/service/SStat.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an enum whose constants hold state is a table of objects.

-- The numbers a game service keeps for its achievements.
--
-- The translation:
-- - A constant is an object, SStat.unitsDestroyed, with its name and ordinal, since each counts what it hasn't sent yet.
--   SStat.all has them in order.
local Num = require("../java/Num")
local lazy = require("../java/lazy")

local int32 = Num.int32

local SStat = {}
SStat.__index = SStat

export type SStat = any

-- Vars makes a GameService as it loads.
local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

local all: { SStat } = {}

for i, name in
	{
		"unitsDestroyed",
		"attacksWon",
		"pvpsWon",
		"timesLaunched",
		"blocksDestroyed",
		"itemsLaunched",
		"reactorsOverheated",
		"maxUnitActive",
		"unitTypesBuilt",
		"unitsBuilt",
		"bossesDefeated",
		"maxPlayersServer",
		"mapsMade",
		"mapsPublished",
		"maxWavesSurvived",
		"blocksBuilt",
		"maxProduction",
		"sectorsControlled",
		"schematicsCreated",
		"bouldersDeconstructed",
		"totalCampaignItems",
	}
do
	local stat = setmetatable({
		name = name,
		ordinal = i - 1,
		-- Increments that have not been sent to the game service yet.
		pending = 0,
		-- Achievements that depend on this stat. Lazily initialized.
		linked = nil :: { any }?,
	}, SStat)
	table.insert(all, stat);
	(SStat :: any)[name] = stat
end

SStat.all = all

function SStat.get(self: SStat): number
	return int32(vars().service:getStat(self.name, 0) + self.pending)
end

function SStat.max(self: SStat, amount: number)
	if amount > self:get() then
		self:set(amount)
	end
end

local function checkAchievements(self: SStat)
	if self.linked == nil then
		local linked = {}
		for _, achievement in (require :: any)("./Achievement").all do
			if achievement:stat() == self then
				table.insert(linked, achievement)
			end
		end
		self.linked = linked
	end

	for _, achievement in self.linked do
		achievement:checkCompletion()
	end
end

function SStat.set(self: SStat, amount: number)
	self.pending = 0
	local service = vars().service
	service:setStat(self.name, amount)
	service:storeStats()
	checkAchievements(self)
end

-- Queues an increment, of 1 unless told. This does not call into the game service; the value is sent on the next
-- flushAll().
function SStat.add(self: SStat, amount: number?)
	self.pending = int32(self.pending + (amount or 1))
end

-- Sends any queued increments to the game service.
function SStat.flush(self: SStat)
	if self.pending ~= 0 then
		self:set(self:get())
	end
end

function SStat.flushAll()
	for _, stat in all do
		stat:flush()
	end
end

return SStat :: any
