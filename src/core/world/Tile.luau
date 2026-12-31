--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/Tile.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the differences listed below, and setTeams lets a host rest (Threads.rest) and tells each building once (BuildingComp.gather).

-- A tile in the world grid.
--
-- What needs a global the host has not made (Vars.world, or on a client Vars.renderer) errors, naming it. Vars.pathfinder
-- and Vars.indexer are nil until Vars.initWorld() makes them, and what only tells them of a change is skipped until then.
--
-- Where the port differs from Java:
-- - block, floor and overlay are both fields and methods in Java; here the fields take a Field suffix (CLAUDE.md,
--   rule 3), and block(), floor() and overlay() read them.
-- - relativeTo has four forms in Java: relativeTo(Tile) and relativeTo(int, int) on the tile, and static
--   relativeTo(int, int, int, int) and relativeTo(float, float, float, float). One method covers them all, telling
--   the static forms from the instance ones by their numbers and the Tile form from the coordinates by its
--   argument, as Vec2's statics do; the int static's name takes an Int suffix.
-- - getPackedData returns a long, which is two unsigned 32-bit halves (Long): hi, lo. setPackedData takes
--   packedHi, packedLo. The layout is the @Struct one Tile.PackedTileData generates (extraData in the low 32 bits,
--   then data, floorData and overlayData a byte each going up).
-- - Position's default methods the tile doesn't define itself are copied (Tile.angleTo = Position.angleTo).
-- - The @Remote statics (setTileBlocks, fillTileFloors, buildHealthUpdate and the rest) are module functions;
--   Call runs them. setFloor, setOverlay and setTeam each cover their static @Remote form too.
-- - tileSet is an ordered set, as BuildingComp's tmpTiles is and for its reason: Java's order is arbitrary.
-- - setBlock returns early where a map being made sets a block without a building over itself. It changes nothing there.
-- - data, floorData, overlayData, extraData and changing are the class's own, 0 and false, until a tile has others, and so is an
--   overlay of air. A map has hundreds of thousands of tiles, and Luau makes room for a power of two: with four fields one takes
--   176 bytes, with up to eight 304, and with the ten it had 560. So whoever writes a 0 asks first whether it is one already
--   (tests/Memory.spec).
-- - A wall's darkness is its tile's data, and a third of a large map is walls: shade gives a tile a class of that darkness in place of a
--   fifth field. It answers as Tile (getmetatable), and a tile whose data is written has its own again.
-- - So has a tile under a building: ground gives it a class of its floor and its overlay, and its building takes the floor's room.
-- - changing is no field while a block is set, but a list of the tiles that are (changing below): nothing else asks for it.
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Geometry = require("../arc/math/geom/Geometry")
local Image = require("../arc/scene/ui/Image")
local IntSet = require("../arc/struct/IntSet")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local OrderedSet = require("../arc/struct/OrderedSet")
local Point2 = require("../arc/math/geom/Point2")
local Position = require("../arc/math/geom/Position")
local Scaling = require("../arc/util/Scaling")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")

local f32 = Num.f32
local idiv = Num.idiv
local int8 = Num.int8
local int16 = Num.int16
local int32 = Num.int32

local tileChange = EventType.TileChangeEvent.new()
local preChange = EventType.TilePreChangeEvent.new()
local floorChange = EventType.TileFloorChangeEvent.new()
local overlayChange = EventType.TileOverlayChangeEvent.new()

local tileSet = OrderedSet.new()
local staleGraphs = IntSet.new()

local Tile = {}
Tile.__index = Tile

-- What every tile has that has none of its own.
Tile.data = 0
Tile.floorData = 0
Tile.overlayData = 0
Tile.extraData = 0
Tile.changing = false
-- Whether its class is one that has some of its fields (shade, ground).
Tile.classed = false
-- Blocks.air, once there is a tile (bare).
Tile.overlayField = nil :: any

type Fields = {
	-- Extra data for specific blocks. Only saved if Block.saveData is true.
	data: number,
	floorData: number,
	overlayData: number,
	-- Even more data for blocks.
	extraData: number,
	-- Tile entity, usually nil.
	build: any,
	x: number,
	y: number,
	blockField: any,
	floorField: any,
	overlayField: any,
	changing: boolean,
	classed: boolean,
}

export type Tile = typeof(setmetatable({} :: Fields, Tile))

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`Tile: {what} isn't set`, 3)
end

-- Vars, on first use: requiring it at load would run before the game state exists.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

-- Blocks.air, or the content loader's air where the holder isn't wired (createBaseContent doesn't wire holders).
local Blocks: any = nil
local function air(): any
	Blocks = Blocks or (require :: any)("../content/Blocks")
	if Blocks.air ~= nil then
		return Blocks.air
	end
	local content = vars().content
	if content == nil then
		return nil
	end
	return content:block("air")
end

local function world(): any
	local found = vars().world
	if found == nil then
		return missing("Vars.world")
	end
	return found
end

-- Another floor, overlay, block or building: what is kept of the map's writing (MapBytes) hears of it.
local function touched(tile: any)
	local found = vars().world
	local kept = found ~= nil and found.tiles ~= nil and found.tiles.kept
	if kept then
		kept:touch(tile.x, tile.y)
	end
end

-- Vars.renderer: nil until a client makes one (view, roblox).
local function renderer(): any
	local found = vars().renderer
	if found == nil then
		return missing("Vars.renderer")
	end
	return found
end

local CallModule: any = nil
local function Call(): any
	CallModule = CallModule or (require :: any)("../gen/Call")
	return CallModule
end

local function newGraph(): any
	return (require :: any)("./blocks/power/PowerGraph").new()
end

local function tilesize(): number
	return vars().tilesize
end

-- A block, or the one with this id.
local function resolve(value: any): any
	if type(value) == "number" then
		local content = vars().content
		if content == nil then
			return missing("Vars.content")
		end
		return content:block(value)
	end
	return value
end

-- The blocks that asFloor() gave as floors: a big map has a few of them on hundreds of thousands of tiles.
local floors: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function floorOf(value: any): any
	local block = resolve(value)
	if block == nil or floors[block] then
		return block
	end
	block = block:asFloor()
	floors[block] = true
	return block
end

function Tile.new(x: number, y: number, floor: any?, overlay: any?, wall: any?): Tile
	-- With its fields named, a table is made with room for them at once.
	local self: Tile = setmetatable({ x = 0, y = 0, blockField = nil, floorField = nil } :: any, Tile) :: any
	Tile.construct(self, x, y, floor, overlay, wall)
	return self
end

-- The overlay a new tile is to hold: none if it is air, which the class has. Without any, as a damaged save's, Java's tile has
-- null and fails as soon as the map's end is read. Here it would pass for air, so it fails now.
local function bare(overlay: any): any
	local nothing = air()
	Tile.overlayField = nothing
	if overlay == nil and nothing ~= nil then
		error("NullPointerException: a tile without an overlay", 0)
	end
	return if overlay == nothing then nil else overlay
end

-- Tile.changing's tiles: those whose block is being set.
local changing: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- A class that holds what many tiles have the same of, and is Tile for whoever asks.
local function classOf(held: any): any
	held.classed = true
	held.__index = held
	held.__metatable = Tile
	held.__tostring = Tile.__tostring
	return setmetatable(held, Tile)
end

-- By a wall's darkness, what a tile of it has for a class.
local shades: { [number]: any } = {}

-- tile.data = data, for World.addDarkness.
function Tile.shade(tile: Tile, data: number)
	if tile.data == data then
		return
	end
	-- One without data of its own that has 0 has no shade yet: there is none of 0.
	if tile.data ~= 0 or tile.classed or rawget(tile :: any, "data") ~= nil or getmetatable(tile :: any) ~= Tile then
		tile.data = data
		return
	end
	local shade = shades[data]
	if shade == nil then
		shade = classOf({ data = data })
		shades[data] = shade
	end
	setmetatable(tile :: any, shade)
end

-- By a floor and an overlay, what a tile of them under a building has for a class.
local grounds: { [any]: { [any]: any } } = {}

-- Makes room for a building in a tile that is about to get one: its floor and its overlay are its class's from here on. One that
-- gets others has its own again, as one has whose class is there for something else.
local function ground(tile: any)
	if tile.classed or getmetatable(tile) ~= Tile then
		return
	end
	local floor, overlay = tile.floorField, tile.overlayField
	local overlays = grounds[floor]
	if overlays == nil then
		overlays = {}
		grounds[floor] = overlays
	end
	local class = overlays[overlay]
	if class == nil then
		class = classOf({ floorField = floor, overlayField = overlay })
		overlays[overlay] = class
	end
	tile.floorField, tile.overlayField = nil, nil
	setmetatable(tile, class)
end

-- Makes `count` tiles alike in a map's array, from an index on, as Tile.new does one by one. Returns false, having done
-- nothing, if any of it takes more than that: a block with a building, one that is drawn with the walls, or a world that
-- isn't being made.
function Tile.newRun(
	array: { any },
	width: number,
	from: number,
	count: number,
	floor: any,
	overlay: any,
	wall: any
): boolean
	local floorField, overlayField, blockField = floorOf(floor), floorOf(overlay), resolve(wall)
	if
		floorField == nil
		or overlayField == nil
		or blockField == nil
		or blockField:hasBuilding()
		or blockField:isStatic()
		or not world():isGenerating()
		or width > 32767
		or (from + count) // width > 32767
	then
		return false
	end
	local own = bare(overlayField)
	for i = from, from + count - 1 do
		local tile: any =
			setmetatable({ x = i % width, y = i // width, blockField = blockField, floorField = floorField }, Tile)
		if own ~= nil then
			tile.overlayField = own
		end
		array[i + 1] = tile
	end
	return true
end

-- Sets the block of `count` tiles of a map's array, from an index on, as setBlock does one by one.
function Tile.setRun(array: { any }, from: number, count: number, block: any)
	-- setBlock's shortcut, for a block that isn't told either.
	local quiet = world():isGenerating()
		and not block:hasBuilding()
		and not block:isMultiblock()
		and block.blockChanged == (require :: any)("./Block").blockChanged
	for i = from + 1, from + count do
		local tile = array[i]
		if quiet and tile.build == nil and getmetatable(tile) == Tile then
			tile.blockField = block
		else
			tile:setBlock(block)
		end
	end
end

-- The constructor, for a subclass (EditorTile) to run on its own instance: it calls the subclass's changeBuild.
function Tile.construct(self: Tile, x: number, y: number, floor: any?, overlay: any?, wall: any?)
	self.x = int16(x)
	self.y = int16(y)

	if floor == nil then
		local a = air()
		if a == nil then
			missing("Vars.content")
		end
		self.blockField = a
		self.floorField = a
		bare(a)
		return
	end

	self.floorField = floorOf(floor)
	local own = bare(floorOf(overlay))
	if own ~= nil then
		self.overlayField = own
	end
	self.blockField = resolve(wall)

	-- Update the entity and create it if needed.
	if self.blockField:hasBuilding() then
		self:changeBuild(Team.derelict, function()
			return self.blockField:newBuilding()
		end, 0)
	end
	self:changed()
end

-- Whether x is a Tile: its class, or a superclass of its class, is Tile.
function Tile.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Tile then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Returns this tile's position as a packed point.
function Tile.pos(self: Tile): number
	return Point2.pack(self.x, self.y)
end

-- This tile's position, packed to the world width - for use in width*height arrays.
function Tile.array(self: Tile): number
	return self.x + self.y * world().tiles.width
end

-- relativeTo(Tile) and relativeTo(int, int) on the tile; the static relativeTo(int, int, int, int) and
-- relativeTo(float, float, float, float) when the receiver is the class. Return relative rotation to a coordinate.
-- Returns -1 if the coordinate is not near this tile.
function Tile.relativeTo(self: any, a: any, b: number?, c: number?): number
	if type(self) == "number" then
		-- The static forms, called with numbers: (x, y, cx, cy) sits in (self, a, b, c).
		local x, y, cx, cy = self, a, b :: number, c :: number
		if math.abs(x - cx) > math.abs(y - cy) then
			if x <= cx - 1 then
				return 0
			end
			if x >= cx + 1 then
				return 2
			end
		else
			if y <= cy - 1 then
				return 1
			end
			if y >= cy + 1 then
				return 3
			end
		end
		return -1
	end
	if type(a) == "table" then
		return Tile.relativeToInt(self.x, self.y, a.x, a.y)
	end
	return Tile.relativeToInt(self.x, self.y, a, b :: number)
end

function Tile.relativeToInt(x: number, y: number, cx: number, cy: number): number
	if x == cx and y == cy - 1 then
		return 1
	end
	if x == cx and y == cy + 1 then
		return 3
	end
	if x == cx - 1 and y == cy then
		return 0
	end
	if x == cx + 1 and y == cy then
		return 2
	end
	return -1
end

function Tile.absoluteRelativeTo(self: Tile, cx: number, cy: number): number
	-- Very straightforward for odd sizes.
	if self.blockField.size % 2 == 1 then
		return Tile.relativeTo(self.x, self.y, cx, cy)
	end
	-- Need offsets here.
	if math.abs(self.x - cx + 0.5) > math.abs(self.y - cy + 0.5) then
		if self.x + 0.5 <= cx - 1 then
			return 0
		end
		if self.x + 0.5 >= cx + 1 then
			return 2
		end
	else
		if self.y + 0.5 <= cy - 1 then
			return 1
		end
		if self.y + 0.5 >= cy + 1 then
			return 3
		end
	end
	return -1
end

-- Returns the flammability of the tile. Used for fire calculations. Takes flammability of floor liquid into account.
function Tile.getFlammability(self: Tile): number
	if self.blockField == air() then
		if self.floorField.liquidDrop ~= nil then
			return self.floorField.liquidDrop.flammability
		end
		return 0
	elseif self.build ~= nil then
		local result = 0
		local block, build = self.blockField, self.build

		if block.hasItems and build.items:total() > 0 then
			local sum = build.items:sum(function(item: any, amount: number): number
				return f32(item.flammability * amount)
			end)
			result = f32(
				result
					+ f32(
						f32(sum / math.max(block.itemCapacity, 1))
							* Mathf.clamp(f32(block.itemCapacity / f32(2.4)), 1, 3)
					)
			)
		end

		if block.hasLiquids then
			local sum = build.liquids:sum(function(liquid: any, amount: number): number
				return f32(f32(liquid.flammability * amount) / f32(1.6))
			end)
			result = f32(
				result
					+ f32(
						f32(sum / Num.max(block.liquidCapacity, 1)) * Mathf.clamp(f32(block.liquidCapacity / 30), 1, 2)
					)
			)
		end

		return result
	end
	return 0
end

function Tile.inMapArea(self: Tile): boolean
	return world():isInMapArea(self.x, self.y)
end

function Tile.worldx(self: Tile): number
	return self.x * tilesize()
end

function Tile.worldy(self: Tile): number
	return self.y * tilesize()
end

-- TODO: this method is misleading and buggy for non-center tiles.
function Tile.drawx(self: Tile): number
	return self:block().offset + self:worldx()
end

function Tile.drawy(self: Tile): number
	return self:block().offset + self:worldy()
end

function Tile.isDarkened(self: Tile): boolean
	return self.blockField:isDarkened(self)
end

function Tile.floor(self: Tile): any
	return self.floorField
end

function Tile.block(self: Tile): any
	return self.blockField
end

function Tile.overlay(self: Tile): any
	return self.overlayField
end

-- Internal method for data patches - do not use!!
function Tile.updateBlockReference(self: Tile, block: any)
	self.blockField = block
	touched(self)
end

function Tile.cblock(self: Tile): any
	return self.blockField
end

function Tile.team(self: Tile): any
	return self.build == nil and Team.derelict or self.build.team
end

-- Do not call unless you know what you are doing! This does not update the indexer! The static
-- setTeam(build, team) is the @Remote one; one method covers both, told apart by the receiver's metatable.
function Tile.setTeam(self: any, a: any)
	if not Tile.instanceOf(self) then
		-- The static form, for a building.
		if self ~= nil then
			self:changeTeam(a)
		end
		return
	end
	if self.build ~= nil then
		self.build.team = a
	end
end

function Tile.isCenter(self: Tile): boolean
	return self.build == nil or self.build.tile == self
end

function Tile.centerX(self: Tile): number
	return self.build == nil and self.x or self.build.tile.x
end

function Tile.centerY(self: Tile): number
	return self.build == nil and self.y or self.build.tile.y
end

function Tile.getTeamID(self: Tile): number
	return self:team().id
end

-- team is derelict and rotation 0 when left out, and entityprov the block's newBuilding.
function Tile.setBlock(self: Tile, type: any, team: any?, rotation: number?, entityprov: (() -> any)?)
	-- A shortcut of the port's: while a map is made nobody is told of a change, so without a building before or after,
	-- the block and the call below are all there is to it. A map's save and its filters do it to every tile. The
	-- editor's tiles count what they are told.
	if
		self.build == nil
		and getmetatable(self :: any) == Tile
		and world():isGenerating()
		and not type:hasBuilding()
		and not type:isMultiblock()
	then
		self.blockField = type
		type:blockChanged(self)
		return
	end

	changing[self] = true

	if type:isStatic() or self.blockField:isStatic() then
		self:recache()
		self:recacheWall()
	end

	local buildTeam = if type.forceTeam ~= nil then type.forceTeam elseif team == nil then Team.derelict else team

	self:preChanged()

	self.blockField = type
	self:changeBuild(buildTeam, entityprov or function(): any
		return type:newBuilding()
	end, Mathf.modInt(if rotation == nil then 0 else rotation, 4))

	if self.build ~= nil then
		self.build.team = buildTeam
	end

	-- set up multiblock
	if self.blockField:isMultiblock() then
		local block = self.blockField
		local offset = -idiv(block.size - 1, 2)
		local entity = self.build

		-- two passes: first one clears, second one sets
		for pass = 0, 1 do
			for dx = 0, block.size - 1 do
				for dy = 0, block.size - 1 do
					local worldx = dx + offset + self.x
					local worldy = dy + offset + self.y
					if not (worldx == self.x and worldy == self.y) then
						local other = world():tile(worldx, worldy)

						if other ~= nil then
							if pass == 0 then
								-- first pass: delete existing blocks - this should automatically trigger removal if
								-- overlap exists
								--TODO pointless setting air to air?
								other:setBlock(air())
							else
								-- second pass: assign changed data
								-- assign entity and type to blocks, so they act as proxies for this one
								if entity ~= nil then
									ground(other)
								end
								other.build = entity
								other.blockField = block
								touched(other)
							end
						end
					end
				end
			end
		end

		self.build = entity
		self.blockField = block
	end

	touched(self)
	self:changed()
	changing[self] = nil

	self.blockField:blockChanged(self)
end

-- setFloor(Floor) sets this tile's floor; the static setFloor(tile, floor, overlay) is the @Remote one. One
-- method covers both, told apart by the overlay argument, as Vec2's statics are by theirs.
function Tile.setFloor(self: Tile, type: any, overlay: any?)
	if overlay ~= nil then
		self:setFloor(type:asFloor())
		self:setOverlay(overlay)
		return
	end
	if self.floorField == type then
		return
	end

	local prev = self.floorField
	self.floorField = type
	touched(self)

	if not vars().headless and not world():isGenerating() and not self:isEditorTile() then
		renderer().blocks:removeFloorIndex(self)
	end

	self:recache()
	if self.build ~= nil then
		self.build:onProximityUpdate()
	end
	local pathfinder = vars().pathfinder
	if not world():isGenerating() and pathfinder ~= nil and not vars().state:isEditor() then
		pathfinder:updateTile(self)
	end

	if not world():isGenerating() then
		Events.fire(floorChange:set(self, prev, type))
	end

	if self.floorField ~= prev then
		self.floorField:floorChanged(self)
	end
end

-- Whether this tile is an editor tile. Always false in the game; the editor's tile subclass says true.
function Tile.isEditorTile(_self: Tile): boolean
	return false
end

-- Sets the block to air.
function Tile.setAir(self: Tile)
	self:setBlock(air())
end

-- circle(int, Cons<Tile>). Java's circle(int, Intc2), which hands out coordinates, is circleIntc2.
function Tile.circle(self: Tile, radius: number, cons: (any) -> ())
	local found = world()
	self:circleIntc2(radius, function(x: number, y: number)
		cons(found:rawTile(x, y))
	end)
end

function Tile.circleIntc2(self: Tile, radius: number, cons: (number, number) -> ())
	Geometry.circle(self.x, self.y, world():width(), world():height(), radius, cons)
end

function Tile.getFloorColor(self: Tile): any
	return self.floorField:getColor(self)
end

function Tile.recacheWall(self: Tile)
	if not vars().headless and not world():isGenerating() then
		renderer().blocks:recacheWall(self)
	end
end

function Tile.recache(self: Tile)
	if not vars().headless and not world():isGenerating() then
		local found = renderer()
		found.blocks.floor:recacheTile(self)
		found.minimap:update(self)
		found.blocks:invalidateTile(self)
		found.blocks:addFloorIndex(self)
		--update neighbor tiles as well
		for _, p in Geometry.d8Field do
			local other = world():tile(self.x + p.x, self.y + p.y)
			if other ~= nil then
				found.blocks.floor:recacheTile(other)
			end
		end
	end
end

function Tile.remove(self: Tile)
	-- this automatically removes multiblock references to this block
	self:setBlock(air())
end

-- remove()s this tile, except it's synced across the network.
function Tile.removeNet(self: Tile)
	Call().removeTile(self)
end

-- set()s this tile, except it's synced across the network.
function Tile.setNet(self: Tile, block: any, team: any?, rotation: number?)
	Call().setTile(self, block, if team == nil then Team.derelict else team, if rotation == nil then 0 else rotation)
end

-- set()s this tile, except it's synced across the network.
function Tile.setFloorNet(self: Tile, floor: any, overlay: any?)
	Call().setFloor(self, floor, if overlay == nil then air() else overlay)
end

-- set()s this tile, except it's synced across the network.
function Tile.setOverlayNet(self: Tile, overlay: any)
	Call().setOverlay(self, overlay)
end

function Tile.overlayID(self: Tile): number
	return self.overlayField.id
end

function Tile.blockID(self: Tile): number
	return self.blockField.id
end

function Tile.floorID(self: Tile): number
	return self.floorField.id
end

-- The static @Remote setOverlay(tile, overlay) does the same, so it is this one.
function Tile.setOverlay(self: Tile, block: any)
	if self.overlayField == block then
		return
	end

	local prev = self.overlayField

	self.overlayField = block
	touched(self)

	self:recache()

	if not world():isGenerating() then
		Events.fire(overlayChange:set(self, prev, self.overlayField))
	end

	if not world():isGenerating() and self.build ~= nil then
		self.build:onProximityUpdate()
	end
end

-- Sets the overlay without a recache.
function Tile.setOverlayQuiet(self: Tile, block: any)
	self.overlayField = block
	touched(self)
end

function Tile.clearOverlay(self: Tile)
	self:setOverlay(air())
end

function Tile.passable(self: Tile): boolean
	return not (
		(self.floorField.solid and (self.blockField == air() or self.blockField.solidifes))
		or (self.blockField.solid and (not self.blockField.destructible and not self.blockField.update))
	)
end

-- Whether this block was placed by a player/unit.
function Tile.synthetic(self: Tile): boolean
	return self.blockField:synthetic()
end

function Tile.solid(self: Tile): boolean
	return self.blockField.solid or self.floorField.solid or (self.build ~= nil and self.build:checkSolid())
end

function Tile.breakable(self: Tile): boolean
	return self.blockField.destructible or self.blockField.breakable or self.blockField.update
end

-- Whether the floor on this tile deals damage or can be drowned on.
function Tile.dangerous(self: Tile): boolean
	return not self.blockField.solid and (self.floorField:isDeep() or self.floorField:damages())
end

function Tile.isDeep(self: Tile): boolean
	return self.blockField == air() and self.floorField:isDeep()
end

-- Iterates through the list of all tiles linked to this multiblock, or just itself if it's not a multiblock.
-- The result contains all linked tiles, including this tile itself. The Seq forms are the same method, told from
-- the Cons one by their argument: a Seq is cleared, filled and returned.
function Tile.getLinkedTiles(self: Tile, cons: any): any
	return self:getLinkedTilesAs(self.blockField, cons)
end

-- Returns the list of all tiles linked to this multiblock if it were this block. The result contains all linked
-- tiles, including this tile itself. As above, a Seq is cleared, filled and returned.
function Tile.getLinkedTilesAs(self: Tile, block: any, cons: any): any
	if type(cons) ~= "function" then
		cons:clear()
		self:getLinkedTilesAs(block, function(tile: any)
			cons:add(tile)
		end)
		return cons
	end
	if block:isMultiblock() then
		local size, o = block.size, block.sizeOffset
		for dx = 0, size - 1 do
			for dy = 0, size - 1 do
				local other = world():tile(self.x + dx + o, self.y + dy + o)
				if other ~= nil then
					cons(other)
				end
			end
		end
	else
		cons(self)
	end
	return nil
end

function Tile.getHitbox(self: Tile, rect: any): any
	local ts = tilesize()
	return rect:setCentered(self:drawx(), self:drawy(), self.blockField.size * ts, self.blockField.size * ts)
end

function Tile.getBounds(self: Tile, rect: any): any
	local ts = tilesize()
	return rect:set(self.x * ts - ts / 2, self.y * ts - ts / 2, ts, ts)
end

function Tile.hitbox(self: Tile, rect: any)
	self:getHitbox(rect)
end

-- nearby(Point2), nearby(int, int) and nearby(int rotation) are one method.
function Tile.nearby(self: Tile, a: any, b: number?): any
	if type(a) == "table" then
		return world():tile(self.x + a.x, self.y + a.y)
	elseif b ~= nil then
		return world():tile(self.x + a, self.y + b)
	end
	if a < 0 or a > 3 then
		return nil
	end
	local d = Geometry.d4(a)
	return world():tile(self.x + d.x, self.y + d.y)
end

function Tile.nearbyBuild(self: Tile, rotation: number): any
	if rotation < 0 or rotation > 3 then
		return nil
	end
	local d = Geometry.d4Field[rotation + 1]
	local tile = world().tiles:get(self.x + d.x, self.y + d.y)
	return if tile == nil then nil else tile.build
end

function Tile.interactable(self: Tile, team: any): boolean
	return vars().state.teams:canInteract(team, self:team())
end

function Tile.drop(self: Tile): any
	if self.overlayField == air() or self.overlayField.itemDrop == nil then
		return self.floorField.itemDrop
	end
	return self.overlayField.itemDrop
end

function Tile.wallDrop(self: Tile): any
	if not self.blockField.solid then
		return nil
	end
	if self.blockField.itemDrop ~= nil then
		return self.blockField.itemDrop
	end
	if self.overlayField.wallOre and not self.blockField:synthetic() then
		return self.overlayField.itemDrop
	end
	return nil
end

function Tile.shouldSaveData(self: Tile): boolean
	return self.floorField.saveData or self.overlayField.saveData or self.blockField.saveData
end

function Tile.staticDarkness(self: Tile): number
	if self.blockField.solid and self.blockField.fillsTile and not self.blockField:synthetic() then
		return self.data
	end
	return 0
end

-- Whether this tile is solid for legged units.
function Tile.legSolid(self: Tile): boolean
	return self:staticDarkness() >= 2 or (self.floorField.solid and self.blockField == air())
end

-- Whether these tiles are right next to each other.
function Tile.adjacentTo(self: Tile, tile: Tile): boolean
	return self:relativeTo(tile) ~= -1
end

function Tile.preChanged(self: Tile)
	self:firePreChanged()

	local build = self.build
	if build ~= nil then
		-- only call removed() for the center block - this only gets called once.
		build:onRemoved()
		build:removeFromProximity()

		-- remove this tile's dangling entities
		if build.block:isMultiblock() then
			local cx, cy = build:tileX(), build:tileY()
			local size = build.block.size
			local offset = -idiv(size - 1, 2)
			for dx = 0, size - 1 do
				for dy = 0, size - 1 do
					local other = world():tile(cx + dx + offset, cy + dy + offset)
					-- reset entity and block *manually* - thus, preChanged() will not be called anywhere else, for
					-- multiblocks. Do not remove own entity so it can be processed in changed()
					if other ~= nil and other ~= self then
						-- manually call pre-change event for other tile
						other:firePreChanged()

						other.build = nil
						other.blockField = air()
						touched(other)

						-- manually call changed event
						other:fireChanged()
					end
				end
			end
		end
	end
end

function Tile.changeBuild(self: Tile, team: any, entityprov: () -> any, rotation: number)
	if self.build ~= nil then
		local size = self.build.block.size
		self.build:remove()
		self.build = nil

		-- update edge entities
		tileSet:clear()

		for _, edge in (require :: any)("./Edges").getEdges(size) do
			local other = world():build(self.x + edge.x, self.y + edge.y)
			if other ~= nil then
				tileSet:add(other)
			end
		end

		-- update proximity, since multiblock was just removed
		for _, t in tileSet.items do
			t:updateProximity()
		end
	end

	if self.blockField:hasBuilding() then
		local build = entityprov():init(self, team, self.blockField.update and not vars().state:isEditor(), rotation)
		ground(self)
		self.build = build
	end
end

function Tile.changed(self: Tile)
	if not world():isGenerating() then
		if self.build ~= nil then
			self.build:updateProximity()
		else
			-- since the entity won't update proximity for us, update proximity for all nearby tiles manually
			for i = 0, 3 do
				local p = Geometry.d4(i)
				local build = world():build(self.x + p.x, self.y + p.y)
				if build ~= nil and not changing[build.tile] then
					build:onProximityUpdate()
				end
			end
		end
	end

	self:fireChanged()

	-- recache when static block is added
	if self.blockField:isStatic() then
		self:recache()
	end
end

function Tile.fireChanged(self: Tile)
	if not world():isGenerating() then
		Events.fire(tileChange:set(self))
	end
end

function Tile.firePreChanged(self: Tile)
	if not world():isGenerating() then
		Events.fire(preChange:set(self))
	end
end

-- All extra tile data, packed into a single long for data transfer convenience.
function Tile.getPackedData(self: Tile): (number, number)
	local hi = (self.data % 256) + (self.floorData % 256) * 256 + (self.overlayData % 256) * 65536
	return hi, self.extraData % 4294967296
end

-- Sets the packed data as obtained from getPackedData.
function Tile.setPackedData(self: Tile, packedHi: number, packedLo: number)
	self.extraData = int32(packedLo % 4294967296 >= 2147483648 and packedLo - 4294967296 or packedLo)
	self.data = int8(math.floor(packedHi) % 256)
	self.floorData = int8(math.floor(packedHi / 256) % 256)
	self.overlayData = int8(math.floor(packedHi / 65536) % 256)
end

function Tile.display(self: Tile, table: any)
	local toDisplay = if self.blockField.itemDrop ~= nil
		then self.blockField
		elseif self.overlayField.itemDrop ~= nil or self:wallDrop() ~= nil then self.overlayField
		else self.floorField

	table
		:tableCons(function(t)
			t:left()
			t:add(Image.new(toDisplay:getDisplayIcon(self))):scaling(Scaling.fit):size(8 * 4)
			t:labelWrapString(toDisplay:getDisplayName(self)):left():width(190):padLeft(5)
		end)
		:growX()
		:left()
end

function Tile.displayable(self: Tile): boolean
	return (self:drop() ~= nil and self.blockField == air())
		or self:wallDrop() ~= nil
		or (self.floorField.liquidDrop ~= nil and self.blockField == air())
end

function Tile.getX(self: Tile): number
	return self:drawx()
end

function Tile.getY(self: Tile): number
	return self:drawy()
end

-- The Position defaults Tile doesn't define itself.
Tile.angleTo = Position.angleTo
Tile.dst2 = Position.dst2
Tile.dst = Position.dst
Tile.within = Position.within

function Tile.toString(self: Tile): string
	local build = "null"
	if self.build ~= nil then
		local Class = (require :: any)("../java/Class")
		local class = Class.of(self.build)
		build = if class == nil then "Building" else class:getSimpleName()
	end
	return self.floorField.name
		.. ":"
		.. self.blockField.name
		.. ":"
		.. self.overlayField.name
		.. "["
		.. self.x
		.. ","
		.. self.y
		.. "] entity="
		.. build
		.. ":"
		.. self:team().name
end

Tile.__tostring = Tile.toString

-- Positions are in 'packed position' format - left bits x, right bits y.
function Tile.setTileBlocks(block: any, team: any, positions: { number })
	if block == nil or positions == nil then
		return
	end
	for _, pos in positions do
		local tile = world():tile(pos)
		if tile ~= nil then
			tile:setBlock(block, team, 0)
		end
	end
end

-- Positions are in 'packed position' format - left bits x, right bits y.
function Tile.setTileFloors(block: any, positions: { number })
	if positions == nil or not (require :: any)("./blocks/environment/Floor").instanceOf(block) then
		return
	end
	for _, pos in positions do
		local tile = world():tile(pos)
		if tile ~= nil then
			tile:setFloor(block)
		end
	end
end

-- Positions are in 'packed position' format - left bits x, right bits y.
function Tile.setTileOverlays(block: any, positions: { number })
	if positions == nil or not (require :: any)("./blocks/environment/OverlayFloor").instanceOf(block) then
		return
	end
	for _, pos in positions do
		local tile = world():tile(pos)
		if tile ~= nil then
			tile:setOverlay(block)
		end
	end
end

-- Fills an area. x2/y2 are inclusive.
function Tile.fillTileBlocks(x: number, y: number, x2: number, y2: number, block: any, team: any)
	for tx = x, x2 do
		for ty = y, y2 do
			local tile = world():tile(tx, ty)
			if tile == nil then
				return -- out of bounds; return instead of breaking since it's a rectangle
			end
			tile:setBlock(block, team, 0)
		end
	end
end

-- Fills an area. x2/y2 are inclusive.
function Tile.fillTileFloors(x: number, y: number, x2: number, y2: number, block: any)
	if not (require :: any)("./blocks/environment/Floor").instanceOf(block) then
		return
	end
	for tx = x, x2 do
		for ty = y, y2 do
			local tile = world():tile(tx, ty)
			if tile == nil then
				return -- out of bounds; return instead of breaking since it's a rectangle
			end
			tile:setFloor(block)
		end
	end
end

-- Fills an area. x2/y2 are inclusive.
function Tile.fillTileOverlays(x: number, y: number, x2: number, y2: number, block: any)
	if not (require :: any)("./blocks/environment/OverlayFloor").instanceOf(block) then
		return
	end
	for tx = x, x2 do
		for ty = y, y2 do
			local tile = world():tile(tx, ty)
			if tile == nil then
				return -- out of bounds; return instead of breaking since it's a rectangle
			end
			tile:setOverlay(block)
		end
	end
end

function Tile.removeTile(tile: any)
	tile:remove()
end

function Tile.setTile(tile: any, block: any, team: any, rotation: number)
	if tile == nil then
		return
	end
	tile:setBlock(block, team, rotation)
end

-- The first pass of setTeams.
local function changeTeams(positions: { number }, team: any)
	for _, pos in positions do
		local build = world():build(pos)
		if build ~= nil then
			local power = build.power
			if power ~= nil then
				staleGraphs:add(power.graph:getID())

				for i = 0, power.links.size - 1 do
					local other = world():build(power.links:get(i))
					if other ~= nil and other.power ~= nil then
						tileSet:add(other)
						staleGraphs:add(other.power.graph:getID())
					end
				end
			end
			build:changeTeam(team, false)
			-- A large sector that is captured has tens of thousands, a thousand to a call.
			Threads.rest()
		end
	end
end

function Tile.setTeams(positions: { number }, team: any)
	if positions == nil then
		return
	end

	staleGraphs:clear()
	tileSet:clear()

	-- Upstream has each building hear of each neighbor that changes. Here one that only needs to know how they are in the end hears once.
	local BuildingComp = (require :: any)("../entities/comp/BuildingComp")
	BuildingComp.gather(function()
		changeTeams(positions, team)
	end)

	for _, external in tileSet.items do
		Tile.reflowPower(team, external)
	end

	-- update power graphs in a second pass
	for _, pos in positions do
		Tile.reflowPower(team, world():build(pos))
	end
	Threads.rest()
end

function Tile.reflowPower(team: any, build: any)
	if build ~= nil and build.power ~= nil and staleGraphs:contains(build.power.graph:getID()) then
		local links = build.power.links
		local i = 0
		while i < links.size do
			local other = world():build(links:get(i))

			-- only reflow links that were connected to the old power graph; ones that have a new one were already
			-- covered.
			if
				other ~= nil
				and other.team ~= team
				and other.power ~= nil
				and staleGraphs:contains(other.power.graph:getID())
			then
				links:removeIndex(i)
				other.power.links:removeValue(build:pos())

				newGraph():reflow(other)
			else
				i += 1
			end
		end
		newGraph():reflow(build)

		build:updatePowerGraph()
	end
end

function Tile.buildDestroyed(build: any)
	if build == nil then
		return
	end
	build:killed()
end

-- buildings holds pairs: a packed position, then the health's float bits.
function Tile.buildHealthUpdate(buildings: any)
	for i = 0, buildings.size - 1, 2 do
		local health = Num.intBitsToFloat(buildings:get(i + 1))
		local build = world():build(buildings:get(i))
		if build ~= nil and build.health ~= health then
			build.health = health
			local indexer = vars().indexer
			if indexer ~= nil then
				indexer:notifyHealthChanged(build)
			end
		end
	end
end

return Tile
