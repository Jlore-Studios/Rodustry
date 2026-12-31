--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's buildings, updated less often while they are far outside its view: src/view/Turrets, on a client that is in a
-- server's game, asks for each that is awake. The server decides what they do, and sends what turrets, crafters, generators
-- and storage hold, and what is in the cores. What a client's own update does is to go on in between.
--
-- One that is far has its update once in some ticks, with Time.delta that of all the frames since its last, as upstream has it
-- with fewer frames a second. One that comes near has it at once, before it is seen (SEEN). Each waits only as long as nothing that
-- comes into the view is less for it:
--   HANDS    what passes on as much as the time that passed allows: liquids' routers, bridges and pumps, of which an update passes on
--            more than a pump gives in that time (conduits hold less, and don't wait), and phase conveyors. Three times as long after
--            one that passed on next to no liquid, as most do in a base whose tanks are full. Shields, which no bullet crosses in that
--            time, and turrets that reach nothing in view.
--   WORK     what goes by the time that passed: crafters, drills, extractors, generators, menders, unit factories. An update of theirs
--            crafts once, and puts out one item or as much liquid as a conduit takes. So one that works faster waits only for as
--            long as that takes it, and one that has more to give than it just made only until it may give the next.
--            Unloaders and landing pads, whose updates catch up, if all that they give to or take from holds enough for it: what the
--            server sends (turrets, crafters, generators, storage).
--   BOOST    overdrive projectors, whose boosts last a tick longer than the 60 from one to the next.
--
-- Always updated, and in a frame of more than 4 ticks in each part of that: what passes on one item in an update (conveyors, routers, junctions, bridge conveyors): with 4 ticks in each a full
-- titanium conveyor passes a quarter fewer, and a line that leads out of the view would back up into it. So is an unloader or a
-- landing pad that gives to one of them. And every other kind (cores, processors, mass drivers and more), what has an updateTile
-- of its own, one whose rest ended by its own clock (Idle.luau: that is when a mender mends), and all buildings of a server or of a
-- world of one's own.
local BlockGroup = require("../core/world/meta/BlockGroup") :: any
local Core = require("../core/arc/Core") :: any
local Rect = require("../core/arc/math/geom/Rect") :: any
local Time = require("../core/arc/util/Time") :: any

local FarBuildings = {}

-- In ticks.
FarBuildings.HANDS = 8
-- One of HANDS that gave next to nothing. A multiple of that, so that both end at the same times.
FarBuildings.QUIET = 24
FarBuildings.WORK = 30
FarBuildings.BOOST = 12
-- How far outside the view a building is still near, in world units: near ones are live (src/view/Horizon.luau).
FarBuildings.MARGIN = 80
-- None waits that is nearer than SEEN to the view, or than the view's edge goes in two frames, if that is more: then the camera may have
-- moved again before the frame is drawn. What passes liquids on waits only beyond MARGIN: its level swings with each long update, and evens out
-- before it is seen. The bounds are laid so far outside of that, and laid anew when it reaches them.
FarBuildings.SEEN = 16
FarBuildings.ROOM = 24
-- What an update can give a conduit, of the 10 that the smallest holds.
local LIQUID = 5
-- What part of its tank is next to nothing.
local LITTLE = 0.01

-- How long a building may wait at the pace that it has now, if its kind may for `span`.
type Pace = (build: any, span: number) -> number
type Kind = { span: number, pace: Pace?, passes: boolean? }

-- By block, the time in which one that isn't boosted needs its next items, or has made its next, or as much liquid as LIQUID.
local times: { [any]: number } = {}

local function works(build: any, span: number): number
	return math.min(span, times[build.block] / build.timeScale)
end

-- One that has more to give than it just made gives as often as it ever does.
local function backlog(build: any, span: number): number
	return math.min(span, build.block.dumpTime / build.timeScale)
end

local function crafts(build: any, span: number): number
	local outputs = build.block.outputItems
	if outputs ~= nil then
		for _, output in outputs do
			if build.items:get(output.item) > output.amount then
				return backlog(build, span)
			end
		end
	end
	return works(build, span)
end

local function drills(build: any, span: number): number
	if build.items.totalField > 1 then
		return backlog(build, span)
	end
	-- Items in a tick, twice: an update gives what the one before it drilled, so with one for each item, two would come at once now and
	-- then, after none.
	local speed = 2 * build.lastDrillSpeed * build.timeScale
	return if speed * span > 1 then 1 / speed else span
end

-- One that gives away as many items as the time allows, to another: 0 if that takes a single one at a time. Items go through a gate at
-- once, so it is those behind it that count, and through two of them at the most.
local function gives(span: number, to: any, from: any, gates: number): number
	local block = to.block
	if block.sync or not block.acceptsItems or block.group ~= BlockGroup.transportation or to.possibleBlocks ~= nil then
		-- What uses items up holds enough of them. The last is an unloader, which takes none.
		return span
	elseif block.instantTransfer then
		if gates == 2 then
			return span
		end
		local near = to.proximity
		for i = 1, near.size do
			local other = near.items[i]
			if other ~= from then
				span = gives(span, other, to, gates + 1)
			end
		end
		return span
	elseif block.itemCapacity < 10 then
		return 0
	end
	return math.min(span, FarBuildings.HANDS)
end

local function unloads(build: any, span: number): number
	local possible = build.possibleBlocks
	for i = 1, possible.size do
		span = gives(span, possible.items[i].building, build, 0)
	end
	return span
end

local function lands(build: any, span: number): number
	local near = build.proximity
	for i = 1, near.size do
		span = gives(span, near.items[i], build, 0)
	end
	return span
end

-- By block: whether an update passes on one item at most.
local carriers: { [any]: boolean } = {}
function FarBuildings.passesOne(build: any): boolean
	local block = build.block
	local does = carriers[block]
	if does == nil then
		does = block.group == BlockGroup.transportation and block.update == true and block.acceptsItems == true
		carriers[block] = does
	end
	return does
end

-- The kinds that may wait, by their class's updateTile.
local waits: { [any]: Kind }? = nil
local function kinds(): { [any]: Kind }
	if waits ~= nil then
		return waits
	end
	local function of(path: string, class: string): any
		return (require :: any)("../core/world/blocks/" .. path)[class].updateTile
	end
	local HANDS, WORK, BOOST = FarBuildings.HANDS, FarBuildings.WORK, FarBuildings.BOOST
	local made: { [any]: Kind } = {
		[of("liquid/LiquidRouter", "LiquidRouterBuild")] = { span = HANDS, passes = true },
		[of("production/Pump", "PumpBuild")] = { span = HANDS, passes = true },
		[of("distribution/ItemBridge", "ItemBridgeBuild")] = { span = HANDS, passes = true },
		[of("defense/ForceProjector", "ForceBuild")] = { span = HANDS },
		[of("storage/Unloader", "UnloaderBuild")] = { span = WORK, pace = unloads },
		[of("campaign/LandingPad", "LandingPadBuild")] = { span = WORK, pace = lands },
		[of("production/SolidPump", "SolidPumpBuild")] = { span = WORK, pace = works },
		[of("production/GenericCrafter", "GenericCrafterBuild")] = { span = WORK, pace = crafts },
		[of("production/Drill", "DrillBuild")] = { span = WORK, pace = drills },
		[of("defense/MendProjector", "MendBuild")] = { span = WORK },
		[of("defense/OverdriveProjector", "OverdriveBuild")] = { span = BOOST },
		[of("power/ConsumeGenerator", "ConsumeGeneratorBuild")] = { span = WORK, pace = works },
		[of("power/ImpactReactor", "ImpactReactorBuild")] = { span = WORK, pace = works },
		[of("units/UnitFactory", "UnitFactoryBuild")] = { span = WORK },
		[of("units/Reconstructor", "ReconstructorBuild")] = { span = WORK },
	}
	waits = made
	return made
end

-- How long a building of a block may wait, in ticks, or 0, by block.
local spans: { [any]: number } = {}
local paces: { [any]: Pace? } = {}
-- Those that pass liquids on.
local passing: { [any]: boolean } = {}
local function learn(build: any)
	local block = build.block
	local kind = kinds()[build.updateTile]
	local span = if kind ~= nil then kind.span else 0
	if build.buffer ~= nil then
		-- a bridge conveyor
		span = 0
	end
	local least = math.huge
	for _, one in { block.craftTime or false, block.itemDuration or false } :: { any } do
		if one then
			least = math.min(least, one / (1 + (block.maxBoost or 0)))
		end
	end
	for _, output in block.outputLiquids or {} do
		least = math.min(least, LIQUID / output.amount)
	end
	if block.pumpAmount ~= nil then
		least = math.min(least, LIQUID / block.pumpAmount)
	end
	for _, consumer in block.consumers do
		-- a function, where it goes by the building
		local liquids = consumer.liquids
		for _, one in if type(liquids) == "table" then liquids else { consumer } do
			if one.liquid ~= nil and one.amount ~= nil and one.amount > 0 then
				-- a third of its tank at the most
				least = math.min(least, block.liquidCapacity / (3 * one.amount))
			end
		end
	end
	times[block] = least
	passing[block] = kind ~= nil and kind.passes == true and block.hasLiquids
	spans[block], paces[block] = span, if kind ~= nil then kind.pace else nil
end

-- How long each that waits may, by its pace. Numbers only: nothing in it leads back to a building.
local held: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
local left, right, bottom, top = 0, 0, 0, 0
local clock, before, passed = 0, 0, 0
-- How much of the frame that the pass has which is under way: all of it, or its last part (src/view/Turrets).
local own = 0
-- Where the view was when a walk last had to begin (src/view/Horizon.luau).
local heldX, heldY, heldWidth, heldHeight = math.huge, 0, 0, 0
-- The view in the last frame, and outside of what each may wait: left, right, bottom and top.
local wasLeft, wasRight, wasBottom, wasTop = 0, 0, 0, 0
local outLeft, outRight, outBottom, outTop = math.huge, -math.huge, math.huge, -math.huge

-- How far outside of an edge is near that went so far outward in a frame.
local function nearby(outward: number): number
	return math.clamp(2 * outward, FarBuildings.SEEN, FarBuildings.MARGIN)
end

-- Whether the bounds had to be laid anew, so that all that wait have to be asked again.
local function laid(): boolean
	local l, r, b, t = view.x, view.x + view.width, view.y, view.y + view.height
	local nearLeft, nearRight = l - nearby(wasLeft - l), r + nearby(r - wasRight)
	local nearBottom, nearTop = b - nearby(wasBottom - b), t + nearby(t - wasTop)
	wasLeft, wasRight, wasBottom, wasTop = l, r, b, t
	local room = FarBuildings.ROOM
	if
		nearLeft >= outLeft
		and nearRight <= outRight
		and nearBottom >= outBottom
		and nearTop <= outTop
		-- and no further than it has to be: else one that the view has left goes on as if it were seen
		and nearLeft - outLeft <= 2 * room
		and outRight - nearRight <= 2 * room
		and nearBottom - outBottom <= 2 * room
		and outTop - nearTop <= 2 * room
	then
		return false
	end
	outLeft, outRight, outBottom, outTop = nearLeft - room, nearRight + room, nearBottom - room, nearTop + room
	return true
end

-- A frame of so many ticks begins. Returns whether the view has moved so far that a new walk has to say what is live, and whether all that wait
-- have to be asked for again. part: how long the passes are that it has, if there are more than one. What
-- isn't updated in the others is owed those.
function FarBuildings.begin(delta: number, part: number?): (boolean, boolean)
	Core.camera:bounds(view)
	local margin = FarBuildings.MARGIN
	left, right = view.x - margin, view.x + view.width + margin
	bottom, top = view.y - margin, view.y + view.height + margin
	before, passed, own = clock, delta, part or delta
	clock += delta
	local most = margin / 2
	if
		math.abs(view.x - heldX) + math.abs(view.width - heldWidth) < most
		and math.abs(view.y - heldY) + math.abs(view.height - heldHeight) < most
	then
		return false, laid()
	end
	heldX, heldY, heldWidth, heldHeight = view.x, view.y, view.width, view.height
	return true, laid()
end

-- Whether it, and all so far around it, is outside of the view.
local function far(build: any, around: number): boolean
	local x, y = build.x, build.y
	return x + around < left or x - around > right or y + around < bottom or y - around > top
end

FarBuildings.far = far

-- The same by the bounds of what may wait.
local function outside(build: any, around: number): boolean
	local x, y = build.x, build.y
	return x + around < outLeft or x - around > outRight or y + around < outBottom or y - around > outTop
end

-- The view with its MARGIN: left, right, bottom and top.
function FarBuildings.bounds(): (number, number, number, number)
	return left, right, bottom, top
end

-- One that may wait so long: whether it has its update in this frame all the same, and for how many ticks from now on it has none. Each
-- has its own time, so that every frame has as many.
function FarBuildings.takes(build: any, span: number): (boolean, number)
	local id = build.id
	local turn = (clock + id) // span
	return (before + id) // span ~= turn, (turn + 1) * span - id - clock
end
local takes = FarBuildings.takes

-- Whether a turret reaches nothing in the view. What it shoots isn't seen, and the server says what it holds.
function FarBuildings.beyond(turret: any): boolean
	return outside(turret, math.max(turret:range(), turret.block.clipSize / 2))
end

-- Whether no building of a block ever waits, once one was asked for.
function FarBuildings.never(block: any): boolean
	return spans[block] == 0
end

-- What the one that has its update now held before it.
local level = 0
-- One that gave less than a hundredth of what it can hold waits for QUIET. If more comes meanwhile it gives more, and the next
-- wait is as short as ever.
local function afterFlow(build: any, pause: number): number
	local block, now = build.block, build.liquids:currentAmount()
	-- A pump adds and gives in one update, which leaves its level where it was. What it gave is missing from a full one.
	local gave = math.abs((if block.pumpAmount ~= nil then block.liquidCapacity else level) - now)
	return if gave < block.liquidCapacity * LITTLE then pause + FarBuildings.QUIET - FarBuildings.HANDS else pause
end

-- Whether a building has its update in this frame, with Time.delta what it is due: this frame, and what it is owed besides. And for how
-- many ticks from now on it has none, if it waits (EntityGroup's Filter). undrawn: the world isn't drawn in this frame, and is in the next. Then
-- one in view waits for that, if its kind may for as long as both take.
function FarBuildings.turn(
	build: any,
	roused: boolean?,
	owed: number?,
	undrawn: boolean?
): (boolean, number?, ((build: any, pause: number) -> number)?)
	local block = build.block
	local span = spans[block]
	if span == nil then
		learn(build)
		span = spans[block]
	end
	local pause: number? = nil
	local least = passed
	local out = span > passed and (if passing[block] then far else outside)(build, block.clipSize / 2)
	if not out then
		least = if undrawn and not roused then 2 * passed else math.huge
	end
	if span > least then
		local pace = paces[block]
		if pace ~= nil then
			-- as it is when it begins to wait
			local holds = held[build]
			if holds == nil then
				holds = pace(build, span)
				held[build] = holds
			end
			span = holds
		end
		if not out then
			if span > least then
				return false
			end
		elseif span > passed then
			local has
			has, pause = takes(build, span)
			if not has and not roused then
				return false, pause
			end
		end
	end
	held[build] = nil
	Time.delta = own + (owed or 0)
	if pause ~= nil and passing[block] then
		level = build.liquids:currentAmount()
		return true, pause, afterFlow
	end
	return true, pause
end

return FarBuildings
