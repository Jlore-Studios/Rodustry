--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of a place whose server plays a campaign (Server.start's option `campaign`): setup(body) is hosted.setup with
-- the game's files at hand, and campaign(it, more) the options, whose owner is Ana.

local assert = require("../assert")
local Api = require("../../src/api")
local Call = require("../../src/core/gen/Call") :: any
local ContentType = require("../../src/core/ctype/ContentType") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local hostcampaign = require("../hostcampaign")
local hosted = require("./hosted")
local place = require("./place")
local Vars = require("../../src/core/Vars") :: any

local campaigns = {}

campaigns.LAUNCH = { type = "playSector", sector = "frozenForest" }

function campaigns.isAna(player: any): boolean
	return player.Name == "ana"
end

function campaigns.setup(body: (it: hosted.Hosted) -> ()): () -> ()
	return function()
		local before = FileSystem.current.resource
		Api.useFiles(hostcampaign.read)
		local ok, err = xpcall(hosted.setup, debug.traceback :: any, function(it: any)
			it.place.server.load("roblox/server/Files").read = hostcampaign.read
			-- The date is the test's too.
			it.place.server.os.time = function(): number
				return math.floor(1000000 + it.place.now)
			end
			body(it)
		end)
		Api.useFiles(before)
		if not ok then
			error(err, 0)
		end
	end
end

function campaigns.campaign(it: any, more: any?): any
	local out = {
		isOwner = campaigns.isAna,
		planets = { "serpulo" },
		seed = 3,
		store = it.Server.campaignStore("ana"),
	}
	for name, value in more or {} do
		out[name] = value
	end
	if out.store == false then
		-- None, which a table can't say.
		out.store = nil
	end
	return { campaign = out }
end

-- Has groundZero captured, and what a launch and some research cost in its core.
function campaigns.capture()
	Call.sectorCapture()
	Vars.content:getByName(ContentType.sector, "frozenForest"):unlock()
	for _, name in { "copper", "lead" } do
		Vars.state.rules.defaultTeam:core().items:set(Vars.content:item(name), 4000)
	end
end

function campaigns.sector(it: any): string
	return it.server:campaignStatus().sector.preset
end

-- Time in which the world hardly goes on.
function campaigns.pass(it: any, seconds: number)
	for _ = 1, math.ceil(seconds / 5) do
		it.place.now += 5
		it.beat(1)
	end
end

-- What a machine's client got of one call, or of one kind of stream, since the last time: the texts of messages, and true for
-- the rest.
function campaigns.told(machine: place.Machine, call: string): { any }
	local out = {}
	for _, data in machine.packets do
		local packet = machine.read(data)
		if packet == nil then
			continue
		elseif packet.call == call and call == "sendMessage" then
			packet:handled()
			table.insert(out, packet.message)
		elseif packet.call == call or (packet.kind ~= nil and packet.kind.name == call) then
			table.insert(out, true)
		end
	end
	table.clear(machine.packets)
	return out
end

function campaigns.kept(it: any): any
	return it.data.campaign_ana
end

-- Beats until what is at work on the game is done. Returns how many it took.
function campaigns.settle(it: any): number
	local beats, work = 0, it.server.game.loading
	while it.server.game.loading == work do
		it.beat(1)
		beats += 1
		assert.truthy(beats < 10000, "it is never done")
	end
	return beats
end

local warm = false

-- setup, after one trip that nothing slows down: Lune's require yields as a module is loaded, and no beat ends that.
function campaigns.slowly(body: (it: any) -> ()): () -> ()
	return function()
		if not warm then
			warm = true
			campaigns.setup(function(it: any)
				it.start(campaigns.campaign(it, { store = false }))
				local ana = it.enter("ana")
				it.beat(2)
				campaigns.capture()
				ana.link:send(campaigns.LAUNCH)
				assert.equal(campaigns.sector(it), "frozenForest")
				it.server:stop()
			end)()
		end
		campaigns.setup(body)()
	end
end

return campaigns
