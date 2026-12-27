--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Schematics.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are one method; errors are pcalls; a host can limit how many the player keeps (room); one is read without the blocks that a server has nowhere (Rules.nowhere).

-- Handles schematics.
--
-- The translation:
-- - The list is allField, since all() returns it.
-- - getLoadouts(block) and getLoadouts() are one getLoadouts(block?), and so are the overloads that leave arguments out:
--   toPlans(schem, x, y, checkHidden = true), placeLoadout(schem, x, y, team = the default team, check = true) and
--   place(schem, x, y, team, overwrite = true).
-- - read(Fi) and read(InputStream) are one read, and write(schematic, Fi) and write(schematic, OutputStream) one write,
--   which look at what they are given.
-- - A try block is a pcall. An IOException is an error whose text begins with its name.
-- - room and whenRoom are the port's own: a place on Roblox can say how many schematics a player may keep. Whatever adds
--   or changes one for the player goes through whenRoom first (InputHandler, SchematicsDialog).
-- - reread is the port's own too: such a place can also refuse what the player changed, and the list goes by its files again.
-- - Without a Vars.platform or a Vars.mods, which a host makes, there is no workshop and there are no mods to load from.
local Base64Coder = require("../arc/util/serialization/Base64Coder")
local Blocks: any = require("../content/Blocks")
local Build = require("../world/Build")
local BuildPlan = require("../entities/units/BuildPlan")
local BuildVisibility: any = require("../world/meta/BuildVisibility")
local Building = require("../entities/Building")
local ByteArrayInputStream = require("../java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local Class = require("../java/Class")
local ConstructBlock = require("../world/blocks/ConstructBlock")
local ContentType = require("../ctype/ContentType")
local CoreBlock = require("../world/blocks/storage/CoreBlock")
local DataInputStream = require("../java/DataInputStream")
local DataOutputStream = require("../java/DataOutputStream")
local DeflaterOutputStream = require("../java/DeflaterOutputStream")
local Draw: any = require("../arc/graphics/g2d/Draw")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local EventType: any = require("../game/EventType")
local Fi = require("../arc/files/Fi")
local Fill = require("../arc/graphics/g2d/Fill")
local FrameBuffer = require("../arc/graphics/gl/FrameBuffer")
local InflaterInputStream = require("../java/InflaterInputStream")
local IntMap = require("../arc/struct/IntMap")
local Idle = require("../entities/Idle")
local IntSet = require("../arc/struct/IntSet")
local ItemBridge = require("../world/blocks/distribution/ItemBridge")
local ItemSource = require("../world/blocks/sandbox/ItemSource")
local JsonIO = require("../io/JsonIO")
local LegacyBlock = require("../world/blocks/legacy/LegacyBlock")
local LightBlock = require("../world/blocks/power/LightBlock")
local LiquidSource = require("../world/blocks/sandbox/LiquidSource")
local Loadable = require("../arc/assets/Loadable")
local Loadouts = require("../content/Loadouts")
local Log = require("../arc/util/Log")
local MappableContent = require("../ctype/MappableContent")
local MassDriver = require("../world/blocks/distribution/MassDriver")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local OrderedMap = require("../arc/struct/OrderedMap")
local OrderedSet = require("../arc/struct/OrderedSet")
local Placement = require("../input/Placement")
local Point2 = require("../arc/math/geom/Point2")
local Pools = require("../arc/util/pooling/Pools")
local Reads = require("../arc/util/io/Reads")
local Rules = require("./Rules")
local SaveFileReader = require("../io/SaveFileReader")
local Schematic = require("./Schematic")
local ScreenUtils = require("../arc/util/ScreenUtils")
local Seq = require("../arc/struct/Seq")
local Sorter = require("../world/blocks/distribution/Sorter")
local Strings = require("../arc/util/Strings")
local StringMap = require("../arc/struct/StringMap")
local Structs = require("../arc/util/Structs")
local Texture = require("../arc/graphics/Texture")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local TypeIO = require("../io/TypeIO")
local Unloader = require("../world/blocks/storage/Unloader")
local Vars: any = require("../Vars")
local World = require("../core/World")
local Writes = require("../arc/util/io/Writes")

local Stile = Schematic.Stile
local idiv, f32 = Num.idiv, Num.f32

local Schematics = {}
Schematics.__index = Schematics

local tmpSchem = Schematic.new(Seq.new(), StringMap.new(), 0, 0)
local tmpSchem2 = Schematic.new(Seq.new(), StringMap.new(), 0, 0)

local header = { string.byte("msch", 1, 4) }
local version = 1
local limitSchematicSize = true

local padding = 2
local maxPreviewsMobile = 32
local resolution = 32

local STRING_ARRAY = Class.forName("[Ljava.lang.String;")

export type Schematics = typeof(setmetatable(
	{} :: {
		out: ByteArrayOutputStream.ByteArrayOutputStream,
		allField: any,
		loadouts: any,
		defaultLoadouts: any,
		previews: any,
		errored: any,
		shadowBuffer: any,
		errorTexture: any,
		lastClearTime: number,
	},
	Schematics
))

-- A host's own: how many schematics the player keeps and may keep, nil for no limit, and what runs go if there is room
-- for so many more, or to change one, for 0. If there is none it tells the player, and runs otherwise.
export type Room = {
	count: (self: any) -> number,
	limit: (self: any) -> number?,
	want: (self: any, adds: number, go: () -> (), otherwise: (() -> ())?) -> (),
}

Schematics.room = nil :: Room?

local function isCore(t: any): boolean
	return CoreBlock.instanceOf(t.block)
end

local function isMappable(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if class == MappableContent then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

function Schematics.new(): Schematics
	local self: any = setmetatable({
		out = ByteArrayOutputStream.new(1024),
		allField = Seq.new(),
		previews = OrderedMap.new(),
		errored = ObjectSet.new(),
		loadouts = ObjectMap.new(),
		defaultLoadouts = ObjectMap.new(),
		shadowBuffer = nil,
		errorTexture = nil,
		lastClearTime = 0,
	}, Schematics)
	Events.on(EventType.ClientLoadEvent, function(_: any)
		self.errorTexture = Texture.new("sprites/error.png")
	end)
	return self
end

function Schematics.loadSync(self: Schematics)
	self:load()
end

Schematics.loadAsync = Loadable.loadAsync
Schematics.getName = Loadable.getName
Schematics.getDependencies = Loadable.getDependencies

-- The loadouts of a core, an empty list put there the first time.
local function loadoutsOf(self: Schematics, core: any): any
	local list = self.loadouts:get(core)
	if list == nil then
		list = Seq.new()
		self.loadouts:put(core, list)
	end
	return list
end

-- Checks a schematic for deployment validity and adds it to the cache.
local function checkLoadout(self: Schematics, s: any, customSchem: boolean)
	local core = s.tiles:find(isCore)
	if core == nil then
		return
	end
	local cores = s.tiles:count(isCore)
	local maxSize = self:getMaxLaunchSize(core.block)

	-- make sure a core exists, and that the schematic is small enough.
	if
		customSchem
		and (
			s.width > maxSize
			or s.height > maxSize
			or s.tiles:containsBoolf(function(t: any): boolean
				return t.block.buildVisibility == BuildVisibility.sandboxOnly or not t.block:isUnlocked()
			end)
			or cores > 1
		)
	then
		return
	end

	-- place in the cache
	loadoutsOf(self, core.block):add(s)

	-- save non-custom loadout
	if not customSchem then
		self.defaultLoadouts:put(core.block, s)
	end
end

local function loadLoadouts(self: Schematics)
	for _, s in
		{ Loadouts.basicShard, Loadouts.basicFoundation, Loadouts.basicNucleus, Loadouts.basicBastion } :: { any }
	do
		checkLoadout(self, s, false)
	end
end

local function loadFile(self: Schematics, file: any): any?
	if file:extension() ~= Vars.schematicExtension then
		return nil
	end

	local ok, result = pcall(function(): any
		local s = Schematics.read(file)
		self.allField:add(s)
		checkLoadout(self, s, true)

		-- external file from workshop
		if not s.file:parent():equals(Vars.schematicDirectory) then
			s.tags:put("steamid", s.file:parent():name())
		end

		return s
	end)
	if ok then
		return result
	end
	Log.err("Failed to read schematic from file '@'", { file })
	Log.errThrowable(Throwable.of(result))
	return nil
end

-- Load all schematics in the folder immediately.
function Schematics.load(self: Schematics)
	self.allField:clear()

	loadLoadouts(self)

	Vars.schematicDirectory:walk(function(file: any)
		if file:extEquals(Vars.schematicExtension) then
			loadFile(self, file)
		end
	end)

	if Vars.platform ~= nil then
		for _, file in Vars.platform:getWorkshopContent(Schematic) do
			loadFile(self, file)
		end
	end

	-- mod-specific schematics, cannot be removed
	if Vars.mods ~= nil then
		Vars.mods:listFiles("schematics", function(mod: any, file: any)
			local s = loadFile(self, file)
			if s ~= nil then
				s.mod = mod
			end
		end)
	end

	self.allField:sort()

	if self.shadowBuffer == nil and not Vars.headless then
		Core.app:post(function()
			local size = Vars.maxSchematicSize + padding + 8
			self.shadowBuffer = FrameBuffer.new(size, size)
		end)
	end
end

-- Disposes and removes the preview of a schematic, if it has one.
local function dropPreview(self: Schematics, schematic: any)
	if self.previews:containsKey(schematic) then
		self.previews:get(schematic):dispose()
		self.previews:remove(schematic)
	end
end

function Schematics.overwrite(self: Schematics, target: any, newSchematic: any)
	dropPreview(self, target)

	target.tiles:clear()
	target.tiles:addAll(newSchematic.tiles)
	target.width = newSchematic.width
	target.height = newSchematic.height
	newSchematic.labels = target.labels
	newSchematic.tags:putAll(target.tags)
	newSchematic.file = target.file

	self.loadouts:each(function(_block: any, list: any)
		list:remove(target)
	end)
	checkLoadout(self, target, true)

	local ok, thrown = pcall(function()
		Schematics.write(newSchematic, target.file)
	end)
	if not ok then
		local e = Throwable.of(thrown)
		Log.err("Failed to overwrite schematic '@' (@)", { newSchematic:name(), target.file })
		Log.errThrowable(e)
		Vars.ui:showException(e)
	end
end

function Schematics.all(self: Schematics): any
	return self.allField
end

function Schematics.saveChanges(self: Schematics, s: any)
	if s.file ~= nil then
		local ok, thrown = pcall(function()
			Schematics.write(s, s.file)
		end)
		if not ok then
			Vars.ui:showException(Throwable.of(thrown))
		end
	end
	self.allField:sort()
end

function Schematics.savePreview(self: Schematics, schematic: any, file: any)
	local buffer = self:getBuffer(schematic)
	Draw.flush()
	buffer:begin()
	local pixmap = ScreenUtils.getFrameBufferPixmap(0, 0, buffer:getWidth(), buffer:getHeight())
	file:writePng(pixmap)
	buffer:end_()
end

function Schematics.getPreview(self: Schematics, schematic: any): any
	if self.errored:contains(schematic) then
		return self.errorTexture
	end

	local ok, result = pcall(function(): any
		return self:getBuffer(schematic):getTexture()
	end)
	if ok then
		return result
	end
	Log.err("Failed to get preview for schematic '@' (@)", { schematic:name(), schematic.file })
	Log.errThrowable(Throwable.of(result))
	self.errored:add(schematic)
	return self.errorTexture
end

function Schematics.hasPreview(self: Schematics, schematic: any): boolean
	return self.previews:containsKey(schematic)
end

-- fake tile to return for previews to work properly
local function previewTile(plan: any): any
	local emptyTile = Vars.emptyTile
	emptyTile.x = Num.int16(plan.x)
	emptyTile.y = Num.int16(plan.y)
	return emptyTile
end

function Schematics.getBuffer(self: Schematics, schematic: any): any
	local previews = self.previews
	-- dispose unneeded previews to prevent memory outage errors.
	-- only runs every 2 seconds
	if Vars.mobile and Time.timeSinceMillis(self.lastClearTime) > 1000 * 2 and previews.size > maxPreviewsMobile then
		local keys = previews:orderedKeys():copy()
		local i = 0
		-- As upstream's does, this counts against a size that shrinks.
		while i < previews.size - maxPreviewsMobile do
			-- dispose and remove unneeded previews
			previews:remove(keys:get(i)):dispose()
			i += 1
		end
		-- update last clear time
		self.lastClearTime = Time.millis()
	end

	if not previews:containsKey(schematic) then
		local tilesize = Vars.tilesize
		Draw.blend()
		Draw.reset()
		Tmp.m1:set(Draw.proj())
		Tmp.m2:set(Draw.trans())
		local buffer =
			FrameBuffer.new((schematic.width + padding) * resolution, (schematic.height + padding) * resolution)
		local shadowBuffer = self.shadowBuffer

		shadowBuffer:begin(Color.clear)

		-- Upstream changes the batch's matrix where it stands. Here it is set again, so that a draw list hears of it.
		Draw.trans(Draw.trans():idt())
		Draw.proj(0, 0, shadowBuffer:getWidth(), shadowBuffer:getHeight())

		Draw.color()
		schematic.tiles:each(function(t: any)
			local size = t.block.size
			local offsetx = idiv(-(size - 1), 2)
			local offsety = idiv(-(size - 1), 2)
			for dx = 0, size - 1 do
				for dy = 0, size - 1 do
					local wx = t.x + dx + offsetx
					local wy = t.y + dy + offsety
					Fill.square(padding / 2 + wx + 0.5, padding / 2 + wy + 0.5, 0.5)
				end
			end
		end)

		shadowBuffer:end_()

		buffer:begin(Color.clear)

		Draw.proj(0, buffer:getHeight(), buffer:getWidth(), -buffer:getHeight())

		Tmp.tr1:set(shadowBuffer:getTexture(), 0, 0, schematic.width + padding, schematic.height + padding)
		Draw.color(0, 0, 0, 1)
		Draw.rect(Tmp.tr1, buffer:getWidth() / 2, buffer:getHeight() / 2, buffer:getWidth(), -buffer:getHeight())
		Draw.color()

		local plans = schematic.tiles:map(function(t: any): any
			local plan: any = BuildPlan.new(t.x, t.y, t.rotation, t.block, t.config)
			plan.tile = previewTile
			return plan
		end)

		Draw.flush()
		-- scale each plan to fit schematic
		local scale = idiv(resolution, tilesize)
		Draw.trans(Draw.trans():scale(scale, scale):translate(tilesize * 1.5, tilesize * 1.5))

		local eachPlans = (require :: any)("../input/InputHandler").QueryEachable.new(nil, { plans })

		-- draw plans
		plans:each(function(req: any)
			req.animScale = 1
			req.worldContext = false
			req.block:drawPlanRegion(req, eachPlans)
		end)

		plans:each(function(req: any)
			req.block:drawPlanConfigTop(req, eachPlans)
		end)

		-- reset state
		Vars.emptyTile.x = 0
		Vars.emptyTile.y = 0

		Draw.flush()
		Draw.trans(Draw.trans():idt())

		buffer:end_()

		Draw.proj(Tmp.m1)
		Draw.trans(Tmp.m2)

		previews:put(schematic, buffer)
	end

	return previews:get(schematic)
end

-- Creates an array of build plans from a schematic's data, centered on the provided x,y coordinates.
function Schematics.toPlans(_self: Schematics, schem: any, x: number, y: number, checkHidden: boolean?): any
	local check = checkHidden ~= false
	return schem.tiles
		:map(function(t: any): any
			return BuildPlan.new(
				t.x + x - idiv(schem.width, 2),
				t.y + y - idiv(schem.height, 2),
				t.rotation,
				t.block,
				t.config
			)
		end)
		:removeAll(function(s: any): boolean
			return (check and not s.block:isVisible() and not CoreBlock.instanceOf(s.block))
				or not s.block:unlockedNow()
		end)
		:sort(Structs.comparingInt(function(s: any): number
			return -s.block.schematicPriority
		end))
end

-- All the valid loadouts for a specific core type, or every core's.
function Schematics.getLoadouts(self: Schematics, block: any?): any
	return if block == nil then self.loadouts else loadoutsOf(self, block)
end

function Schematics.getDefaultLoadout(self: Schematics, block: any): any?
	return self.defaultLoadouts:get(block)
end

function Schematics.isDefaultLoadout(self: Schematics, schem: any): boolean
	return self.defaultLoadouts:containsValue(schem, true)
end

function Schematics.getMaxLaunchSize(_self: Schematics, block: any): number
	return block.size + Vars.maxLoadoutSchematicPad * 2
end

-- The port's own: a file's name has so many bytes at most, whatever the schematic's own name is, which stands in the file. No system
-- takes a name of any length, and neither does the server that keeps the players' files (roblox/shared/KeptFiles).
local MOST_FILE_NAME = 150

function Schematics.findFile(_self: Schematics, schematicName: string): any
	if schematicName == "" then
		schematicName = "empty"
	end
	if #schematicName > MOST_FILE_NAME then
		-- Between two letters: a byte from 0x80 to 0xBF goes on with one.
		local cut = MOST_FILE_NAME
		while cut > 0 and bit32.band(string.byte(schematicName, cut + 1), 0xC0) == 0x80 do
			cut -= 1
		end
		schematicName = string.sub(schematicName, 1, cut)
	end
	local result: any = nil
	local index = 0

	while result == nil or result:exists() do
		result = Vars.schematicDirectory:child(
			schematicName .. (if index == 0 then "" else "_" .. index) .. "." .. Vars.schematicExtension
		)
		index += 1
	end

	return result
end

-- Runs go if the player may keep so many more schematics, or change one, for 0: at once where no host limits them.
function Schematics.whenRoom(_self: Schematics, adds: number, go: () -> (), otherwise: (() -> ())?)
	local room = Schematics.room
	if room == nil then
		go()
	else
		room:want(adds, go, otherwise)
	end
end

-- Adds a schematic to the list, also copying it into the files.
function Schematics.add(self: Schematics, schematic: any)
	self.allField:add(schematic)
	local ok, thrown = pcall(function()
		local file = self:findFile(Strings.sanitizeFilename(schematic:name()))
		Schematics.write(schematic, file)
		schematic.file = file
	end)
	if not ok then
		local e = Throwable.of(thrown)
		Vars.ui:showException(e)
		Log.errThrowable(e)
	end

	checkLoadout(self, schematic, true)
	self.allField:sort()
end

function Schematics.remove(self: Schematics, s: any)
	self.allField:remove(s)
	self.loadouts:each(function(_block: any, seq: any)
		seq:remove(s)
	end)
	if s.file ~= nil then
		s.file:delete()
	end

	dropPreview(self, s)
	self.allField:sort()
end

-- What the list has of a file is as the file is now: read again, or gone with it.
function Schematics.reread(self: Schematics, file: any)
	local old = self.allField:find(function(s: any): boolean
		return s.file ~= nil and s.file:equals(file)
	end)
	if old ~= nil then
		self.allField:remove(old)
		self.loadouts:each(function(_block: any, seq: any)
			seq:remove(old)
		end)
		dropPreview(self, old)
		-- A dialog that still shows it writes no file.
		old.file = nil
	end
	if file:exists() then
		loadFile(self, file)
	end
	self.allField:sort()
end

-- The block a building is or is becoming, and whether it is one being built.
local function realBlockOf(build: any): (any, boolean)
	if Building.instanceOf(build, ConstructBlock.ConstructBuild) then
		return build.current, true
	end
	return build.block, false
end

-- Creates a schematic from a world selection.
function Schematics.create(_self: Schematics, x: number, y: number, x2: number, y2: number): any
	local world = Vars.world
	local team = if Vars.headless then nil else Vars.player.team
	local result = Placement.normalizeArea(x, y, x2, y2, 0, false, Vars.maxSchematicSize)
	x = result.x
	y = result.y
	x2 = result.x2
	y2 = result.y2

	local ox, oy, ox2, oy2 = x, y, x2, y2

	local tiles = Seq.new()

	-- The building at a tile that the schematic takes, and its block, or nil.
	local function taken(cx: number, cy: number): (any, any, boolean)
		local linked = world:build(cx, cy)
		if linked == nil or not linked:isDiscovered(team) or not linked.wasVisible then
			return nil, nil, false
		end
		local realBlock, building = realBlockOf(linked)
		if realBlock ~= nil and (realBlock:isVisible() or CoreBlock.instanceOf(realBlock)) then
			return linked, realBlock, building
		end
		return nil, nil, false
	end

	local minx, miny, maxx, maxy = x2, y2, x, y
	local found = false
	for cx = x, x2 do
		for cy = y, y2 do
			local linked, realBlock = taken(cx, cy)
			if linked ~= nil then
				local top = idiv(realBlock.size, 2)
				local bot = if realBlock.size % 2 == 1 then idiv(-realBlock.size, 2) else idiv(-(realBlock.size - 1), 2)
				minx = math.min(linked:tileX() + bot, minx)
				miny = math.min(linked:tileY() + bot, miny)
				maxx = math.max(linked:tileX() + top, maxx)
				maxy = math.max(linked:tileY() + top, maxy)
				found = true
			end
		end
	end

	if found then
		x = minx
		y = miny
		x2 = maxx
		y2 = maxy
	else
		return Schematic.new(Seq.new(), StringMap.new(), 1, 1)
	end

	local width, height = x2 - x + 1, y2 - y + 1
	local offsetX, offsetY = -x, -y
	local counted = IntSet.new()
	for cx = ox, ox2 do
		for cy = oy, oy2 do
			local tile, realBlock, building = taken(cx, cy)
			if tile ~= nil and not counted:contains(tile:pos()) then
				Idle.settled(tile)
				local config = if building then tile.lastConfig else tile:config()

				tiles:add(Stile.new(realBlock, tile:tileX() + offsetX, tile:tileY() + offsetY, config, tile.rotation))
				counted:add(tile:pos())
			end
		end
	end

	return Schematic.new(tiles, StringMap.new(), width, height)
end

-- Converts a schematic to base64. Note that the result of this will always start with 'bXNjaAB'.
function Schematics.writeBase64(self: Schematics, schematic: any): string
	self.out:reset()
	Schematics.write(schematic, self.out)
	return Base64Coder.encode(self.out:toByteArray())
end

-- Places the last launch loadout at the coordinates and fills it with the launch resources.
function Schematics.placeLaunchLoadout(x: number, y: number)
	local universe = Vars.universe
	Schematics.placeLoadout(universe:getLastLoadout(), x, y, Vars.state.rules.defaultTeam)
	local tile = Vars.world:tile(x, y)
	if tile.build == nil then
		error("RuntimeException: No core at loadout coordinates!", 2)
	end
	tile.build.items:add(universe:getLaunchResources())
end

function Schematics.placeLoadout(schem: any, x: number, y: number, team: any?, check: boolean?)
	local owner = if team == nil then Vars.state.rules.defaultTeam else team
	local coreTile = schem.tiles:find(isCore)
	local seq = Seq.new()
	if coreTile == nil then
		error("IllegalArgumentException: Loadout schematic has no core tile!", 2)
	end
	local ox, oy = x - coreTile.x, y - coreTile.y
	schem.tiles
		:copy()
		:sortFloatf(function(s: any): number
			return -s.block.schematicPriority
		end)
		:each(function(st: any)
			local tile = Vars.world:tile(st.x + ox, st.y + oy)
			if tile == nil then
				return
			end

			-- check for blocks that are in the way.
			if check ~= false and not CoreBlock.instanceOf(st.block) then
				seq:clear()
				tile:getLinkedTilesAs(st.block, seq)
				-- remove env blocks, or not?
				for _, t in seq do
					if t:block() ~= Blocks.air then
						t:remove()
					end
				end
			end

			tile:setBlock(st.block, owner, st.rotation)

			local config = st.config
			if tile.build ~= nil then
				tile.build:configureAny(config)
			end

			if Building.instanceOf(tile.build, CoreBlock.CoreBuild) then
				Vars.state.teams:registerCore(tile.build)
			end
		end)
end

function Schematics.place(schem: any, x: number, y: number, team: any, overwrite: boolean?)
	local ox, oy = x - idiv(schem.width, 2), y - idiv(schem.height, 2)
	schem.tiles:each(function(st: any)
		local tile = Vars.world:tile(st.x + ox, st.y + oy)
		if
			tile == nil or (overwrite == false and not Build.validPlace(st.block, team, tile.x, tile.y, st.rotation))
		then
			return
		end

		tile:setBlock(st.block, team, st.rotation)

		local config = st.config
		if tile.build ~= nil then
			tile.build:configureAny(config)
		end
	end)
end

--region IO methods

function Schematics.isSchematic(file: any): boolean
	local ok, result = pcall(function(): boolean
		local input = file:read()
		local same = true
		for _, b in header do
			if input:read() ~= b then
				same = false
				break
			end
		end
		input:close()
		return same
	end)
	return ok and result
end

-- Loads a schematic from base64. May throw an exception.
function Schematics.readBase64(schematic: string): any
	-- Java's trim: everything up to a space, off both ends.
	local text = string.match(schematic, "^[%z\1-\32]*(.-)[%z\1-\32]*$") :: string
	local bytes = ByteArrayInputStream.new(Base64Coder.decode(text))
	local ok, result = pcall(Schematics.read, bytes)
	if ok then
		return result
	end
	if not Throwable.isIOException(result) then
		error(result, 0)
	end
	local cause = Throwable.of(result)
	error(Throwable.new("java.lang.RuntimeException", cause:toString(), cause), 0)
end

-- Maps legacy int configs to new config objects.
local function mapConfig(block: any, value: number, position: number): any
	if Sorter.instanceOf(block) or Unloader.instanceOf(block) or ItemSource.instanceOf(block) then
		return Vars.content:item(value)
	end
	if LiquidSource.instanceOf(block) then
		return Vars.content:liquid(value)
	end
	if MassDriver.instanceOf(block) or ItemBridge.instanceOf(block) then
		return Point2.unpack(value):sub(Point2.x(position), Point2.y(position))
	end
	if LightBlock.instanceOf(block) then
		return value
	end

	return nil
end

-- The content each id of the text stands for: a ContentMapper, or nil without the tag. This should not fail.
local function readMapper(map: any): ((type: any, id: number) -> any)?
	if not map:containsKey("contentMap") then
		return nil
	end
	local nameMap = JsonIO.json:fromJson(IntMap, ObjectIntMap, map:get("contentMap", "{}"))
	local contentMap: { [number]: any } = {}
	for _, entry in nameMap do
		local inner = IntMap.new()
		contentMap[entry.key] = inner
		for _, ce in entry.value do
			inner:put(ce.value, Vars.content:getByName(ContentType.all[entry.key + 1], ce.key))
		end
	end
	return function(type: any, id: number): any
		local inner = contentMap[type.ordinal]
		return if inner == nil then nil else inner:get(id)
	end
end

local function readStream(input: any): any
	for _, b in header do
		if input:read() ~= b then
			error("IOException: Not a schematic file (missing header).", 0)
		end
	end

	local ver = input:read()

	if ver > version then
		error(
			`IOException: Unknown version: {ver} (are you trying to load a schematic from a newer version of the game?)`,
			0
		)
	end

	local stream = DataInputStream.new(InflaterInputStream.new(input))
	local ok, result = pcall(function(): any
		local width, height = stream:readShort(), stream:readShort()

		if limitSchematicSize and (width > 128 or height > 128) then
			error("IOException: Invalid schematic: Too large (max possible size is 128x128)", 0)
		end

		local map = StringMap.new()
		local tags = stream:readUnsignedByte()
		for _ = 1, tags do
			local key = stream:readUTF()
			map:put(key, stream:readUTF())
		end

		local mapper = readMapper(map)

		-- try to read the categories, but skip if it fails
		local labelsRead, labels = pcall(function(): any
			return JsonIO.read(STRING_ARRAY, map:get("labels", "[]"))
		end)

		local blocks = IntMap.new()
		local length = stream:readUnsignedByte()
		for i = 0, length - 1 do
			local name = stream:readUTF()
			local block = Vars.content:getByName(ContentType.block, SaveFileReader.fallback:get(name, name))
			local left = block == nil or LegacyBlock.instanceOf(block) or Rules.nowhere[block.name]
			blocks:put(i, if left then Blocks.air else block)
		end

		local total = stream:readInt()

		if limitSchematicSize and total > 128 * 128 then
			error("IOException: Invalid schematic: Too many blocks.", 0)
		end

		if total < 0 then
			error(`NegativeArraySizeException: {total}`, 0)
		end

		local read = Reads.new(stream)

		local tiles = Seq.new(total)
		for _ = 1, total do
			local block = blocks:get(stream:readByte())
			local position = stream:readInt()
			local config = if ver == 0
				then mapConfig(block, stream:readInt(), position)
				else TypeIO.readObject(read, false, mapper)
			local rotation = stream:readByte()
			if block ~= Blocks.air then
				tiles:add(Stile.new(block, Point2.x(position), Point2.y(position), config, rotation))
			end
		end

		local out = Schematic.new(tiles, map, width, height)
		if labelsRead and labels ~= nil then
			out.labels:addAll(labels)
		end
		return out
	end)
	stream:close()
	if not ok then
		error(result, 0)
	end
	return result
end

-- A file's schematic, named for the file if it has no name, or the one in a stream.
function Schematics.read(from: any): any
	if not Fi.instanceOf(from) then
		return readStream(from)
	end
	local s = readStream(DataInputStream.new(from:read(1024)))
	if not s.tags:containsKey("name") then
		s.tags:put("name", from:nameWithoutExtension())
	end
	s.file = from
	return s
end

function Schematics.write(schematic: any, to: any)
	local output = if Fi.instanceOf(to) then to:write(false, 1024) else to
	for _, b in header do
		output:write(b)
	end
	output:write(version)

	local stream = DataOutputStream.new(DeflaterOutputStream.new(output))
	local ok, thrown = pcall(function()
		local write = Writes.new(stream)

		stream:writeShort(schematic.width)
		stream:writeShort(schematic.height)

		schematic.tags:put("labels", JsonIO.write(schematic.labels:toArray(), STRING_ARRAY))

		-- write a map for content name -> id to make sure remapping doesn't occur
		local contentMap = IntMap.new()
		for _, tile in schematic.tiles do
			local c = tile.config
			if isMappable(c) then
				local type = c:getContentType().ordinal
				local ids = contentMap:get(type)
				if ids == nil then
					ids = ObjectIntMap.new()
					contentMap:put(type, ids)
				end
				ids:put(c.name, c.id)
			end
		end

		schematic.tags:put("contentMap", JsonIO.write(contentMap))

		stream:writeByte(schematic.tags.size)
		for _, e in schematic.tags:entries() do
			stream:writeUTF(e.key)
			stream:writeUTF(e.value)
		end

		local blocks = OrderedSet.new()
		for _, t in schematic.tiles do
			blocks:add(t.block)
		end

		-- create dictionary
		stream:writeByte(blocks.size)
		for i = 0, blocks.size - 1 do
			stream:writeUTF(blocks:orderedItems():get(i).name)
		end

		stream:writeInt(schematic.tiles.size)
		-- write each tile
		for _, tile in schematic.tiles do
			stream:writeByte(blocks:orderedItems():indexOf(tile.block))
			stream:writeInt(Point2.pack(tile.x, tile.y))
			TypeIO.writeObject(write, tile.config)
			stream:writeByte(tile.rotation)
		end
	end)
	stream:close()
	if not ok then
		error(thrown, 0)
	end
end

--endregion
--region misc utility

local function rotated(input: any, counter: boolean): any
	local direction = if counter then 1 else -1
	local schem = if input == tmpSchem then tmpSchem2 else tmpSchem
	schem.width = input.width
	schem.height = input.height
	Pools.freeAll(schem.tiles)
	schem.tiles:clear()
	for _, tile in input.tiles do
		schem.tiles:add(Pools.obtain(Stile, Stile.new):set(tile))
	end

	local tilesize = Vars.tilesize
	local ox, oy = idiv(schem.width, 2), idiv(schem.height, 2)

	schem.tiles:each(function(req: any)
		req.config = BuildPlan.pointConfig(req.block, req.config, function(p: any)
			local cx, cy = p.x, p.y
			local lx = cx

			if direction >= 0 then
				cx = -cy
				cy = lx
			else
				cx = cy
				cy = -lx
			end
			p:set(cx, cy)
		end)

		-- rotate actual plan, centered on its multiblock position
		local wx, wy = f32((req.x - ox) * tilesize + req.block.offset), f32((req.y - oy) * tilesize + req.block.offset)
		local x = wx
		if direction >= 0 then
			wx = -wy
			wy = x
		else
			wx = wy
			wy = -x
		end
		req.x = Num.int16(World.toTile(f32(wx - req.block.offset)) + ox)
		req.y = Num.int16(World.toTile(f32(wy - req.block.offset)) + oy)
		req.rotation = Num.int8(Mathf.modInt(req.rotation + direction, 4))
	end)

	-- assign flipped values, since it's rotated
	schem.width = input.height
	schem.height = input.width

	return schem
end

-- A temporary schematic representing the input rotated 90 degrees counterclockwise N times.
function Schematics.rotate(input: any, times: number): any
	if times == 0 then
		return input
	end

	local sign = times > 0
	for _ = 1, math.abs(times) do
		input = rotated(input, sign)
	end
	return input
end

--endregion

return Schematics
