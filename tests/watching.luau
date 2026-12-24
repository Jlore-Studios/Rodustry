--!strict
-- Rodustry: original file (GPL-3.0).
-- Worlds that somebody watches, for the specs of those who do (api/Watchers, api/WatchedGames).
local Api = require("../src/api") :: any
local Groups: any = require("../src/core/gen/Groups")
local Vars: any = require("../src/core/Vars")
local WatchNews = require("../src/net/WatchNews")
local assert = require("./assert")

local watching = {}

local open: { any } = {}

local function closeAll()
	for _, world in open do
		world:close()
	end
	table.clear(open)
end

function watching.closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		closeAll()
		if not ok then
			error(err, 0)
		end
	end
end

function watching.make(options: any): any
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

function watching.create(rules: { [string]: any }?): any
	return watching.make({
		map = {
			width = 120,
			height = 100,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 110, y = 90, team = "crux" },
				{ block = "duo", x = 14, y = 10 },
				{ block = "router", x = 16, y = 10 },
			},
		},
		rules = rules,
		seed = 3,
	})
end

function watching.confirm(world: any, id: string)
	assert.equal({ world:apply(id, { type = "connectConfirm" }) }, { true })
end

function watching.play(world: any, id: string, team: string?)
	assert.equal({ world:join({ id = id, name = `{id}'s name`, team = team, client = true }) }, { true })
	watching.confirm(world, id)
end

function watching.watch(world: any, id: string, watches: any)
	assert.equal({ world:join({ id = id, name = `{id}'s name`, watches = watches, client = true }) }, { true })
	watching.confirm(world, id)
end

-- The events of these types, without their ticks.
function watching.heard(world: any, ...: string): { any }
	local out, types = {}, { ... }
	for _, event in world:events() do
		if table.find(types, event.type) ~= nil then
			local plain = table.clone(event)
			plain.tick = nil
			table.insert(out, plain)
		end
	end
	return out
end

function watching.entity(id: string): any
	return Groups.player:find(function(player: any): boolean
		return player:uuid() == id
	end)
end

-- What was sent: whether a world was, the entities' and the hidden ones' ids, and what was said of watching last.
function watching.got(world: any, id: string): any
	local out = { worlds = 0, begins = 0, entities = {}, hidden = {}, calls = {} } :: any
	for _, one in world:packets(id) do
		local packet = Api.readPacket(one.data)
		if packet.call == nil then
			out.worlds += 1
			continue
		end
		out.calls[packet.call] = (out.calls[packet.call] or 0) + 1
		if packet.call == "worldDataBegin" then
			out.begins += 1
		elseif packet.call == "hiddenSnapshot" then
			packet:handled()
			for i = 0, packet.ids.size - 1 do
				out.hidden[packet.ids:get(i)] = true
			end
		elseif packet.call == "clientPacketReliable" then
			packet:handled()
			if packet.type == WatchNews.TYPE then
				local me, all = WatchNews.read(packet.contents)
				out.me, out.all = me or out.me, all or out.all
			end
		end
	end
	return out
end

-- To the next moment that the server sends its snapshots.
function watching.toSnapshot(world: any)
	local before = Vars.netServer.snapshotSyncTime
	repeat
		world:step(1)
	until Vars.netServer.snapshotSyncTime ~= before
end

return watching
