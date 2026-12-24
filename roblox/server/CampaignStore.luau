--!strict
-- Rodustry: original file (GPL-3.0).
-- Where a campaign is between servers (Campaign, docs/API.md, "A campaign's server"). A campaign store is any table with these
-- two functions; this one, the default, is a Roblox data store.
--
-- A key of a data store holds 4 MB, and a campaign with many large sectors is more. So its bytes are in parts, a key each,
-- "campaign_<id>/<number>/<part>", and the key "campaign_<id>" says which number is the newest. A save writes parts of a new
-- number, then says so there, and then removes the old ones: whatever stops it halfway, the last whole save is there.
--
-- One server plays a campaign at a time. The one that has loaded it holds it until it lets go, or hasn't been heard of for
-- a while: it has crashed. Until then the next one can't load it.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Base64Coder = require(arc:WaitForChild("util"):WaitForChild("serialization"):WaitForChild("Base64Coder")) :: any
local Store = require("./Store")

local CampaignStore = {}
CampaignStore.__index = CampaignStore

-- Both yield, and error when it can't be done now.
export type Interface = {
	-- The campaign as it was saved last, or nil if there is none yet. This server holds it from now on. Errors if another
	-- one does.
	load: (self: any) -> buffer?,
	-- Saves it, or with nil says that it is as it was saved last, and lets go of it if the server is done with it. It is
	-- called every two minutes at least. Returns false if another server holds it.
	save: (self: any, state: buffer?, leaving: boolean) -> boolean,
}

type Parts = { number: number, count: number }

-- What is under the campaign's own key.
type Saved = {
	version: number,
	-- The server that holds it, and when it was last heard of, in seconds since 1970.
	holder: string?,
	at: number,
	-- The newest save, and how many characters it has.
	state: { number: number, count: number, size: number }?,
	-- The number of the next one, and those whose parts may still be there.
	next: number,
	loose: { Parts },
}

CampaignStore.NAME = "RodustryCampaigns"
-- The characters in a part: a key takes 4,194,304, with JSON's marks.
CampaignStore.PART = 4000000
-- How often a server looks whether another has let go, and how many seconds apart.
CampaignStore.TRIES, CampaignStore.WAIT = 6, 2
-- The seconds after which a server that wasn't heard of holds nothing any more. Longer than twice Campaign.EVERY.
CampaignStore.HELD = 300
-- How often one part is read before it can't be, and how often Roblox may fail to answer whether a campaign is free.
CampaignStore.READS = 3

export type CampaignStore = typeof(setmetatable(
	{} :: {
		data: any,
		key: string,
		server: string,
		wait: (seconds: number) -> (),
		-- The time in seconds since 1970, the same on every server.
		time: () -> number,
		-- Numbers whose parts are gone.
		removed: { [number]: boolean },
	},
	CampaignStore
))

-- id is the campaign's own, up to 30 letters. server is this server's name, one that no other has: game.JobId. name is the
-- data store's.
function CampaignStore.new(
	id: string,
	server: string,
	wait: (seconds: number) -> (),
	time: () -> number,
	name: string?
): CampaignStore
	if type(id) ~= "string" or #id < 1 or #id > 30 then
		error("Rodustry: a campaign's id in a store is a text of 1 to 30 letters", 0)
	end
	-- A place that was never published has no data stores, and says so here already: loading says it then.
	local ok, data: any = pcall(function(): any
		return DataStoreService:GetDataStore(name or CampaignStore.NAME)
	end)
	if not ok then
		local problem = tostring(data)
		data = {
			UpdateAsync = function(): never
				error(problem, 0)
			end,
		}
	end
	return setmetatable({
		data = data,
		key = `campaign_{id}`,
		server = server,
		wait = wait,
		time = time,
		removed = {},
	}, CampaignStore)
end

local function partOf(self: CampaignStore, number: number, part: number): string
	return `{self.key}/{number}/{part}`
end

-- Changes what is under the campaign's key, if this server holds it. Returns whether it does. change can be called more than
-- once.
local function update(self: CampaignStore, leaving: boolean, change: (saved: Saved) -> ()): boolean
	local ours = false
	self.data:UpdateAsync(self.key, function(old: Saved?): Saved?
		ours = old ~= nil and old.version == 1 and old.holder == self.server
		if not ours then
			return nil
		end
		local saved = table.clone(old :: Saved)
		saved.holder, saved.at = if leaving then nil else self.server, self.time()
		change(saved)
		return saved
	end)
	return ours
end

-- What can't be removed now is among the loose ones the next time.
local function remove(self: CampaignStore, loose: { Parts })
	for _, one in loose do
		local ok = pcall(function()
			for part = 1, one.count do
				self.data:RemoveAsync(partOf(self, one.number, part))
			end
		end)
		if ok then
			self.removed[one.number] = true
		end
	end
end

local function read(self: CampaignStore, number: number, part: number): string
	for try = 1, CampaignStore.READS do
		local ok, text: any = pcall(function(): any
			return self.data:GetAsync(partOf(self, number, part))
		end)
		if ok then
			return if type(text) == "string" then text else error("a part of it is missing", 0)
		elseif try == CampaignStore.READS then
			error(text, 0)
		end
		self.wait(CampaignStore.WAIT)
	end
	return error("no reads", 0)
end

-- Has this server hold the campaign, and returns what is under its key. Nil if another one holds it.
local function hold(self: CampaignStore): Saved?
	local held: Saved?, problem: string? = nil, nil
	self.data:UpdateAsync(self.key, function(old: Saved?): Saved?
		held, problem = nil, nil
		local saved: Saved = if old == nil
			then { version = 1, holder = nil, at = 0, state = nil, next = 1, loose = {} }
			else table.clone(old)
		if saved.version ~= 1 then
			-- A newer place's. To write over it would lose it.
			problem = `a campaign of version {saved.version}`
			return nil
		end
		local now = self.time()
		if saved.holder ~= nil and saved.holder ~= self.server and now - saved.at < CampaignStore.HELD then
			return nil
		end
		saved.holder, saved.at = self.server, now
		held = saved
		return saved
	end)
	if problem ~= nil then
		error(`CampaignStore: {problem}`, 0)
	end
	return held
end

function CampaignStore.load(self: CampaignStore): buffer?
	local fails = 0
	for try = 1, CampaignStore.TRIES do
		if try > 1 then
			self.wait(CampaignStore.WAIT)
		end
		local answered, saved: any = pcall(hold, self)
		if not answered then
			fails += 1
			if fails == CampaignStore.READS or try == CampaignStore.TRIES or not Store.mayPass(tostring(saved)) then
				error(saved, 0)
			end
			continue
		elseif saved == nil then
			continue
		end
		local state = saved.state
		if state == nil then
			return nil
		end
		local ok, out: any = pcall(function(): buffer
			local texts: { string } = {}
			for part = 1, state.count do
				texts[part] = read(self, state.number, part)
			end
			local text = table.concat(texts)
			if #text ~= state.size then
				error("a part of it is missing", 0)
			end
			return Base64Coder.decode(text)
		end)
		if ok then
			return out
		end
		-- Another server may have more luck.
		pcall(self.save :: any, self, nil, true)
		error(`CampaignStore: {out}`, 0)
	end
	return error("CampaignStore: another server plays this campaign", 0)
end

function CampaignStore.save(self: CampaignStore, state: buffer?, leaving: boolean): boolean
	if state == nil then
		return update(self, leaving, function() end)
	end
	local text: string = Base64Coder.encode(state)
	local count = math.ceil(#text / CampaignStore.PART)
	local number = 0
	-- Its parts are known before there are any.
	local ours = update(self, false, function(saved: Saved)
		number = saved.next
		saved.next = number + 1
		local loose: { Parts } = { { number = number, count = count } }
		for _, one in saved.loose do
			if not self.removed[one.number] then
				table.insert(loose, one)
			end
		end
		saved.loose = loose
	end)
	if not ours then
		return false
	end
	for part = 1, count do
		self.data:SetAsync(
			partOf(self, number, part),
			string.sub(text, (part - 1) * CampaignStore.PART + 1, part * CampaignStore.PART)
		)
	end
	local loose: { Parts } = {}
	ours = update(self, leaving, function(saved: Saved)
		loose = {}
		if saved.state ~= nil then
			table.insert(loose, { number = saved.state.number, count = saved.state.count })
		end
		for _, one in saved.loose do
			if one.number ~= number then
				table.insert(loose, one)
			end
		end
		saved.state, saved.loose = { number = number, count = count, size = #text }, loose
	end)
	remove(self, if ours then loose else { { number = number, count = count } })
	return ours
end

return CampaignStore
