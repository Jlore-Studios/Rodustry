--!strict
-- Rodustry: original file (GPL-3.0).
-- The intent showBuildings: what belts, pipes and the like hold that a client's view has come to (src/view/Asks), what a drill
-- on a pipe or at a belt has, and whether a force projector's shield is up. Block snapshots have only what upstream syncs, turrets and crafters among
-- them, since each of its clients plays out all the rest.
--
-- The answer is one packet blockSnapshot, which arrives and stays in order with what turns and sets buildings. But a player's own
-- setting is on their client before the server has it. An answer that was written in between undoes it there, and nobody would put
-- that right. So whoever turns or sets a building that they were just shown is shown it again.
local BlockGroup = require("../core/world/meta/BlockGroup") :: any
local ForceProjector = require("../core/world/blocks/defense/ForceProjector") :: any
local StorageBlock = require("../core/world/blocks/storage/StorageBlock") :: any
local Time = require("../core/arc/util/Time") :: any
local Vars: any = require("../core/Vars")

local Shown = {}

-- The most places in one intent.
Shown.MOST = 256
-- A place is y * ROW + x.
Shown.ROW = 32768
-- For how long at least one counts as just shown, in milliseconds: longer than any way there and back.
Shown.RECENT = 5000

-- Those shown since `at`, and those in the time before that. Places, which hold no world.
type Recent = { at: number, now: { [number]: boolean }, before: { [number]: boolean } }

-- Whether a client may know what it holds, of one who plays or only watches: what hands things on, has a shield or is a drill, and
-- isn't in a fog. What stores things is sent by itself.
local function may(build: any, con: any): boolean
	local watching = con.watching
	local open = not Vars.state.rules.fog or (watching ~= nil and watching.open)
	local block = build.block
	local group = block.group
	local carries = (group == BlockGroup.transportation or group == BlockGroup.liquids or group == BlockGroup.payloads)
		and not StorageBlock.instanceOf(block)
	return block.update
		and (carries or ForceProjector.instanceOf(block) or (block.hasLiquids and not block.sync))
		and (open or build.team == con.player.team or not build:inFogTo(con.player.team))
end

local function send(con: any, builds: { any })
	if #builds == 0 then
		return
	end
	local server = Vars.netServer
	local stream, writes = server.syncStream, server.dataStreamWrites
	stream:reset()
	for _, build in builds do
		writes:i(build:pos())
		writes:s(build.block.id)
		build:writeSync(writes)
	end
	local data = stream:toByteArray()
	stream:reset()
	con:send({ call = "blockSnapshot", amount = #builds, data = data }, true)
end

local function recentOf(con: any): Recent
	local now = Time.millis()
	local recent: Recent? = con.shown
	if recent == nil then
		recent = { at = now, now = {}, before = {} }
		con.shown = recent
	elseif now - recent.at >= Shown.RECENT then
		recent.before = if now - recent.at < 2 * Shown.RECENT then recent.now else {}
		recent.at, recent.now = now, {}
	end
	return recent :: Recent
end

-- Sends a connection's client what these places hold. One where nothing stands by now is passed over.
function Shown.show(con: any, places: { number })
	local recent, builds = recentOf(con), {}
	local seen: { [any]: boolean } = {}
	for _, place in places do
		local tile = Vars.world:tile(place % Shown.ROW, place // Shown.ROW)
		local build = if tile ~= nil then tile.build else nil
		if build ~= nil and not seen[build] and may(build, con) then
			seen[build] = true
			recent.now[build:pos()] = true
			table.insert(builds, build)
		end
	end
	send(con, builds)
end

-- The player of this connection has turned or set a building.
function Shown.changed(con: any, build: any)
	if con.shown ~= nil and build ~= nil and build.tile.build == build then
		local recent, pos = recentOf(con), build:pos()
		if recent.now[pos] or recent.before[pos] then
			send(con, { build })
		end
	end
end

return Shown
