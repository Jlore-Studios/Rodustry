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
--   - those in another box that the host makes ready to be seen next (beside), and all that is in one piece with them;
--   - cores, world processors, diodes, and a processor that has a link to one that is live, with what it is linked to.
--
-- Beam nodes that stand still look for their neighbors all the same once a tile has changed (beams): a network that is in view may reach far.
--
-- One that comes live goes on from where it stood, and is owed no time. Only what a mender or an overdrive projector does is at once
-- as if it had gone on (ease). What it holds by now the server is asked for (src/view/Asks), of
-- carriers: what a server sends by itself has the rest.
--
-- What is near goes by squares of SIDE tiles, and is live in the frame in which its square comes within MARGIN. All the rest is found by a
-- walk that takes STEPS steps in each frame, however large the base is, and begins again when the view has moved or a building has come or gone,
-- and every NET ticks for whatever else leads elsewhere now, as a bridge. Until it has come round, the last one's answer holds.
local Asks = require("./Asks")
local BeamNode = require("../core/world/blocks/power/BeamNode") :: any
local BlockGroup = require("../core/world/meta/BlockGroup") :: any
local FarBuildings = require("./FarBuildings")
local ForceProjector = require("../core/world/blocks/defense/ForceProjector") :: any
local Groups = require("../core/gen/Groups") :: any
local Idle = require("../core/entities/Idle") :: any
local MendProjector = require("../core/world/blocks/defense/MendProjector") :: any
local OverdriveProjector = require("../core/world/blocks/defense/OverdriveProjector") :: any
local Vars = require("../core/Vars") :: any

local Horizon = {}

-- Off, all are live.
Horizon.on = true
-- Sends the server an intent that has these places, on a client that has a server to ask.
Horizon.ask = nil :: ((places: { number }) -> ())?
-- Where the host's camera will be, in world units: left, right, bottom and top. The walk finds those that are there (prepare).
Horizon.beside = nil :: { number }?
-- How many are live at most for being in one piece with the view.
Horizon.MOST = 1500
-- How far from the view a turret is still heard, in world units: a shot there has a tenth of its volume.
Horizon.EARSHOT = 400
-- After so many ticks a new walk begins, at the latest.
Horizon.NET = 60
-- How many buildings a walk looks at in a frame.
Horizon.STEPS = 60
-- And how many beam nodes look around in one.
Horizon.BEAMS = 8

local TILES = 8
-- A square's side, in world units.
local SIDE = 8 * TILES
-- How many squares away one may stand that reaches into the view: no turret or driver reaches 640 units.
local REACH = 10
-- A square's number is its row times this and its column, from OFF on, for what is outside of the world.
local ROW, OFF = 4096, 1024

local SIDES = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }

-- By block: how far one that isn't a carrier reaches, in world units from its middle, or false if no further than it is seen.
local reaches: { [any]: number | false } = {}
local function reachOf(block: any): number | false
	local reach: (number | false)? = reaches[block]
	if reach == nil then
		reach = false
		local range = block.range
		if block.attacks and type(range) == "number" then
			reach = math.max(range, Horizon.EARSHOT)
		elseif
			block.group == BlockGroup.projectors or (type(range) == "number" and block.group ~= BlockGroup.power)
		then
			local far = range or block.radius or block.repairRadius or 0
			-- some have it in tiles
			far = if far < 40 then far * TILES else far + (block.phaseRangeBoost or block.phaseRadiusBoost or 0)
			reach = math.max(block.clipSize / 2, far + block.size * TILES / 2)
		end
		reaches[block] = reach :: number | false
	end
	return reach :: number | false
end

-- By block: whether one hands on items, liquids or payloads, and holds them only for that. Sorters, gates and liquid junctions do, which have no
-- update.
local carriers: { [any]: boolean } = {}
local function carries(block: any): boolean
	local does = carriers[block]
	if does == nil then
		local group = block.group
		local StorageBlock = (require :: any)("../core/world/blocks/storage/StorageBlock")
		does = (group == BlockGroup.transportation or group == BlockGroup.liquids or group == BlockGroup.payloads)
			and not StorageBlock.instanceOf(block)
			and block.outputItems == nil
		carriers[block] = does
	end
	return does
end

-- By block: whether one is looked at wherever it stands.
local specials: { [any]: boolean } = {}
local function isSpecial(block: any): boolean
	local is = specials[block]
	if is == nil then
		local function of(path: string): boolean
			return (require :: any)(`../core/world/blocks/{path}`).instanceOf(block)
		end
		is = of("storage/CoreBlock") or of("logic/LogicBlock") or of("power/PowerDiode")
		specials[block] = is
	end
	return is
end

type Square = { builds: { any }, reach: { any } }
-- What this knows of a world goes with it, as a field of its Idle: a local of the module would hold its buildings.
type Known = {
	-- All that are updated, by the square that their middle is in, and those of them that reach further than they are seen.
	squares: { [number]: Square },
	-- The cores, the processors and the diodes.
	special: { any },
	-- The beam nodes, which of them is the next to look around, and how many have still to since a tile changed last.
	beams: { any },
	beam: number,
	behind: number,
	tiles: number,
	-- Those that sleep: nobody tells of one that is removed meanwhile.
	asleep: { [any]: boolean },
	-- Those that something woke where nothing is live. They count as live until a walk says otherwise, but the server is asked for them as for
	-- one that stood still.
	woken: { [any]: boolean },
	-- The squares that are near: the first and the last column and row.
	near: { number },
	-- Those that are live by the last walk, and what the one that runs has found.
	outer: { [any]: boolean },
	found: { [any]: boolean },
	walk: (() -> boolean)?,
	-- When the last one began, by the clock, and whether the view has moved since.
	at: number,
	moved: boolean,
	-- The box beside, as it was.
	beside: { number }?,
	-- Those that have become live, and whose contents the server has yet to be asked for.
	asks: Asks.Asks,
	-- When those stopped being near that did so since the last walk or two. If one finds that they lead there, they stood still for less than
	-- that, and aren't asked for.
	left: { [any]: number },
}

-- Whether anything goes from one of these neighbors to the other. Of two that lead somewhere, only one that leads to the other.
local function joined(a: any, b: any): boolean
	local turnsA, turnsB = a.block.rotate, b.block.rotate and carries(b.block)
	if turnsA and turnsB then
		return a:front() == b or b:front() == a
	end
	return true
end

local function column(x: number): number
	return x // SIDE + OFF
end

-- Whether it stands where it stood. A carrier that is empty for a second sleeps: it leaves the group until something comes, but a
-- belt goes on behind it. So it does behind a gate, which is never in the group.
local function stands(build: any): boolean
	return (build.index__build or -1) >= 0 or ((build.sleeping or not build.block.update) and build.tile.build == build)
end

-- Files one that has come.
local function file(known: Known, build: any)
	local number = column(build.y) * ROW + column(build.x)
	local square = known.squares[number]
	if square == nil then
		square = { builds = {}, reach = {} }
		known.squares[number] = square
	end
	if table.find(square.builds, build) ~= nil then
		-- it only slept
		return
	end
	table.insert(square.builds, build)
	if reachOf(build.block) and not carries(build.block) then
		table.insert(square.reach, build)
	end
	if isSpecial(build.block) then
		table.insert(known.special, build)
	end
	if BeamNode.instanceOf(build.block) then
		table.insert(known.beams, build)
	end
end

local function drop(list: { any }, build: any)
	local at = table.find(list, build)
	if at ~= nil then
		list[at] = list[#list]
		list[#list] = nil
	end
end

-- Forgets one that has left.
local function unfile(known: Known, build: any)
	local square = known.squares[column(build.y) * ROW + column(build.x)]
	if square ~= nil then
		drop(square.builds, build)
		drop(square.reach, build)
	end
	drop(known.special, build)
	if BeamNode.instanceOf(build.block) then
		drop(known.beams, build)
	end
	known.outer[build], known.found[build], known.left[build] = nil :: any, nil :: any, nil :: any
	known.woken[build] = nil :: any
end

local function isNear(near: { number }, build: any): boolean
	local x, y = column(build.x), column(build.y)
	return x >= near[1] and x <= near[2] and y >= near[3] and y <= near[4]
end

-- What eases to how well one is supplied has long come to it. A mender's or an overdrive projector's glow, light and reach would else grow or fade
-- as it comes into view, for some 85 updates of each. No server sends them, and their light isn't in the world's data either.
-- And an overdrive projector boosts what it reaches: belts there would run slower than the server's until its charge comes round, up to a second.
-- The charge stays as it was, since those that boost in one tick would do so together from then on.
local function ease(build: any)
	local block = build.block
	local mends = MendProjector.instanceOf(block)
	if not mends and not OverdriveProjector.instanceOf(block) then
		return
	end
	build:updateConsumption()
	local efficiency = build.efficiency
	build.smoothEfficiency = efficiency
	build.heat = if efficiency > 0 and not (mends and build:isHealSuppressed()) then 1 else 0
	if mends or block.hasBoost then
		build.phaseHeat = build.optionalEfficiency
	end
	if not mends and efficiency > 0 then
		local charge = build.charge
		build.charge = block.reload
		build:updateTile()
		build.charge = charge
	end
end

-- Whether one that no block snapshot has takes from a pipe or is at a belt: a drill. It stood still with what it had, and would now drink from pipes
-- that the server has said to be full, for up to a minute, or put ten items onto a belt that the server's drill has long been rid of.
local function trades(build: any): boolean
	local block = build.block
	if not block.hasLiquids or block.sync then
		return false
	end
	local proximity = build.proximity
	for i = 1, proximity.size do
		local other = proximity.items[i]
		local group = if other ~= nil then other.block.group else nil
		if group == BlockGroup.liquids or (group == BlockGroup.transportation and block.hasItems) then
			return true
		end
	end
	return false
end

-- Has one be live, and the server asked what it holds if it stood still. One that sleeps is in no group, and may have slept through all that
-- came since.
local function raise(idle: any, known: Known, build: any, near: boolean)
	local place, left, woken = (build.index__build or -1) + 1, known.left[build], known.woken[build]
	known.left[build], known.woken[build] = nil :: any, nil :: any
	if not near and left ~= nil then
		Idle.raise(idle, build)
		return
	end
	local stood = place > 0 and not idle.live[place]
	-- A force projector's shield broke on the server or is back since, for up to half a minute, and nothing else tells of that.
	local block = build.block
	if
		(stood or place <= 0 or woken)
		and Horizon.ask ~= nil
		and block.update
		and (carries(block) or ForceProjector.instanceOf(block) or trades(build))
	then
		Asks.add(known.asks, build, near)
	end
	Idle.raise(idle, build)
	if stood then
		ease(build)
	end
end

-- What is near the view is live at once, and what no longer is stands still, unless the last walk has found it.
local function follow(idle: any, known: Known)
	local left, right, bottom, top = FarBuildings.bounds()
	local was, squares = known.near, known.squares
	local now = { column(left), column(right), column(bottom), column(top) }
	if was[1] == now[1] and was[2] == now[2] and was[3] == now[3] and was[4] == now[4] then
		return
	end
	known.near = now
	-- what the walk under way has found counts as well
	local outer, found = known.outer, known.found
	for y = was[3], was[4] do
		for x = was[1], was[2] do
			if x < now[1] or x > now[2] or y < now[3] or y > now[4] then
				local square = squares[y * ROW + x]
				if square ~= nil then
					for _, build in square.builds do
						if not outer[build] and not found[build] then
							Idle.lower(idle, build)
							known.left[build] = idle.clock
						end
					end
				end
			end
		end
	end
	for y = now[3], now[4] do
		for x = now[1], now[2] do
			if x < was[1] or x > was[2] or y < was[3] or y > was[4] then
				local square = squares[y * ROW + x]
				if square ~= nil then
					for _, build in square.builds do
						raise(idle, known, build, true)
					end
				end
			end
		end
	end
end

-- Finds all that is live and not near, STEPS of them between two yields.
local function walk(idle: any, known: Known)
	local found, squares, world = known.found, known.squares, Vars.world
	local near = known.near
	local steps = 0
	local function step()
		steps += 1
		if steps >= Horizon.STEPS then
			steps = 0
			coroutine.yield(false)
		end
	end
	local queue: { any } = {}
	local seen: { [any]: boolean } = {}
	local function take(build: any)
		if not seen[build] and stands(build) then
			seen[build] = true
			table.insert(queue, build)
			if not isNear(near, build) then
				found[build] = true
				if not known.outer[build] or known.woken[build] then
					raise(idle, known, build, false)
				end
			end
		end
	end

	for build in table.clone(known.asleep) do
		if not build.sleeping then
			known.asleep[build] = nil
		elseif not stands(build) then
			known.asleep[build] = nil
			unfile(known, build)
		end
		step()
	end

	-- In one piece with what is near: only carriers lead any further.
	for y = near[3], near[4] do
		for x = near[1], near[2] do
			local square = squares[y * ROW + x]
			if square ~= nil then
				for i = 1, #square.builds do
					local build = square.builds[i]
					if build ~= nil and carries(build.block) then
						take(build)
						step()
					end
				end
			end
		end
	end
	local beside = Horizon.beside
	if beside ~= nil then
		for y = column(beside[3]), column(beside[4]) do
			for x = column(beside[1]), column(beside[2]) do
				local square = squares[y * ROW + x]
				if square ~= nil then
					for i = 1, #square.builds do
						local build = square.builds[i]
						if build ~= nil then
							take(build)
							step()
						end
					end
				end
			end
		end
	end
	local at, most = 1, #queue + Horizon.MOST
	while at <= #queue and #queue < most do
		local build = queue[at]
		at += 1
		step()
		if not carries(build.block) or not stands(build) then
			continue
		end
		local proximity = build.proximity
		for i = 1, proximity.size do
			local other = proximity.items[i]
			if other ~= nil and not seen[other] and joined(build, other) then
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
		-- A bridge learns who leads to it in the update of that one, which may stand still. So it is looked for, along each side.
		local plain = build.incoming ~= nil and build.incoming.get ~= nil
		if plain or build.occupied ~= nil then
			if not plain then
				local other = build:findLink()
				if other ~= nil then
					take(other)
				end
			end
			local tile, position = build.tile, build:pos()
			for _, side in SIDES do
				step()
				for distance = 1, build.block.range do
					local other = world:build(tile.x + side[1] * distance, tile.y + side[2] * distance)
					if
						other ~= nil
						and not seen[other]
						and (
							if plain
								then other.link == position and other.incoming ~= nil
								else other.occupied ~= nil and other:findLink() == build
						)
					then
						take(other)
					end
				end
			end
		end
	end

	-- What reaches into the view. Nothing does from further than REACH squares.
	local far = FarBuildings.far
	for y = near[3] - REACH, near[4] + REACH do
		for x = near[1] - REACH, near[2] + REACH do
			local square = squares[y * ROW + x]
			if square ~= nil and #square.reach > 0 then
				for i = 1, #square.reach do
					local build = square.reach[i]
					if build ~= nil and not seen[build] and not far(build, reachOf(build.block) :: number) then
						take(build)
					end
					step()
				end
			end
		end
	end

	local waiting: { any } = {}
	for _, build in known.special do
		if build.executor ~= nil and not build.block.privileged then
			table.insert(waiting, build)
		else
			take(build)
		end
	end
	-- One that writes to a memory cell which another one reads may have a display at the other end.
	local more = true
	while more do
		more = false
		for i = #waiting, 1, -1 do
			step()
			local build = waiting[i]
			local links = build.executor.links
			local lives = seen[build] or isNear(near, build)
			for _, other in links do
				lives = lives or (other and (seen[other] or isNear(near, other)))
			end
			if lives then
				take(build)
				for _, other in links do
					if other then
						take(other)
					end
				end
				table.remove(waiting, i)
				more = true
			end
		end
	end
	coroutine.yield(true)
end

-- Has some of the beam nodes look around, until all have since a tile changed last. Each ties itself to those that it reaches in its own update only,
-- so what is in view would have no power from beyond the first node that stands still.
local function beams(known: Known)
	local list, changes = known.beams, Vars.world.tileChanges
	if known.tiles ~= changes then
		known.tiles, known.behind = changes, #list
	end
	for _ = 1, math.min(known.behind, Horizon.BEAMS) do
		known.behind -= 1
		known.beam = known.beam % math.max(#list, 1) + 1
		local build = list[known.beam]
		-- one in the group: another may have been removed since
		if build ~= nil and (build.index__build or -1) >= 0 then
			build:updateTile()
		end
	end
end

-- Before a pass over the buildings of a client.
function Horizon.begin(moved: boolean)
	local idle = Groups.build.idle
	if idle == nil then
		return
	elseif not Horizon.on then
		Horizon.none()
		return
	end
	local known: Known = idle.known
	if known == nil then
		known = {
			squares = {},
			special = {},
			beams = {},
			beam = 0,
			behind = 0,
			tiles = -math.huge,
			asleep = {},
			woken = {},
			near = { 0, -1, 0, -1 },
			outer = {},
			found = {},
			walk = nil,
			at = -math.huge,
			moved = true,
			beside = nil,
			asks = Asks.new(),
			left = {},
		}
		idle.known = known
		for _, build in Groups.build do
			file(known, build)
		end
		Idle.limit(idle, true)
	end
	known.moved = known.moved or moved or known.beside ~= Horizon.beside
	known.beside = Horizon.beside
	local news = idle.news
	if #news > 0 then
		for _, build in news do
			if (build.index__build or -1) >= 0 then
				file(known, build)
				if known.asleep[build] then
					known.asleep[build] = nil
					if not (known.outer[build] or known.found[build] or isNear(known.near, build)) then
						known.woken[build] = true
					end
				end
				-- live until a walk says otherwise
				known.outer[build] = true
			elseif stands(build) then
				known.asleep[build] = true
			else
				unfile(known, build)
			end
		end
		table.clear(news)
		idle.grown = true
	end
	follow(idle, known)
	beams(known)
	local ask = Horizon.ask
	if ask ~= nil then
		local team = if Vars.state.rules.fog and Vars.player ~= nil then Vars.player.team else nil
		local places = Asks.next(
			known.asks,
			idle.clock,
			function(build: any): boolean
				return isNear(known.near, build) or known.outer[build] or known.found[build]
			end,
			if team ~= nil
				then function(build: any): boolean
					return build:inFogTo(team)
				end
				else nil
		)
		if places ~= nil then
			ask(places)
		end
	end

	if known.walk == nil then
		if not (known.moved or idle.grown or idle.clock - known.at >= Horizon.NET) then
			return
		end
		known.at, known.moved, idle.grown, known.found = idle.clock, false, false, {}
		known.walk = coroutine.wrap(function()
			walk(idle, known)
			return true
		end)
	end
	if (known.walk :: () -> boolean)() then
		local found, near = known.found, known.near
		for build in known.outer do
			if not found[build] and not isNear(near, build) then
				Idle.lower(idle, build)
				known.woken[build] = nil
			end
		end
		known.outer, known.found, known.walk = found, {}, nil
		for build, at in known.left do
			if idle.clock - at >= Horizon.NET then
				known.left[build] = nil
			end
		end
	end
end

-- In a world of one's own, and on a server, all are live.
function Horizon.none()
	local idle = Groups.build.idle
	if idle ~= nil and idle.live ~= nil then
		Idle.limit(idle, false)
		idle.known = nil
		table.clear(idle.news)
	end
end

return Horizon
