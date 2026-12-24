--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/Build.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the three validPlace forms are one function.

-- Placing and breaking blocks: the validity checks, and the server calls that start a placement or a break.
--
-- A check that reads the world, the fog or the indexer errors in a game that has made none (Vars.initWorld() makes them).
--
-- Where the port differs from Java:
--   - The three validPlace forms are one function; checkVisible and checkCoreRadius default true, as the shorter
--     forms pass.
--   - A Java read of Tile's block field is blockField (Tile's header); block() reads it too.
--   - `check.build instanceof ConstructBuild` is read off the tile's block: only a ConstructBuild sits on a
--     ConstructBlock upstream.
--   - Rodustry's own: nothing can be placed on the floor that the rules' tag closedFloorTag names. Without the tag, which
--     upstream's rules never have, every check is Java's.
local Events = require("../arc/Events")
local Geometry = require("../arc/math/geom/Geometry")
local Idle = require("../entities/Idle")
local IntSet = require("../arc/struct/IntSet")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Seq = require("../arc/struct/Seq")
local Team = require("../game/Team")
local Tmp = require("../arc/util/Tmp")
local Edges = require("./Edges")
local EventType = require("../game/EventType")
local Sounds = require("../gen/Sounds")

local f32 = Num.f32

local Build = {}

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`Build: {what} isn't set`, 2)
end

local varsModule: any = nil
-- Vars, on first use: requiring it at load would run before the game state exists.
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

-- ConstructBlock, Units and Liquids, on first use too.
local constructBlockModule: any = nil
local function constructBlock(): any
	if constructBlockModule == nil then
		constructBlockModule = (require :: any)("./blocks/ConstructBlock")
	end
	return constructBlockModule
end
local unitsModule: any = nil
local function units(): any
	if unitsModule == nil then
		unitsModule = (require :: any)("../entities/Units")
	end
	return unitsModule
end
local liquidsModule: any = nil
local function liquids(): any
	if liquidsModule == nil then
		liquidsModule = (require :: any)("../content/Liquids")
	end
	return liquidsModule
end

local function world(): any
	local found = vars().world
	if found == nil then
		return missing("Vars.world")
	end
	return found
end

local function tilesize(): number
	return vars().tilesize
end

local function fogControl(): any
	local found = vars().fogControl
	if found == nil then
		return missing("Vars.fogControl")
	end
	return found
end

local function indexer(): any
	local found = vars().indexer
	if found == nil then
		return missing("Vars.indexer")
	end
	return found
end

-- Blocks.air, or the content loader's air where the holder isn't wired (createBaseContent doesn't wire holders).
local function air(): any
	local Blocks = (require :: any)("../content/Blocks")
	if Blocks.air ~= nil then
		return Blocks.air
	end
	local content = vars().content
	if content == nil then
		return nil
	end
	return content:block("air")
end

-- The tag of Rules.tags that names a floor nothing may be built on.
Build.closedFloorTag = "rodustry-closed-floor"

local tmp = IntSet.new()

function Build.beginBreak(unit: any, team: any, x: number, y: number)
	if not Build.validBreak(team, x, y) then
		return
	end

	local tile = world():tileBuilding(x, y)
	-- this should never happen, but it doesn't hurt to check for links
	local prevPercent = f32(1)

	if tile.build ~= nil then
		prevPercent = tile.build:healthf()
	end

	if tile.build ~= nil then
		Idle.settled(tile.build)
	end
	local rotation = if tile.build ~= nil then tile.build.rotation else 0
	local previous = tile:block()

	-- instantly deconstruct if necessary
	if previous.instantDeconstruct then
		local ConstructBlock = constructBlock()
		ConstructBlock.deconstructFinish(tile, previous, unit)
		return
	end

	local ConstructBlock = constructBlock()
	local sub = ConstructBlock.get(previous.size)

	local prevBuild = Seq.new(1)
	if tile.build ~= nil then
		prevBuild:add(tile.build)
		tile.build:onDeconstructed(unit)
		tile.build.dead = true
	end

	tile:setBlock(sub, team, rotation)
	local build = tile.build
	build:setDeconstruct(previous)
	build.prevBuild = prevBuild
	tile.build.health = f32(tile.build.maxHealth * prevPercent)
	if vars().indexer ~= nil then
		vars().indexer:notifyHurt(tile.build)
	end

	if unit ~= nil and unit:getControllerName() ~= nil then
		tile.build.lastAccessed = unit:getControllerName()
	end

	Events.fire(EventType.BlockBuildBeginEvent.new(tile, team, unit, true))
end

-- Places a ConstructBlock at this location. To preserve bandwidth, a config is only passed in the case of
-- instant-place blocks.
function Build.beginPlace(unit: any, result: any, team: any, x: number, y: number, rotation: number, placeConfig: any?)
	if not Build.validPlace(result, team, x, y, rotation) then
		return
	end

	local state = vars().state
	local tile = world():tile(x, y)

	-- just in case
	if tile == nil then
		return
	end

	-- auto-rotate the block to the correct orientation and bail out
	if tile:team() == team and tile.blockField == result and tile.build ~= nil and tile.blockField.quickRotate then
		if unit ~= nil and unit:getControllerName() ~= nil then
			tile.build.lastAccessed = unit:getControllerName()
		end
		local previous = tile.build.rotation
		tile.build.rotation = Mathf.mod(rotation, 4)
		tile.build:updateProximity()
		tile.build:noSleep()
		local Fx = (require :: any)("../content/Fx")
		Fx.rotateBlock:at(tile.build.x, tile.build.y, tile.build.block.size)
		Events.fire(EventType.BuildRotateEvent.new(tile.build, unit, previous))
		if not vars().headless then
			Sounds.blockRotate:at(tile.build, f32(1 + Mathf.range(f32(0.1))), 1)
		end
		return
	end

	-- repair derelict tile
	if
		tile:team() == Team.derelict
		and team ~= Team.derelict
		and tile.blockField == result
		and tile.build ~= nil
		and tile.blockField.allowDerelictRepair
		and state.rules.derelictRepair
	then
		tile.build.rotation = rotation
		tile.build:changeTeam(team) -- and has it no longer rest (Idle.luau)
		tile.build.enabled = true
		if tile.build.power ~= nil then
			tile.build.power.links:clear()
			tile.build:powerGraphRemoved()
		end
		tile.build:checkAllowUpdate()
		tile.build:updateProximity()
		tile.build:onRepaired()
		world().tileChanges += 1 -- repair should count as a tile change

		if unit ~= nil and unit:getControllerName() ~= nil then
			tile.build.lastAccessed = unit:getControllerName()
		end

		local ConstructBlock = constructBlock()
		if ConstructBlock.isVisibleTile(team, tile.x, tile.y) then
			result.placeEffect:at(tile:drawx(), tile:drawy(), result.size)
			local Fx = (require :: any)("../content/Fx")
			Fx.rotateBlock:at(tile.build.x, tile.build.y, tile.build.block.size)
			ConstructBlock.playRepairSound(team, tile)
		end

		Events.fire(EventType.BlockBuildEndEvent.new(tile, unit, team, false, tile.build:config()))
		return
	end

	-- break all props in the way
	tile:getLinkedTilesAs(result, function(out: any)
		if out.blockField ~= air() and out.blockField.alwaysReplace then
			out.blockField.breakEffect:at(out:drawx(), out:drawy(), out.blockField.size, out.blockField.mapColor)
			out:remove()
		end
	end)

	-- complete it immediately
	if result.instantBuild then
		Events.fire(EventType.BlockBuildBeginEvent.new(tile, team, unit, false))
		result:placeBegan(tile, tile.blockField, unit)
		local ConstructBlock = constructBlock()
		ConstructBlock.constructFinish(tile, result, unit, Num.int8(rotation), team, placeConfig)
		return
	end

	local previous = tile:block()
	local ConstructBlock = constructBlock()
	local sub = ConstructBlock.get(result.size)
	local prevBuild = Seq.new(9)

	result:beforePlaceBegan(tile, previous)
	tmp:clear()

	tile:getLinkedTilesAs(result, function(t: any)
		if t.build ~= nil and t.build.team == team and tmp:add(t.build.id) then
			prevBuild:add(t.build)
		end
	end)

	tile:setBlock(sub, team, rotation)

	local build = tile.build

	build:setConstruct(if previous.size == sub.size then previous else air(), result)
	build.prevBuild = prevBuild
	if unit ~= nil and unit:getControllerName() ~= nil then
		build.lastAccessed = unit:getControllerName()
	end

	Events.fire(EventType.BlockBuildBeginEvent.new(tile, team, unit, false))

	result:placeBegan(tile, previous, unit)
end

-- Whether a tile can be placed at this location by this team.
function Build.validPlace(
	blockType: any,
	team: any,
	x: number,
	y: number,
	rotation: number,
	checkVisible: boolean?,
	checkCoreRadius: boolean?
): boolean
	local visible = if checkVisible == nil then true else checkVisible
	local coreRadius = if checkCoreRadius == nil then true else checkCoreRadius
	return Build.validPlaceIgnoreUnits(blockType, team, x, y, rotation, visible, coreRadius)
		and Build.checkNoUnitOverlap(blockType, x, y)
end

-- Whether a tile can be placed at this location by this team.
function Build.checkNoUnitOverlap(blockType: any, x: number, y: number): boolean
	if not blockType.solid and not blockType.solidifes then
		return true
	end
	local ts = tilesize()
	local size = blockType.size * ts
	return not units().anyEntities(
		f32(f32(x * ts + blockType.offset) - size / 2),
		f32(f32(y * ts + blockType.offset) - size / 2),
		size,
		size
	)
end

-- Whether a tile can be placed at this location by this team. Ignores units at this location.
function Build.validPlaceIgnoreUnits(
	blockType: any,
	team: any,
	x: number,
	y: number,
	rotation: number,
	checkVisible: boolean,
	checkCoreRadius: boolean
): boolean
	local state = vars().state
	local rules = state.rules
	-- the wave team can build whatever they want as long as it's visible - banned blocks are not applicable
	if
		blockType == nil
		or (
			not rules.editor
			and checkVisible
			and (
				not blockType:environmentBuildable()
				or (
					not blockType:isPlaceable()
					and not (rules.waves and team == rules.waveTeam and blockType:isVisible())
				)
			)
		)
	then
		return false
	end

	local ts = tilesize()
	if not rules.editor and checkCoreRadius and not (not checkVisible and team == Team.derelict) then
		-- find closest core, if it doesn't match the team, placing is not legal
		if rules.polygonCoreProtection then
			local mindst = f32(3.4028235e38) -- Float.MAX_VALUE
			local closest: any = nil
			for _, data in state.teams.active do
				if data.team:rules().protectCores then
					for _, core in data.cores do
						local dst = core:dst2(f32(x * ts + blockType.offset), f32(y * ts + blockType.offset))
						if dst < mindst then
							closest = core
							mindst = dst
						end
					end
				end
			end
			if closest ~= nil and closest.team ~= team then
				return false
			end
		elseif
			state.teams:anyEnemyCoresWithinBuildRadius(
				team,
				f32(x * ts + blockType.offset),
				f32(y * ts + blockType.offset)
			)
		then
			return false
		end
	end

	local w = world()
	local tile = w:tile(x, y)

	if tile == nil then
		return false
	end

	if not blockType:canPlaceOn(tile, team, rotation) then
		return false
	end

	-- floors have different checks
	if blockType:isFloor() then
		if blockType:isOverlay() then
			return tile:overlay() ~= blockType
		end
		return tile:floor() ~= blockType
	end

	-- campaign darkness check
	if not blockType.ignoreBuildDarkness and w:getDarkness(x, y) >= 3 then
		return false
	end

	if
		not blockType.requiresWater
		and not Build.contactsShallows(tile.x, tile.y, blockType)
		and not blockType.placeableLiquid
	then
		return false
	end

	-- check limits for non-AI teams
	if blockType:isOverPlacementLimit(team) then
		return false
	end

	local offsetx = Num.idiv(-(blockType.size - 1), 2)
	local offsety = Num.idiv(-(blockType.size - 1), 2)
	-- Rodustry's own: a mode can name a floor that nothing may stand on (Tower Defense's path). The rules' tags are saved
	-- and sent with them, so every side agrees.
	local closedFloor = rules.tags:get(Build.closedFloorTag)
	local Liquids = liquids()
	local ConstructBlock = constructBlock()

	for dx = 0, blockType.size - 1 do
		for dy = 0, blockType.size - 1 do
			local wx = dx + offsetx + tile.x
			local wy = dy + offsety + tile.y

			local check = w:tile(wx, wy)
			if check ~= nil and check.build ~= nil and blockType.rotate then
				Idle.settled(check.build)
			end

			if
				check == nil -- nothing there
				or (blockType.size == 2 and w:getDarkness(wx, wy) >= 3)
				or (rules.staticFog and rules.fog and not fogControl():isDiscovered(team, wx, wy))
				or (
					check:floor():isDeep()
					and not blockType.floating
					and not blockType.requiresWater
					and not blockType.placeableLiquid
				) -- deep water
				or (not rules.derelictRepair and check:team() == Team.derelict and check.build ~= nil)
				or (
					blockType == check:block()
					and check.build ~= nil
					and rotation == check.build.rotation
					and blockType.rotate
					and not (blockType == check.blockField and team ~= Team.derelict and check:team() == Team.derelict)
				) -- same block, same rotation
				or not check:interactable(team) -- cannot interact
				or (closedFloor ~= nil and check:floor().name == closedFloor)
				or (not check:floor().placeableOn and not blockType.ignoreBuildDarkness) -- solid floor
				-- when you have a payload, you cannot place blocks on things, even if normal placement rules allow
				-- it. this is a hack that assumes checkVisible = true means it's coming from a payload
				or (not checkVisible and checkCoreRadius and not check:block().alwaysReplace)
				or not (
					(
						(
							blockType:canReplace(check:block())
							or (check.build ~= nil and check.build:canBeReplaced(blockType))
							or (
								blockType == check.blockField
								and team ~= Team.derelict
								and check:team() == Team.derelict
							)
						) -- can replace type OR can replace derelict block of same type
						or (
							check.build ~= nil
							and ConstructBlock.instanceOf(check.blockField)
							and check.build.current == blockType
							and check:centerX() == tile.x
							and check:centerY() == tile.y
						) -- same type in construction
					)
					and blockType
						:bounds(tile.x, tile.y, Tmp.r1)
						:grow(f32(0.01))
						:contains(check:block():bounds(check:centerX(), check:centerY(), Tmp.r2))
				) -- no replacement
				or (blockType.requiresWater and check:floor().liquidDrop ~= Liquids.water) -- requires water but none found
			then
				return false
			end
		end
	end

	if
		rules.placeRangeCheck
		and checkCoreRadius
		and not state:isEditor()
		and Build.getEnemyOverlap(blockType, team, x, y) ~= nil
	then
		return false
	end

	return true
end

function Build.getEnemyOverlap(block: any, team: any, x: number, y: number): any
	local ts = tilesize()
	return indexer():findEnemyTile(
		team,
		f32(x * ts + block.size),
		f32(y * ts + block.size),
		f32(block.placeOverlapRange + 4),
		function(b: any): boolean
			return b.team:rules().checkPlacement
		end
	)
end

function Build.contactsGround(x: number, y: number, block: any): boolean
	local w = world()
	if block:isMultiblock() then
		for _, point in Edges.getEdges(block.size) do
			local tile = w:tile(x + point.x, y + point.y)
			if tile ~= nil and not tile:floor().isLiquid then
				return true
			end
		end
	else
		for _, point in Geometry.d4Field do
			local tile = w:tile(x + point.x, y + point.y)
			if tile ~= nil and not tile:floor().isLiquid then
				return true
			end
		end
	end
	return false
end

function Build.contactsShallows(x: number, y: number, block: any): boolean
	local w = world()
	if block:isMultiblock() then
		for _, point in block:getInsideEdges() do
			local tile = w:tile(x + point.x, y + point.y)
			if tile ~= nil and not tile:floor():isDeep() then
				return true
			end
		end

		for _, point in block:getEdges() do
			local tile = w:tile(x + point.x, y + point.y)
			if tile ~= nil and not tile:floor():isDeep() then
				return true
			end
		end
	else
		for _, point in Geometry.d4Field do
			local tile = w:tile(x + point.x, y + point.y)
			if tile ~= nil and not tile:floor():isDeep() then
				return true
			end
		end
		local tile = w:tile(x, y)
		return tile ~= nil and not tile:floor():isDeep()
	end
	return false
end

-- Whether the tile at this position is breakable by this team.
function Build.validBreak(team: any, x: number, y: number): boolean
	local tile = world():tile(x, y)
	return tile ~= nil
		and tile:block() ~= air()
		and (tile:block():canBreak(tile) and (tile:breakable() or vars().state.rules.allowEnvironmentDeconstruct))
		and tile:interactable(team)
end

return Build
