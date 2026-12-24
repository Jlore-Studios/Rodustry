--!strict
-- Rodustry: original file (GPL-3.0).
-- Which buildings of a client are live. A client that is in a server's game shows a world of which it sees a small part, and the
-- server decides what happens in all of it. So of a large base only those are updated that can make a difference to the view. All others
-- stand still (Idle.limit): they have no update, nobody asks them for one, and their time doesn't pass. What a server sends of them
-- is written into them all the same. src/view/Turrets calls this before each pass over the buildings.
--
-- Live are:
--   - those within MARGIN of the view, whatever they are;
--   - along with each of those that hands on items or liquids, or takes them: all that it is in one piece with, over conveyors, bridges, routers,
--     junctions, conduits and the like, up to the first that isn't such a carrier, and that one too. So a belt that leaves the view goes on
--     to its end and doesn't back up, and one that comes into it brings what it should. The nearest MOST of them, if there are more;
--   - those that reach into the view from outside: projectors, menders, mass drivers, and turrets, which are heard as well (EARSHOT);
--   - cores, world processors, and a processor that has a link to one that is live, with what it is linked to.
--
-- One that comes live goes on from where it stood, and is owed no time. It is decided anew when the view has moved by half of
-- MARGIN, soon after a building has come or gone, and once in NET ticks, for whatever else leads elsewhere now, as a bridge.
local BlockGroup = require("../core/world/meta/BlockGroup") :: any
local FarBuildings = require("./FarBuildings")
local Groups = require("../core/gen/Groups") :: any
local Idle = require("../core/entities/Idle") :: any
local Rect = require("../core/arc/math/geom/Rect") :: any
local Seq = require("../core/arc/struct/Seq") :: any
local Vars = require("../core/Vars") :: any

local Horizon = {}

-- Off, all are live.
Horizon.on = true
-- How many are live at most for being in one piece with the view.
Horizon.MOST = 1500
-- How far from the view a turret is still heard, in world units: a shot there has a tenth of its volume.
Horizon.EARSHOT = 400
-- After so many ticks it is decided anew, at the latest, and at the earliest if a building has come or gone.
Horizon.NET, Horizon.SOON = 60, 10
-- How far those that reach into the view may stand from it: more than any projector or mender reaches. Mass drivers are looked at one by one.
local REACH = 320

local TILES = 8

-- By block: how far one reaches, in world units, from its middle.
local reaches: { [any]: number } = {}
local function reachOf(block: any): number
	local reach = reaches[block]
	if reach == nil then
		reach = block.clipSize / 2
		local range = block.range
		if type(range) == "number" then
			-- some have it in tiles
			range = if range < 40 then range * TILES else range + (block.phaseRangeBoost or 0)
			reach = math.max(reach, range + block.size * TILES / 2)
		end
		reaches[block] = reach
	end
	return reach
end

-- By block: whether one hands on items, liquids or payloads, and holds them only for that.
local carriers: { [any]: boolean } = {}
local function carries(block: any): boolean
	local does = carriers[block]
	if does == nil then
		local group = block.group
		local StorageBlock = (require :: any)("../core/world/blocks/storage/StorageBlock")
		does = block.update
			and (group == BlockGroup.transportation or group == BlockGroup.liquids or group == BlockGroup.payloads)
			and not StorageBlock.instanceOf(block)
			and block.outputItems == nil
		carriers[block] = does
	end
	return does
end

-- By block: whether one is asked for wherever it stands (see `special`).
local specials: { [any]: boolean } = {}
local function isSpecial(block: any): boolean
	local is = specials[block]
	if is == nil then
		local function of(path: string): boolean
			return (require :: any)(`../core/world/blocks/{path}`).instanceOf(block)
		end
		is = of("storage/CoreBlock")
			or of("logic/LogicBlock")
			or of("distribution/MassDriver")
			or of("payloads/PayloadMassDriver")
		specials[block] = is
	end
	return is
end

-- What this knows of a world goes with it, as a field of its Idle: a local of the module would hold its buildings.
type Known = {
	-- The cores, processors and mass drivers, and whether that is still all of them.
	special: { any },
	size: number,
	-- When it was last decided, by the clock.
	at: number,
}

local function findSpecial(known: Known)
	local special = known.special
	table.clear(special)
	for _, build in Groups.build do
		if isSpecial(build.block) then
			table.insert(special, build)
		end
	end
end

-- Whether anything goes from one of these neighbors to the other. Of two that lead somewhere, only one that leads to the other.
local function joined(a: any, b: any): boolean
	local turnsA, turnsB = a.block.rotate, b.block.rotate and carries(b.block)
	if turnsA and turnsB then
		return a:front() == b or b:front() == a
	end
	return true
end

-- The places of those that are live, in order.
function Horizon.live(known: Known): { number }
	local left, right, bottom, top = FarBuildings.bounds()
	local within: { [any]: boolean } = {}
	local queue: { any } = {}
	local function take(build: any)
		if not within[build] then
			within[build] = true
			if (build.index__build or -1) >= 0 then
				table.insert(queue, build)
			end
		end
	end

	local around, turrets = Seq.new(), Seq.new()
	local rect = Rect.new()
	local far = FarBuildings.far
	for _, data in Vars.state.teams.present do
		if data.buildingTree ~= nil then
			rect:set(left - REACH, bottom - REACH, right - left + 2 * REACH, top - bottom + 2 * REACH)
			data.buildingTree:intersect(rect, around)
		end
		if data.turretTree ~= nil then
			local ear = Horizon.EARSHOT
			rect:set(left - ear, bottom - ear, right - left + 2 * ear, top - bottom + 2 * ear)
			data.turretTree:intersect(rect, turrets)
		end
	end
	for _, build in around do
		if not far(build, build.block.size * TILES / 2) then
			take(build)
		end
	end
	local near = #queue

	-- One piece after another, and of each the nearest first.
	local at, most = 1, near + Horizon.MOST
	local world = Vars.world
	while at <= #queue and #queue < most do
		local build = queue[at]
		at += 1
		if not carries(build.block) then
			continue
		end
		local proximity = build.proximity
		for i = 1, proximity.size do
			local other = proximity.items[i]
			if not within[other] and joined(build, other) then
				take(other)
			end
		end
		local link = build.link
		if type(link) == "number" and link ~= -1 then
			local other = world:build(link)
			if other ~= nil then
				take(other)
			end
		end
		local incoming = build.incoming
		if incoming ~= nil and incoming.get ~= nil then
			for i = 0, incoming.size - 1 do
				local other = world:build(incoming:get(i))
				if other ~= nil then
					take(other)
				end
			end
		end
	end

	for _, build in around do
		if not within[build] and not far(build, reachOf(build.block)) then
			take(build)
		end
	end
	for _, turret in turrets do
		take(turret)
	end
	local waiting: { any } = {}
	for _, build in known.special do
		local block = build.block
		if build.links ~= nil and build.executor ~= nil and not block.privileged then
			table.insert(waiting, build)
		elseif block.range == nil or block.privileged or not far(build, reachOf(block)) then
			take(build)
		end
	end
	-- A processor that writes to a memory cell which another one reads may have a display at the other end.
	local more = true
	while more do
		more = false
		for i = #waiting, 1, -1 do
			local build = waiting[i]
			local links = build.executor.links
			local lives = within[build]
			for _, other in links do
				lives = lives or (other and within[other])
			end
			if lives then
				take(build)
				for _, other in links do
					if other then
						take(other)
						within[other] = true
					end
				end
				table.remove(waiting, i)
				more = true
			end
		end
	end

	local places = table.create(#queue)
	for i, build in queue do
		places[i] = build.index__build + 1
	end
	table.sort(places)
	return places
end

-- Before a pass over the buildings of a client. moved says whether the view is elsewhere (FarBuildings.begin).
function Horizon.begin(moved: boolean)
	local idle = Groups.build.idle
	if idle == nil then
		return
	elseif not Horizon.on then
		Idle.limit(idle, nil)
		return
	end
	local known: Known = idle.known
	if known == nil then
		known = { special = {}, size = -1, at = -math.huge }
		idle.known = known
	end
	local since = idle.clock - known.at
	if not moved and since < (if idle.grown then Horizon.SOON else Horizon.NET) then
		return
	end
	if idle.grown or known.size ~= Groups.build:size() then
		findSpecial(known)
		known.size = Groups.build:size()
	end
	known.at = idle.clock
	Idle.limit(idle, Horizon.live(known))
end

-- In a world of one's own, and on a server, all are live.
function Horizon.none()
	local idle = Groups.build.idle
	if idle ~= nil and idle.live ~= nil then
		Idle.limit(idle, nil)
	end
end

return Horizon
