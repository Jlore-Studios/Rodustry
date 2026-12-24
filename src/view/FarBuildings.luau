--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's buildings, updated less often while they are far outside its view: src/view/Turrets, on a client that is in a
-- server's game, asks for each that is awake. The server decides what they do, and sends what turrets, crafters, generators
-- and storage hold, and what is in the cores. What a client's own update does is to go on in between.
--
-- One that is far has its update once in some ticks, with Time.delta that of all the frames since its last, as upstream has it
-- with fewer frames a second. One that comes near has it at once, and MARGIN before it is seen. Each kind waits only as long as
-- it loses nothing by it:
--   HANDS    what passes on as much as the time that passed allows: unloaders and phase conveyors, whose updates catch up. And
--            liquids' routers, bridges and pumps: an update of theirs passes on more than a pump gives in that time. Conduits
--            hold less, and don't wait.
--   WORK     what goes by the time that passed: crafters, drills, extractors, generators, menders. A crafter crafts
--            once in an update at most, so a fast one waits for a part of its craftTime.
--
-- Always updated: what passes on one item in an update (conveyors, routers, junctions, bridge conveyors): with 4 ticks in each a full
-- titanium conveyor passes a quarter fewer, and a line that leads out of the view would back up into it. Every other kind (cores, processors, reactors, units' factories and what is being built among them), what has
-- an updateTile of its own, one whose rest ended by its own clock (Idle.luau: that is when a mender mends), and all buildings
-- of a server or of a world of one's own.
local Core = require("../core/arc/Core") :: any
local Rect = require("../core/arc/math/geom/Rect") :: any
local Time = require("../core/arc/util/Time") :: any

local FarBuildings = {}

-- In ticks.
FarBuildings.HANDS = 8
FarBuildings.WORK = 12
-- How far outside the view a building is still near, in world units.
FarBuildings.MARGIN = 80

-- The longest wait by a class's updateTile, for the kinds that may wait.
local waits: { [any]: number }? = nil
local function kinds(): { [any]: number }
	if waits ~= nil then
		return waits
	end
	local function of(path: string, class: string): any
		return (require :: any)("../core/world/blocks/" .. path)[class].updateTile
	end
	local HANDS, WORK = FarBuildings.HANDS, FarBuildings.WORK
	local made: { [any]: number } = {
		[of("liquid/LiquidRouter", "LiquidRouterBuild")] = HANDS,
		[of("production/Pump", "PumpBuild")] = HANDS,
		[of("distribution/ItemBridge", "ItemBridgeBuild")] = HANDS,
		[of("storage/Unloader", "UnloaderBuild")] = HANDS,
		[of("production/SolidPump", "SolidPumpBuild")] = WORK,
		[of("production/GenericCrafter", "GenericCrafterBuild")] = WORK,
		[of("production/Drill", "DrillBuild")] = WORK,
		[of("defense/MendProjector", "MendBuild")] = WORK,
		[of("defense/OverdriveProjector", "OverdriveBuild")] = WORK,
		[of("power/ConsumeGenerator", "ConsumeGeneratorBuild")] = WORK,
	}
	waits = made
	return made
end

-- How long a building of a block may wait, in ticks, or 0, by block.
local spans: { [any]: number } = {}
local function spanOf(build: any): number
	local span = kinds()[build.updateTile] or 0
	local block = build.block
	if build.buffer ~= nil then
		-- a bridge conveyor
		span = 0
	elseif block.craftTime ~= nil then
		-- an overdrive dome has it craft two and a half times as fast
		span = math.min(span, block.craftTime / 3)
	end
	return span
end

-- Up to when each that waits has had its updates, by the clock.
local since: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
local left, right, bottom, top = 0, 0, 0, 0
local clock, before, passed = 0, 0, 0
-- Where the view was when all were last asked.
local heldX, heldY, heldWidth, heldHeight = math.huge, 0, 0, 0

-- A frame of so many ticks begins. Returns whether the view has moved so far that who was told to wait has to be asked again: those
-- are MARGIN outside of where it was, so none is seen before that.
function FarBuildings.begin(delta: number): boolean
	Core.camera:bounds(view)
	local margin = FarBuildings.MARGIN
	left, right = view.x - margin, view.x + view.width + margin
	bottom, top = view.y - margin, view.y + view.height + margin
	before, passed = clock, delta
	clock += delta
	local most = margin / 2
	if
		math.abs(view.x - heldX) + math.abs(view.width - heldWidth) < most
		and math.abs(view.y - heldY) + math.abs(view.height - heldHeight) < most
	then
		return false
	end
	heldX, heldY, heldWidth, heldHeight = view.x, view.y, view.width, view.height
	return true
end

-- Whether a building has its update in this frame, with Time.delta what it is due. If not, how many ticks from now it does.
function FarBuildings.turn(build: any, roused: boolean?): (boolean, number?)
	local block = build.block
	local span = spans[block]
	if span == nil then
		span = spanOf(build)
		spans[block] = span
	end
	if span > passed and not roused then
		local x, y, half = build.x, build.y, block.clipSize / 2
		if x + half < left or x - half > right or y + half < bottom or y - half > top then
			-- Each at its own time, so that every frame has as many.
			local id = build.id
			local turn = (clock + id) // span
			if (before + id) // span == turn then
				if since[build] == nil then
					since[build] = before
				end
				return false, (turn + 1) * span - id - clock
			end
		end
	end
	local from = since[build]
	if from ~= nil then
		since[build] = nil
		Time.delta = clock - from
	else
		Time.delta = passed
	end
	return true
end

return FarBuildings
