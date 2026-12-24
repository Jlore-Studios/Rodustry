--!strict
-- Rodustry: original file (GPL-3.0).
-- Keeps the clients of a campaign's owners told of it (src/net/CampaignNews.luau): all of it once they are in, and then
-- what has changed. It only reads, so the game is the same whether anyone is told or not.
local CampaignContent = require("../net/CampaignContent")
local CampaignNews = require("../net/CampaignNews")
local Core: any = require("../core/arc/Core")
local Vars: any = require("../core/Vars")

local OwnerNews = {}
OwnerNews.__index = OwnerNews

-- How many updates apart it looks for what has changed, unless an owner has just decided something: half a second.
local EVERY = 30

type Told = { settings: { [string]: any }, saves: string, invaded: { CampaignNews.Place } }

export type OwnerNews = typeof(setmetatable(
	{} :: {
		planets: { any },
		keys: { string },
		-- updates until it looks again
		left: number,
		-- The info of the sector that is played as someone last asked for it (look), instead of what its setting had then.
		looked: { key: string, setting: any, value: any }?,
		-- What each owner's client has, by their connection.
		told: { [any]: Told },
	},
	OwnerNews
))

-- planets are the campaign's. allowed and inTree say what else is (CampaignContent.keys).
function OwnerNews.new(planets: { any }, allowed: (content: any) -> boolean, inTree: (node: any) -> boolean): OwnerNews
	return setmetatable({
		planets = planets,
		keys = CampaignContent.keys(planets, allowed, inTree),
		left = 0,
		looked = nil,
		told = setmetatable({}, { __mode = "k" }) :: any,
	}, OwnerNews)
end

-- A setting that is put anew has another buffer, often with the same in it.
local function same(a: any, b: any): boolean
	return a == b
		or (
			type(a) == "buffer"
			and type(b) == "buffer"
			and buffer.len(a) == buffer.len(b)
			and buffer.tostring(a) == buffer.tostring(b)
		)
end

-- How long it was played, in milliseconds, up to now for the one that is played.
local function playedOf(save: any): number
	if save.outer ~= nil and save.outer.current == save then
		return save.outer:getTotalPlaytime()
	end
	return if save.meta == nil then 0 else save.meta.timePlayed
end

local function savesOf(self: OwnerNews): ({ CampaignNews.Save }, string)
	local saves: { CampaignNews.Save }, names = {}, {}
	for _, planet in self.planets do
		for _, sector in planet.sectors do
			if sector.save ~= nil then
				table.insert(saves, {
					planet = planet.name,
					id = sector.id,
					played = playedOf(sector.save),
				})
				table.insert(names, `{planet.name} {sector.id}`)
			end
		end
	end
	return saves, table.concat(names, ",")
end

-- Has the next update look, whatever the last one did.
function OwnerNews.soon(self: OwnerNews)
	self.left = 0
end

-- Enemies have come to a sector. Upstream's host is told so at once, wherever they play. Whoever is still told all of it
-- sees it there.
function OwnerNews.invasion(self: OwnerNews, sector: any)
	for _, told in self.told do
		table.insert(told.invaded, { planet = sector.planet.name, id = sector.id })
	end
	self.left = 0
end

-- An owner opens the planets' map, which upstream's host sees with what the sector that is played makes and takes in now. Its
-- setting has that as of the last save. Has the next update tell them, and how long it was played.
function OwnerNews.look(self: OwnerNews, con: any)
	local sector, store = Vars.state:getSector(), Core.settings
	local told = self.told[con]
	if sector == nil or told == nil then
		return
	end
	-- What the map points out as new now (PlanetDialog.show), once, and not on each visit. Not what their client hasn't heard of.
	for _, preset in Vars.content:sectors() do
		local new = preset.sector
		if
			preset.planet == sector.planet
			and preset:isUnlocked()
			and new.preset == preset
			and not preset.alwaysUnlocked
			and not new.info.shown
			and preset.requireUnlock
			and not new:hasBase()
			and told.settings[CampaignContent.unlockedKey(preset)] ~= nil
		then
			new.info.shown = true
			new:saveInfo()
		end
	end
	-- As its saveInfo writes it, but the campaign keeps what it had.
	local key = CampaignContent.infoKey(sector)
	local before, modified = store.values:get(key), store.modifiedField
	if before == nil then
		return
	end
	sector:saveInfo()
	self.looked = { key = key, setting = before, value = store.values:get(key) }
	store.values:put(key, before)
	store.modifiedField = modified
	told.saves = ""
	self.left = 0
end

-- Has it tell this owner again what the sectors are. Their client shows a sector's name, its icon and where a pad sends to
-- as soon as they choose it, and the game may have refused that.
function OwnerNews.again(self: OwnerNews, con: any)
	local told = self.told[con]
	if told ~= nil then
		for key in told.settings do
			if CampaignContent.isInfo(key) then
				told.settings[key] = nil
			end
		end
	end
	self.left = 0
end

-- After each update of the game.
function OwnerNews.update(self: OwnerNews, connections: { any })
	self.left -= 1
	if self.left > 0 then
		return
	end
	self.left = EVERY
	local saves: { CampaignNews.Save }?, names = nil, ""
	for _, con in connections do
		-- Those who still load are told once they are in.
		if not con.owner or con.sent == nil or con.player == nil or not con.player:isAdded() then
			continue
		end
		if saves == nil then
			saves, names = savesOf(self)
		end
		local before: Told? = self.told[con]
		local told: Told = before or { settings = {}, saves = "", invaded = {} }
		local values, numbers = Core.settings.values, Core.settings.numberTypes
		local changed: { CampaignNews.Setting }, removed: { string } = {}, {}
		local looked = self.looked
		for _, key in self.keys do
			local value = values:get(key)
			if looked ~= nil and looked.key == key and value == looked.setting then
				value = looked.value
			end
			if value == nil then
				if told.settings[key] ~= nil then
					table.insert(removed, key)
				end
			elseif not same(value, told.settings[key]) then
				table.insert(changed, { key = key, value = value, number = numbers[key] })
			end
			told.settings[key] = value
		end
		local invaded = told.invaded
		if before ~= nil and #changed == 0 and #removed == 0 and #invaded == 0 and told.saves == names then
			continue
		end
		told.saves, told.invaded = names, {}
		self.told[con] = told
		local planets: { string } = {}
		for i, planet in self.planets do
			planets[i] = planet.name
		end
		local packets = CampaignNews.write({
			whole = before == nil,
			planets = planets,
			saves = saves :: { CampaignNews.Save },
			settings = changed,
			removed = removed,
			invaded = invaded,
		})
		for _, contents in packets do
			con:send({ call = "clientBinaryPacketReliable", type = CampaignNews.TYPE, contents = contents }, true)
		end
	end
end

return OwnerNews
