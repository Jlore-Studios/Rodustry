--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/service/SStat.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constants share a metatable for their methods.

-- The numbers a game service counts over all of a player's games.
--
-- The translation: a constant is a table with its name, ordinal and own state, whose metatable holds the enum's methods
-- (SStat.blocksBuilt:add()). They are SStat's fields, beside the static flushAll, and SStat.all holds them in order.
local Num = require("../java/Num")

-- The game's service, required here since GameService requires this module.
local function service(): any
	return (require :: any)("./GameService").current()
end

local Methods = {}
Methods.__index = Methods

type Fields = {
	name: string,
	ordinal: number,
	-- Increments that have not been sent to the game service yet.
	pending: number,
	-- Achievements that depend on this stat. Lazily initialized.
	linked: { any }?,
}
export type SStat = typeof(setmetatable({} :: Fields, Methods))

local SStat = {}

local all: { SStat } = {}

local function stat(name: string, ordinal: number): SStat
	local self = setmetatable({ name = name, ordinal = ordinal, pending = 0, linked = nil :: { any }? }, Methods)
	table.insert(all, self)
	return self
end

local function checkAchievements(self: SStat)
	local linked = self.linked
	if linked == nil then
		-- required here: Achievement requires this module
		local Achievement: any = (require :: any)("./Achievement")
		linked = {}
		for _, a in Achievement.all do
			if a:stat() == self then
				table.insert(linked :: { any }, a)
			end
		end
		self.linked = linked
	end

	for _, a in linked :: { any } do
		a:checkCompletion()
	end
end

function Methods.get(self: SStat): number
	return Num.int32(service():getStat(self.name, 0) + self.pending)
end

function Methods.max(self: SStat, amount: number)
	if amount > self:get() then
		self:set(amount)
	end
end

function Methods.set(self: SStat, amount: number)
	self.pending = 0
	service():setStat(self.name, amount)
	service():storeStats()
	checkAchievements(self)
end

-- Queues an increment. This does not call into the game service; the value is sent on the next flushAll().
function Methods.add(self: SStat, amount: number?)
	self.pending = Num.int32(self.pending + (amount or 1))
end

-- Sends any queued increments to the game service.
function Methods.flush(self: SStat)
	if self.pending ~= 0 then
		self:set(self:get())
	end
end

SStat.unitsDestroyed = stat("unitsDestroyed", 0)
SStat.attacksWon = stat("attacksWon", 1)
SStat.pvpsWon = stat("pvpsWon", 2)
SStat.timesLaunched = stat("timesLaunched", 3)
SStat.blocksDestroyed = stat("blocksDestroyed", 4)
SStat.itemsLaunched = stat("itemsLaunched", 5)
SStat.reactorsOverheated = stat("reactorsOverheated", 6)
SStat.maxUnitActive = stat("maxUnitActive", 7)
SStat.unitTypesBuilt = stat("unitTypesBuilt", 8)
SStat.unitsBuilt = stat("unitsBuilt", 9)
SStat.bossesDefeated = stat("bossesDefeated", 10)
SStat.maxPlayersServer = stat("maxPlayersServer", 11)
SStat.mapsMade = stat("mapsMade", 12)
SStat.mapsPublished = stat("mapsPublished", 13)
SStat.maxWavesSurvived = stat("maxWavesSurvived", 14)
SStat.blocksBuilt = stat("blocksBuilt", 15)
SStat.maxProduction = stat("maxProduction", 16)
SStat.sectorsControlled = stat("sectorsControlled", 17)
SStat.schematicsCreated = stat("schematicsCreated", 18)
SStat.bouldersDeconstructed = stat("bouldersDeconstructed", 19)
SStat.totalCampaignItems = stat("totalCampaignItems", 20)

SStat.all = table.freeze(all)

function SStat.flushAll()
	for _, one in SStat.all do
		one:flush()
	end
end

return SStat
