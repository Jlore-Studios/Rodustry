--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's buildings, updated less often while they are far outside its view: src/view/Turrets, on a client that is in a
-- server's game, asks for each that is awake. The server decides what they do, and sends what turrets, crafters, generators
-- and storage hold, and what is in the cores. What a client's own update does is to go on in between.
--
-- One that is far has its update once in some ticks, with Time.delta that of all the frames since its last, as upstream has it
-- with fewer frames a second. One that comes near has it at once, and MARGIN before it is seen. Each kind waits only as long as
-- it loses nothing by it:
--   ITEMS    what passes on one item in an update, as conveyors, routers and unloaders do. As long as the longest frame
--            (Vars.maxDeltaClient), or a line that leads out of the view would back up into it.
--   LIQUIDS  what passes on a part of what it holds.
--   WORK     what goes by the time that passed: crafters, drills, extractors, generators, menders. A crafter crafts
--            once in an update at most, so a fast one waits for a part of its craftTime.
--
-- Always updated: every other kind (cores, processors, reactors, units' factories and what is being built among them), what has
-- an updateTile of its own, one whose rest ended by its own clock (Idle.luau: that is when a mender mends), and all buildings
-- of a server or of a world of one's own.
local Core = require("../core/arc/Core") :: any
local Rect = require("../core/arc/math/geom/Rect") :: any
local Time = require("../core/arc/util/Time") :: any

local FarBuildings = {}

-- In ticks.
FarBuildings.ITEMS = 4
FarBuildings.LIQUIDS = 8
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
	local ITEMS, LIQUIDS, WORK = FarBuildings.ITEMS, FarBuildings.LIQUIDS, FarBuildings.WORK
	local made: { [any]: number } = {
		[of("distribution/Conveyor", "ConveyorBuild")] = ITEMS,
		[of("distribution/Junction", "JunctionBuild")] = ITEMS,
		[of("distribution/Router", "RouterBuild")] = ITEMS,
		[of("distribution/ItemBridge", "ItemBridgeBuild")] = ITEMS,
		[of("storage/Unloader", "UnloaderBuild")] = ITEMS,
		[of("liquid/Conduit", "ConduitBuild")] = ITEMS,
		[of("liquid/LiquidRouter", "LiquidRouterBuild")] = LIQUIDS,
		[of("production/Pump", "PumpBuild")] = LIQUIDS,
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
	if span > FarBuildings.LIQUIDS and block.craftTime ~= nil then
		-- an overdrive dome has it craft two and a half times as fast
		span = math.min(span, block.craftTime / 3)
	elseif span == FarBuildings.ITEMS and block.hasLiquids and not block.hasItems and block.range ~= nil then
		-- a bridge for liquids is an ItemBridge
		span = FarBuildings.LIQUIDS
	end
	return span
end

-- What the far ones haven't had yet, in ticks.
local owes: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
local left, right, bottom, top = 0, 0, 0, 0
local clock, before, passed = 0, 0, 0

-- A frame of so many ticks begins.
function FarBuildings.begin(delta: number)
	Core.camera:bounds(view)
	local margin = FarBuildings.MARGIN
	left, right = view.x - margin, view.x + view.width + margin
	bottom, top = view.y - margin, view.y + view.height + margin
	before, passed = clock, delta
	clock += delta
end

-- Whether a building has its update in this frame, with Time.delta what it is due.
function FarBuildings.turn(build: any, roused: boolean?): boolean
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
			if (before + id) // span == (clock + id) // span then
				owes[build] = (owes[build] or 0) + passed
				return false
			end
		end
	end
	local owed = owes[build]
	if owed ~= nil then
		owes[build] = nil
		Time.delta = passed + owed
	else
		Time.delta = passed
	end
	return true
end

return FarBuildings
