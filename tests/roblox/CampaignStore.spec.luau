--!strict
-- Rodustry: original file (GPL-3.0).
-- Where a campaign is between servers (roblox/server/CampaignStore): in parts, as it was saved last whatever stops a save
-- halfway, and one server's at a time.

local assert = require("../assert")
local host = require("./host")

type Setup = {
	-- What the data store has, by key, and which calls fail: by name, how many more times.
	data: { [string]: any },
	failing: { [string]: number },
	calls: { string },
	now: number,
	waited: number,
	Store: any,
	open: (server: string, id: string?) -> any,
}

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, one in value do
		out[key] = copy(one)
	end
	return out
end

local function setup(): Setup
	local world = host.new()
	local it: any = { data = {}, failing = {}, calls = {}, now = 1000, waited = 0 }
	local function called(name: string, key: string)
		table.insert(it.calls, `{name} {key}`)
		local left = it.failing[name] or 0
		if left > 0 then
			it.failing[name] = left - 1
			error(`{name} failed`, 0)
		end
	end
	world.services.DataStoreService = {
		GetDataStore = function(_self: any, name: string): any
			it.name = name
			return {
				UpdateAsync = function(_store: any, key: string, change: (any) -> any): any
					called("Update", key)
					-- Roblox may call it more than once.
					change(copy(it.data[key]))
					local new = change(copy(it.data[key]))
					if new ~= nil then
						it.data[key] = copy(new)
					end
					return new
				end,
				GetAsync = function(_store: any, key: string): any
					called("Get", key)
					return it.data[key]
				end,
				SetAsync = function(_store: any, key: string, value: any)
					called("Set", key)
					it.data[key] = value
				end,
				RemoveAsync = function(_store: any, key: string)
					called("Remove", key)
					it.data[key] = nil
				end,
			}
		end,
	}
	it.Store = world.load("roblox/server/CampaignStore")
	function it.open(server: string, id: string?): any
		return it.Store.new(id or "ana", server, function(seconds: number)
			it.now += seconds
			it.waited += seconds
		end, function(): number
			return it.now
		end)
	end
	return it
end

local function keys(it: Setup): { string }
	local out = {}
	for key in it.data do
		table.insert(out, key)
	end
	table.sort(out)
	return out
end

local function text(state: buffer?): string?
	return if state == nil then nil else buffer.tostring(state)
end

local function bytes(value: string): buffer
	return buffer.fromstring(value)
end

return {
	["a campaign goes from one server to the next, in as many parts as it takes"] = function()
		local it = setup()
		it.Store.PART = 5
		local one = it.open("one")
		assert.equal(it.name, "RodustryCampaigns")
		assert.equal(one:load(), nil)
		assert.equal(one:save(bytes("first state"), false), true)
		assert.equal(
			keys(it),
			{ "campaign_ana", "campaign_ana/1/1", "campaign_ana/1/2", "campaign_ana/1/3", "campaign_ana/1/4" }
		)
		-- The old parts go once the new ones are the campaign's.
		assert.equal(one:save(bytes("two"), false), true)
		assert.equal(keys(it), { "campaign_ana", "campaign_ana/2/1" })
		table.clear(it.calls)
		assert.equal(one:save(nil, true), true)
		assert.equal(it.calls, { "Update campaign_ana" })

		local two = it.open("two")
		assert.equal(text(two:load()), "two")
		assert.equal(it.waited, 0)
		-- What the first one saves now is refused, and leaves nothing.
		assert.equal(one:save(bytes("late"), false), false)
		assert.equal(one:save(nil, false), false)
		assert.equal(keys(it), { "campaign_ana", "campaign_ana/2/1" })
		assert.equal(two:save(bytes("three"), true), true)
		assert.equal(text(it.open("three"):load()), "three")
		-- Another one's is another campaign.
		assert.equal(it.open("three", "bo"):load(), nil)
	end,

	["one server has a campaign, until it lets go or is heard of no more"] = function()
		local it = setup()
		local one, two = it.open("one"), it.open("two")
		one:load()
		one:save(bytes("a"), false)
		local ok, why = pcall(two.load, two)
		assert.equal({ ok, why }, { false, "CampaignStore: another server plays this campaign" } :: { any })
		assert.equal(it.waited, (it.Store.TRIES - 1) * it.Store.WAIT)
		-- It says so again and again, without a new state.
		it.now += it.Store.HELD - 20
		one:save(nil, false)
		it.now += it.Store.HELD - 20
		assert.equal((pcall(two.load, two)), false)
		it.now += 20
		assert.equal(text(two:load()), "a")
		assert.equal(one:save(bytes("b"), false), false)
		-- The same server may load it again.
		assert.equal(text(two:load()), "a")
	end,

	["whatever stops a save halfway, the last whole one is there"] = function()
		local it = setup()
		it.Store.PART = 4
		local one = it.open("one")
		one:load()
		one:save(bytes("whole"), false)
		it.failing.Set = 1
		assert.equal((pcall(one.save, one, bytes("other"), false)), false)
		assert.equal(text(one:load()), "whole")
		-- One part of it was written, and then nothing.
		local set = it.failing
		it.failing = setmetatable({}, {
			__index = function(_: any, name: string): number
				return if name == "Set" and it.data["campaign_ana/3/1"] ~= nil then 1 else 0
			end,
			__newindex = function() end,
		}) :: any
		assert.equal((pcall(one.save, one, bytes("other"), false)), false)
		it.failing = set
		assert.truthy(it.data["campaign_ana/3/1"] ~= nil)
		assert.equal(text(one:load()), "whole")
		-- The next save cleans up after it.
		assert.equal(one:save(bytes("new"), false), true)
		assert.equal(keys(it), { "campaign_ana", "campaign_ana/4/1" })
		-- What couldn't be removed is the next time.
		it.failing.Remove = 1
		assert.equal(one:save(bytes("yes"), false), true)
		assert.equal(keys(it), { "campaign_ana", "campaign_ana/4/1", "campaign_ana/5/1" })
		assert.equal(one:save(bytes("sir"), true), true)
		assert.equal(keys(it), { "campaign_ana", "campaign_ana/6/1" })
	end,

	["a request that fails as a campaign is loaded is tried again"] = function()
		local it = setup()
		local one = it.open("one")
		one:load()
		one:save(bytes("state"), true)
		it.failing.Update = it.Store.READS - 1
		assert.equal(text(one:load()), "state")
		assert.equal(it.data.campaign_ana.holder, "one")
		one:save(nil, true)
		it.failing.Update = it.Store.READS
		assert.equal({ pcall(one.load, one) }, { false, "Update failed" } :: { any })
	end,

	["what can't be read is an error, and never written over"] = function()
		local it = setup()
		local one = it.open("one")
		one:load()
		one:save(bytes("state"), true)
		it.failing.Get = it.Store.READS - 1
		assert.equal(text(one:load()), "state")
		it.failing.Get = it.Store.READS
		local ok, why = pcall(one.load, one)
		assert.equal({ ok, why }, { false, "CampaignStore: Get failed" } :: { any })
		-- It let go of it.
		assert.equal(it.data.campaign_ana.holder, nil)
		local part = it.data["campaign_ana/1/1"]
		it.data["campaign_ana/1/1"] = nil
		assert.equal(select(2, pcall(one.load, one)), "CampaignStore: a part of it is missing")
		it.data["campaign_ana/1/1"] = string.sub(part, 2)
		assert.equal(select(2, pcall(one.load, one)), "CampaignStore: a part of it is missing")
		it.data["campaign_ana/1/1"] = part
		it.data.campaign_ana.version = 2
		assert.equal(select(2, pcall(one.load, one)), "CampaignStore: a campaign of version 2")
		assert.equal(one:save(bytes("mine"), false), false)
		assert.equal(it.data.campaign_ana.version, 2)
		for _, id in { "", string.rep("a", 31) } do
			assert.equal((pcall(it.open, "one", id)), false)
		end
	end,

	["a place without data stores says why there is no campaign"] = function()
		local world = host.new()
		world.services.DataStoreService = {
			GetDataStore = function(): never
				error("publish this place first", 0)
			end,
		}
		local store = world.load("roblox/server/CampaignStore").new("ana", "one", function() end, os.time)
		local ok, why = pcall(store.load, store)
		assert.equal({ ok, why }, { false, "publish this place first" } :: { any })
	end,
}
