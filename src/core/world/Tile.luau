--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/Tile.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the data, the pure queries and packed data.

-- A tile in the world grid.
--
-- Partial (port/status.json). What the port has: the data fields, the constructors that need no world, the pure
-- position, range and predicate queries, the packed tile data, and the multiblock link walk over a single tile.
-- Everything through Vars.world (setBlock, setFloor, setOverlay, remove, the link walks over several tiles, the
-- nearby and circle walks, inMapArea, interactable, changed, preChanged, changeBuild past its no-op path, the
-- fire/change events), Vars.headless and the renderers (recache, recacheWall), the Building entity (a non-nil
-- build's behavior), net Call, and world-gen (TileGen, map and save loading) errors "not yet ported", as do the
-- display (UI) and the @Remote statics' world paths. The constructor with content (Tile(x, y, floor, overlay, wall))
-- assigns its fields, then reaches changed(), which needs Vars.world, and errors there.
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
--   each errors on the world, entity or net path it needs. setFloor, setOverlay and setTeam each cover their static
--   @Remote form too, told from the instance one by the receiver.
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local Position = require("../arc/math/geom/Position")
local Team = require("../game/Team")

local int8 = Num.int8
local int16 = Num.int16
local int32 = Num.int32

local Tile = {}
Tile.__index = Tile

type Fields = {
	-- Extra data for specific blocks. Only saved if Block.saveData is true.
	data: number,
	floorData: number,
	overlayData: number,
	-- Even more data for blocks.
	extraData: number,
	-- Tile entity, usually nil. A Building once Building is ported.
	build: any,
	x: number,
	y: number,
	blockField: any,
	floorField: any,
	overlayField: any,
	changing: boolean,
}

export type Tile = typeof(setmetatable({} :: Fields, Tile))

local function notPorted(what: string): never
	error(`Tile: not yet ported ({what})`, 3)
end

-- Vars, on first use: requiring it at load would run before the game state exists. Kept, since a require is slow even
-- when the module is loaded, and a map's generator asks for every tile.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

-- Blocks.air, or the content loader's air where the holder isn't wired (createBaseContent doesn't wire holders).
local blocksModule: any = nil
local function air(): any
	if blocksModule == nil then
		blocksModule = (require :: any)("../content/Blocks")
	end
	local Blocks = blocksModule
	if Blocks.air ~= nil then
		return Blocks.air
	end
	local content = vars().content
	if content == nil then
		return nil
	end
	return content:block("air")
end

-- Vars.world, which lands with the rest of the world wiring.
local function world(): any
	local found = vars().world
	if found == nil then
		return notPorted("Vars.world")
	end
	return found
end

local function tilesize(): number
	local found = vars().tilesize
	if found == nil then
		return notPorted("Vars.tilesize")
	end
	return found
end

function Tile.new(x: number, y: number, floor: any?, overlay: any?, wall: any?): Tile
	local self = setmetatable(
		{
			data = 0,
			floorData = 0,
			overlayData = 0,
			extraData = 0,
			build = nil,
			x = int16(x),
			y = int16(y),
			blockField = nil,
			floorField = nil,
			overlayField = nil,
			changing = false,
		} :: Fields,
		Tile
	)

	if floor == nil then
		local a = air()
		if a == nil then
			return notPorted("content")
		end
		self.blockField = a
		self.floorField = a
		self.overlayField = a
		return self
	end

	local content = vars().content
	local function resolve(value: any): any
		if type(value) == "number" then
			if content == nil then
				return notPorted("content")
			end
			return content:block(value)
		end
		return value
	end
	self.floorField = resolve(floor)
	self.overlayField = resolve(overlay)
	self.blockField = resolve(wall)

	-- Update the entity and create it if needed.
	self:changeBuild(Team.derelict, function()
		return self.blockField:newBuilding()
	end, 0)
	self:changed()
	return self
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
		return notPorted("Building")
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
end

function Tile.cblock(self: Tile): any
	return self.blockField
end

function Tile.team(self: Tile): any
	return self.build == nil and Team.derelict or self.build.team
end

-- Do not call unless you know what you are doing! This does not update the indexer! The static
-- setTeam(build, team) is the @Remote one; one method covers both, told apart by the receiver's metatable.
function Tile.setTeam(self: Tile, a: any, _b: any?)
	if getmetatable(self) ~= Tile then
		-- The static form, through the Building entity.
		return notPorted("Building")
	end
	if self.build ~= nil then
		self.build:team(a)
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

function Tile.setBlock(_self: Tile, _type: any, _team: any, _rotation: number?, _entityprov: any?)
	return notPorted("Vars.world")
end

-- setFloor(Floor) sets this tile's floor; the static setFloor(tile, floor, overlay) is the @Remote one. One
-- method covers both, told apart by the overlay argument, as Vec2's statics are by theirs.
function Tile.setFloor(_self: Tile, _a: any, _b: any?)
	return notPorted("Vars.world")
end

-- Whether this tile is an editor tile. Always false in the game; the editor's tile subclass says true.
function Tile.isEditorTile(_self: Tile): boolean
	return false
end

-- Sets the block to air.
function Tile.setAir(_self: Tile)
	return notPorted("Vars.world")
end

function Tile.circle(_self: Tile, _radius: number, _cons: (any) -> ())
	return notPorted("Vars.world")
end

function Tile.getFloorColor(self: Tile): any
	return self.floorField:getColor(self)
end

function Tile.recacheWall(_self: Tile)
	return notPorted("Vars.headless")
end

function Tile.recache(_self: Tile)
	return notPorted("Vars.headless")
end

function Tile.remove(_self: Tile)
	return notPorted("Vars.world")
end

-- remove()s this tile, except it's synced across the network.
function Tile.removeNet(_self: Tile)
	return notPorted("Vars.world")
end

-- set()s this tile, except it's synced across the network.
function Tile.setNet(_self: Tile, _block: any, _team: any?, _rotation: number?)
	return notPorted("Vars.world")
end

-- set()s this tile, except it's synced across the network.
function Tile.setFloorNet(_self: Tile, _floor: any, _overlay: any?)
	return notPorted("Vars.world")
end

-- set()s this tile, except it's synced across the network.
function Tile.setOverlayNet(_self: Tile, _overlay: any)
	return notPorted("Vars.world")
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

-- setOverlay(Block) sets this tile's overlay; the static setOverlay(tile, overlay) is the @Remote one. One
-- method covers both, told apart by the overlay argument.
function Tile.setOverlay(_self: Tile, _a: any, _b: any?)
	return notPorted("Vars.world")
end

-- Sets the overlay without a recache.
function Tile.setOverlayQuiet(self: Tile, block: any)
	self.overlayField = block
end

function Tile.clearOverlay(_self: Tile)
	return notPorted("Vars.world")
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
	if self.build ~= nil then
		return notPorted("Building")
	end
	return self.blockField.solid or self.floorField.solid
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
	if self.blockField:isMultiblock() then
		return notPorted("Vars.world")
	end
	if type(cons) == "function" then
		cons(self)
		return nil
	end
	cons:clear()
	cons:add(self)
	return cons
end

-- Returns the list of all tiles linked to this multiblock if it were this block. The result contains all linked
-- tiles, including this tile itself. As above, a Seq is cleared, filled and returned.
function Tile.getLinkedTilesAs(self: Tile, block: any, cons: any): any
	if block:isMultiblock() then
		return notPorted("Vars.world")
	end
	if type(cons) == "function" then
		cons(self)
		return nil
	end
	cons:clear()
	cons:add(self)
	return cons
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

-- nearby(Point2), nearby(int, int) and nearby(int rotation) are one method; every form reads the world.
function Tile.nearby(_self: Tile, _a: any, _b: number?): any
	return notPorted("Vars.world")
end

function Tile.nearbyBuild(_self: Tile, _rotation: number): any
	return notPorted("Vars.world")
end

function Tile.interactable(self: Tile, team: any): boolean
	local teams = vars().state.teams
	if teams == nil then
		return notPorted("Teams")
	end
	return teams:canInteract(team, self:team())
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

function Tile.preChanged(_self: Tile)
	return notPorted("Vars.world")
end

function Tile.changeBuild(self: Tile, _team: any, _entityprov: () -> any, _rotation: number)
	if self.build ~= nil or self.blockField:hasBuilding() then
		return notPorted("Vars.world")
	end
	-- Java assigns build = entityprov.get().init(...) only where block.hasBuilding(); with no building and no
	-- entity there is nothing to do.
end

function Tile.changed(_self: Tile)
	return notPorted("Vars.world")
end

function Tile.fireChanged(_self: Tile)
	return notPorted("Vars.world")
end

function Tile.firePreChanged(_self: Tile)
	return notPorted("Vars.world")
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

function Tile.display(_self: Tile, _table: any)
	return notPorted("UI")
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
	return self.floorField.name
		.. ":"
		.. self.blockField.name
		.. ":"
		.. tostring(self.overlayField)
		.. "["
		.. self.x
		.. ","
		.. self.y
		.. "] entity="
		.. (self.build == nil and "null" or tostring(self.build))
		.. ":"
		.. self:team().name
end

Tile.__tostring = Tile.toString

-- Positions are in 'packed position' format - left bits x, right bits y.
function Tile.setTileBlocks(_block: any, _team: any, _positions: { number })
	return notPorted("Vars.world")
end

-- Positions are in 'packed position' format - left bits x, right bits y.
function Tile.setTileFloors(_block: any, _positions: { number })
	return notPorted("Vars.world")
end

-- Positions are in 'packed position' format - left bits x, right bits y.
function Tile.setTileOverlays(_block: any, _positions: { number })
	return notPorted("Vars.world")
end

-- Fills an area. x2/y2 are inclusive.
function Tile.fillTileBlocks(_x: number, _y: number, _x2: number, _y2: number, _block: any, _team: any)
	return notPorted("Vars.world")
end

-- Fills an area. x2/y2 are inclusive.
function Tile.fillTileFloors(_x: number, _y: number, _x2: number, _y2: number, _block: any)
	return notPorted("Vars.world")
end

-- Fills an area. x2/y2 are inclusive.
function Tile.fillTileOverlays(_x: number, _y: number, _x2: number, _y2: number, _block: any)
	return notPorted("Vars.world")
end

function Tile.removeTile(_tile: any)
	return notPorted("Vars.world")
end

function Tile.setTile(_tile: any, _block: any, _team: any, _rotation: number)
	return notPorted("Vars.world")
end

function Tile.setTeams(_positions: { number }, _team: any)
	return notPorted("Building")
end

function Tile.reflowPower(_team: any, _build: any)
	return notPorted("Building")
end

function Tile.buildDestroyed(_build: any)
	return notPorted("Building")
end

function Tile.buildHealthUpdate(_buildings: any)
	return notPorted("Vars.world")
end

return Tile
