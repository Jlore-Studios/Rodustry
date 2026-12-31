--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows the game's world: the draw list that a frame of upstream's renderer (Renderer.draw) leaves, on parts, with the
-- floor baked into images (Floors), the shadows, the darkness, the fog and what else is drawn into buffers as images
-- (Images), and the rest as sprites (SpriteFrame).
--
--   local view = WorldView.new(assets, parent)
--   local seen = view:show(list, width)             the finished list, and the screen's width in pixels
--   list:begin()                                    at once: a world that loads draws before the next frame does
--   view:hide(list)                                 in a menu, in place of show
--
--   WorldView.pictures(assets)                      every buffer's image: for new, and for the interface too
--
-- Two of them can stand in one world, for one place each (Stage.prepare). The second is made beside the first, with whose pixels, sheets and canvases it does:
--
--   local other = view:beside()
--   other:makes(100)                                nobody sees it yet: at most so many of its sprites come in each frame, and one piece of floor
--   other:show(list, width)                         and then, until it is settled, the same list again and again:
--   other:more(list, width)
--   other:makes(nil)                                it is seen from now on
--
-- The renderer is Vars.renderer, whichever it is. seen is the box of the world that the list's camera saw: a shake moves
-- the camera only while the frame is drawn, so nothing else knows it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./Assets")
local Background = require("./Background")
local BoardLines = require("./BoardLines")
local BoardParts = require("./BoardParts")
local Breaks = require("../Breaks")
local Cells = require("./Cells")
local Discs = require("./Discs")
local FloorBaker = require("./FloorBaker")
local Floors = require("./Floors")
local Foresight = require("./Foresight")
local Images = require("./Images")
local Lights = require("./Lights")
local PartBackend = require("./PartBackend")
local Plates = require("./Plates")
local Sources = require("./Sources")
local SpriteFrame = require("./SpriteFrame")
local Whites = require("./Whites")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local CacheLayer = require(core:WaitForChild("graphics"):WaitForChild("CacheLayer")) :: any
local Layer = require(core:WaitForChild("graphics"):WaitForChild("Layer")) :: any
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any
local HostFonts = require(rodustry:WaitForChild("view"):WaitForChild("HostFonts")) :: any
local Shaders = require(core:WaitForChild("graphics"):WaitForChild("Shaders")) :: any
local Texture = require(core:WaitForChild("arc"):WaitForChild("graphics"):WaitForChild("Texture")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local BlockGroup = require(core:WaitForChild("world"):WaitForChild("meta"):WaitForChild("BlockGroup")) :: any
local Bolts = require(rodustry:WaitForChild("view"):WaitForChild("Bolts")) :: any
local CrowdUnits = require(rodustry:WaitForChild("view"):WaitForChild("CrowdUnits")) :: any
local Load = require(rodustry:WaitForChild("view"):WaitForChild("Load")) :: any
local Bursts = require(rodustry:WaitForChild("view"):WaitForChild("Bursts")) :: any
local Bodies = require(rodustry:WaitForChild("view"):WaitForChild("Bodies")) :: any
local Rows = require(rodustry:WaitForChild("view"):WaitForChild("Rows")) :: any
local Sheets = require(rodustry:WaitForChild("view"):WaitForChild("Sheets")) :: any
local Spills = require(rodustry:WaitForChild("view"):WaitForChild("Spills")) :: any
local Coming = require(rodustry:WaitForChild("view"):WaitForChild("Coming")) :: any
local Strides = require(rodustry:WaitForChild("view"):WaitForChild("Strides")) :: any

local Wholes = require(rodustry:WaitForChild("view"):WaitForChild("Wholes")) :: any

local WorldView = {}
WorldView.__index = WorldView

-- Whether the camera may be put elsewhere in the world, as a player's is: then what it sees there comes at once, and what it could
-- see is got ahead (Foresight). A host sets it before there is a view.
WorldView.jumps = false
-- With a crowd of at least CROWD (CrowdUnits.much, of 0 to 1) each unit of it goes on in one of TURNS frames between two pictures. 1: in each, to compare.
WorldView.TURNS, WorldView.CROWD = 2, 0.25
-- Whether the camera only ever goes to another place at once, so that nothing beside its view is made ahead. The host sets it before the first.
WorldView.stays = false
-- How many sprites that aren't there yet come at most in each frame after a jump, the lowest first: read in every frame. All at once without it.
WorldView.comes = nil :: number?
-- How many of those that are drawn anew in each frame come at most in one where the camera didn't jump, the lowest first: read in every
-- frame. What stands in chunks comes at once. All at once without it.
WorldView.bursts = nil :: number?
-- Whether a sprite takes a part that has its size already, before one that must be told a new one (SpriteFrame's ofSize): read in every
-- frame. False as to compare.
WorldView.SIZES = true
-- Whether a sprite of a sheet takes a part that shows its cell already, and a sheet's pool has some more for that (SpriteFrame's ofCell): read in
-- every frame. False as to compare. A late client's pools have no more: there a hidden part costs more than it saves.
WorldView.CELLS = true

-- Whether the sheets of the types that come are painted before they are seen (src/view/Coming), with WorldView.jumps: read in every frame.
WorldView.EARLY = true

-- Whether the walls and what else of the buildings only changes when something happens to them become an image, a chunk at a time, once they have
-- stood for some seconds (Plates): read in every frame. A host sets it.
WorldView.PLATES = false

-- Whether belts that lie in a line are one part (BoardLines). A host sets it before there is a view.
WorldView.LINES = false
-- From which load on (src/view/Load) belts show every other of their pictures and turn less often (BoardParts.late): read in every frame.
-- math.huge: never, as to compare.
WorldView.BELTS = 0.5

-- For how many frames that draw the world a hidden image waits in its cell of Roblox's (PartBackend.lies): read in every frame. In Studio one costs some 0.4 us
-- in each frame there, and some 14 to go away and to come back. A late client draws the world a few times a second.
WorldView.LIES = 40
-- One in so many of that on a late client, which draws the world so much more seldom.
local LATE = 4

-- A tile's sprites start half a tile before it, so cells that do too are fewer to a sprite (Levels.new).
local HALF_TILE = 4
-- How many chunks keep their images when some are off the screen. One takes 3.5 MB of the graphics memory, and one with
-- walls twice that. One that is seen from far above takes a quarter or a sixteenth, and counts for as much (Floors).
local CHUNKS = 24
-- The same for the images of blocks.
local PLATES = 8
-- With WorldView.jumps, how many seconds of a frame go into beginning to bake more chunks, and how many canvases there are for
-- it: the four chunks around a corner take two each.
local JUMP, CANVASES = 0.03, 8
-- How many frames go by between two drawings of what the team's units see through the fog, which starts over each time.
local FOG_EVERY = 6
-- How many frames go by between two drawings of the lights, unless the camera leaves what they cover. In a slow client's
-- game, whose frames are few, each draws them.
local LIGHTS_EVERY = 2
-- How much of its alpha a sprite keeps under a shader that shows a buffer as large as the screen. Upstream's shield.frag
-- fills a shield with 0.18 of its color, and its buildbeam.frag draws stripes that come to this much on average.
local SHIELD, BUILD_BEAM = 0.18, 0.43
-- How wide the edge is that shield.frag draws around the shields, in the screen's pixels.
local SHIELD_EDGE = 2
-- How far off its place a sprite may stay, in the screen's pixels: nobody sees an eighth of one.
local STILL = 1 / 8
-- How many sprites of blocks' chunks that left the screen may wait there for the camera to come back.
local WAITING = 1024
-- How many sprites of the blocks that aren't seen yet are put in their places in a frame: in Studio, on 2026-12-24, the longest frames of a flight over
-- a base were those that made 300 parts and moved 2,000.
local AHEAD = 30
-- From how many units away a sprite may come to be the one that is drawn now: a tile, or 0.4 studs. An item goes most of that between two pictures.
local NEAR = 8
-- How many parts wait for what comes into view (PartBackend.ready).
local READY = 96
-- How many chunks each of two that stand in one world keep the images of.
local SHARED = 12

-- How many parts of images are made before a world is shown, for each building that a zoom out as far as it goes shows, for one that moves items, and
-- how many at most (tools/bases/makes.txt). To make them during the zoom costs far more than to move them.
local EACH, CARRIES, STOCK = 3, 5, 10000

-- The box a frame sees, in world units.
export type Box = { x: number, y: number, width: number, height: number }

export type WorldView = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		-- The count of asset packs that the sprites were made with.
		version: number,
		backend: any,
		images: Images.Images,
		sources: Sources.Sources,
		lights: Lights.Lights,
		-- Whether a frame of the game's takes several of the screen's (Pace.sliced).
		slow: boolean,
		-- Whether there is a picture of the map under the floor (src/view/Overview): then none of the floor has to come at once.
		calm: boolean,
		background: Background.Background,
		floors: Floors.Floors,
		-- Made when WorldView.PLATES first asks for it.
		plates: Plates.Plates?,
		newPlates: () -> Plates.Plates,
		sprites: SpriteFrame.SpriteFrame,
		-- What shows the belts, which SpriteFrame makes.
		boards: BoardParts.BoardParts?,
		hidden: boolean,
		-- The tiles of the world whose images were asked for ahead, or are being (Foresight).
		foreseen: { tiles: any },
		-- Whether nothing of the floor waits to be baked, and no sprite for the next frame.
		settled: boolean,
		fades: { [any]: number },
		edges: { [any]: number },
		whites: Whites.Whites,
		-- For the draw list, which has effects by it (DrawList.bursts).
		bursts: any,
		-- The same for puddles (DrawList.spills).
		spills: any,
		-- And for bullets (BasicBulletType.joined).
		bolts: any,
		-- And for items on belts (Conveyor.rows).
		rows: any,
		-- For what keeps units' pictures, which has their legs and a crowd's bodies by these (Pictures.strides, Pictures.bodies).
		strides: any,
		bodies: any,
		wholes: any,
		-- Which of those are made before they are seen.
		coming: any,
		-- Whether the parts that a zoom out takes were made for this world.
		filled: boolean,
		-- What another one beside it is made with (beside), and how many sprites come in a frame while nobody sees it (makes).
		canvases: any,
		parent: Instance,
		pause: (() -> ())?,
		making: number?,
		-- What all of its parts are in, if it was made beside another one.
		home: Instance?,
	},
	WorldView
))

-- Which of the renderer's buffers are masks. Darkness.frag shows black whatever the color, and fog.frag the color.
local function maskOf(buffer: any): Images.Mask?
	local renderer = Vars.renderer
	-- The loading screen comes before it.
	if renderer == nil then
		return nil
	end
	local blocks, fog = renderer.blocks, renderer.fog
	if buffer == blocks.dark or buffer == blocks.shadows then
		return { black = true, every = 0 }
	elseif buffer == fog.staticFog then
		return { black = false, every = 0 }
	elseif buffer == fog.dynamicFog then
		return { black = false, every = FOG_EVERY }
	end
	return nil
end

-- By the texture of a skin's image, the sprite's own that it stands in for.
local standsFor: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

-- The part of a sprite's image that its region is: upstream's packer cuts off what is clear around it. On a page with
-- others, other sprites are around it. A skin's image is cut as the sprite's own.
function WorldView.cropped(assets: Assets.Assets): (texture: any) -> (number?, number?, number?, number?)
	return function(texture: any): (number?, number?, number?, number?)
		local own = standsFor[texture] or texture
		local region, asset = Core.atlas:find(own.name), assets:get(texture.name)
		if region.texture ~= own or region.splits ~= nil or (asset ~= nil and asset.left ~= nil) then
			return nil
		end
		return region.u, region.v, region.u2, region.v2
	end
end

-- The textures that show sprites in skins, for what a server gave one (DrawList.look): the skin's own image of the sprite.
function WorldView.skins(assets: Assets.Assets): (texture: any, skin: string) -> any?
	local made: { [any]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
	local version = assets.version
	return function(texture: any, skin: string): any?
		if version ~= assets.version then
			version = assets.version
			table.clear(made)
		end
		local all = made[texture]
		if all == nil then
			all = {}
			made[texture] = all
		end
		local known = all[skin]
		if known == nil then
			local name = if texture.name ~= nil then assets:skinned(texture.name, skin) else nil
			known = if name ~= nil then Texture.new(name, texture.width, texture.height) else false
			if known then
				known.uWrap, known.vWrap = texture.uWrap, texture.vWrap
				standsFor[known] = texture
			end
			all[skin] = known
		end
		return known or nil
	end
end

-- The colors of names in a style.
function WorldView.nameColors(assets: Assets.Assets): (nameStyle: string) -> number?
	return function(nameStyle: string): number?
		local color: Color3? = assets.names[nameStyle]
		if color == nil then
			return nil
		end
		return bit32.bor(
			math.round(color.R * 255),
			bit32.lshift(math.round(color.G * 255), 8),
			bit32.lshift(math.round(color.B * 255), 16)
		)
	end
end

-- The images of what is drawn into buffers.
function WorldView.pictures(assets: Assets.Assets): Images.Images
	return Images.new(maskOf, function(): (number, number)
		return Core.graphics:getWidth(), Core.graphics:getHeight()
	end, Sources.new(assets))
end

-- pause lets a frame go by (task.wait). images: pictures', to share them. first: the one that this one is made beside, if any.
function WorldView.new(
	assets: Assets.Assets,
	parent: Instance,
	pause: (() -> ())?,
	images: Images.Images?,
	first: any?
): WorldView
	local home = parent
	if first ~= nil then
		home = Instance.new("Folder")
		home.Name = "Beside"
		home.Parent = parent
	end
	local pictures = images or WorldView.pictures(assets)
	local sources = pictures.sources :: Sources.Sources
	local sheets = Sheets.new(Cells.reader(sources), Cells.make)
	local self: any = {
		-- Holds no world that is gone.
		foreseen = setmetatable({}, { __mode = "v" }),
		images = pictures,
		assets = assets,
		version = assets.version,
		backend = PartBackend.new(assets, home),
		sources = sources,
		hidden = false,
		filled = false,
		settled = false,
		fades = {},
		edges = {},
		whites = Whites.new(sources),
		bursts = Bursts.new(Cells.make),
		spills = Spills.new(Cells.make),
		bolts = Bolts.new(Cells.reader(sources), Cells.make),
		rows = Rows.new(Cells.reader(sources), Cells.make),
		strides = Strides.new(sheets),
		bodies = Bodies.new(sheets),
		wholes = Wholes.new(sheets),
		coming = nil :: any,
		making = nil :: number?,
		home = nil :: Instance?,
	}
	self.coming = Coming.new(self.strides, self.bodies)
	self.backend.ready = READY
	local canvases = if first ~= nil
		then first.canvases
		else FloorBaker.canvases(if WorldView.jumps then CANVASES else nil)
	if first ~= nil then
		for _, name in { "foreseen", "whites", "bursts", "spills", "bolts", "strides", "bodies", "wholes", "coming" } do
			self[name] = first[name]
		end
	end
	self.canvases, self.parent, self.pause = canvases, parent, pause
	self.home = if first ~= nil then home else nil
	local ground = FloorBaker.new(assets, home, sources, canvases)
	self.floors = Floors.new(ground :: any, FloorBaker.new(assets, home, sources, canvases) :: any, {
		walls = CacheLayer.walls,
		size = function(): (number, number)
			return Vars.world:width(), Vars.world:height()
		end,
		limit = if first ~= nil then SHARED else CHUNKS,
		pause = pause,
		jump = if WorldView.jumps then JUMP else nil,
	})
	self.plates = nil :: Plates.Plates?
	self.newPlates = function(): Plates.Plates
		return Plates.new(FloorBaker.new(assets, home, sources, canvases), { limit = PLATES, pause = pause })
	end
	self.lights, self.slow, self.calm = Lights.new(LIGHTS_EVERY), false, false
	self.background = Background.new(assets, function(): any
		return if Vars.renderer ~= nil then Vars.renderer.backgroundBuffer else nil
	end, pause or task.wait :: any)
	self.sprites = SpriteFrame.new(self.backend, {
		find = HostFonts.find,
		shift = HALF_TILE,
		ground = Layer.block,
		cropped = WorldView.cropped(assets),
		skinned = WorldView.skins(assets),
		nameColor = WorldView.nameColors(assets),
		images = self.images,
		floors = self.floors,
		lights = self.lights :: any,
		boards = function(resolve: any): any
			-- Belts in a line are one part each.
			local lines = if WorldView.LINES
				then BoardLines.new({ read = Cells.reader(sources) :: any, make = Cells.make })
				else nil
			self.boards = BoardParts.new(self.backend, resolve, lines)
			return self.boards
		end,
		background = self.background :: any,
		fades = self.fades,
		edges = self.edges,
		discs = Discs.new() :: any,
		circle = function(): any
			return Core.atlas:find("circle")
		end,
		whites = self.whites :: any,
		rest = Breaks.rest,
		still = STILL,
		waiting = WAITING,
		ahead = if WorldView.stays then 0 else AHEAD,
		near = NEAR,
		together = true,
	})
	return setmetatable(self, WorldView) :: any
end

-- The box that the list's camera sees: the projection that is set last, outside any buffer, before something is drawn.
local function seenBy(list: any): Box?
	local depth, val = 0, nil
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		if kind == list.CALL then
			local name = list:source(i).name
			if name == "bufferBegin" then
				depth += 1
			elseif name == "bufferEnd" then
				depth -= 1
			elseif name == "list" and depth == 0 then
				break
			end
		elseif depth > 0 then
			continue
		elseif kind == list.PROJECTION then
			val = list:source(i).val
		elseif kind == list.SPRITE or kind == list.QUAD then
			break
		end
	end
	if val == nil or val[1] == 0 or val[5] == 0 then
		return nil
	end
	-- Mat.setOrtho's: 2 / width, 2 / height, and the middle in those.
	local width, height = 2 / val[1], 2 / val[5]
	return { x = -val[7] * width / 2, y = -val[8] * height / 2, width = width, height = height }
end

-- How many parts of images a zoom out may take where the most buildings are: a player who isn't there yet soon may be.
local function stockOf(): number
	local scale = Vars.renderer:minScale()
	-- By halves of a screen at the farthest zoom, of which any two by two are one.
	local width, height = Core.graphics:getWidth() / scale / 2, Core.graphics:getHeight() / scale / 2
	local counts: { [number]: number } = {}
	local most = 0
	Groups.build:each(function(build: any)
		local its = if build.block.group == BlockGroup.transportation then CARRIES else EACH
		local at = build.x // width * 2 ^ 16 + build.y // height
		for _, over in { at, at - 1, at - 2 ^ 16, at - 2 ^ 16 - 1 } do
			local count = (counts[over] or 0) + its
			counts[over] = count
			most = math.max(most, count)
		end
	end)
	return math.min(most, STOCK)
end

-- Works out what show will need of a finished list, as far as that can be done before anything of it is shown: its lights, and for a world that wasn't
-- shown yet the parts that a zoom out will take. margin is show's, and wait is called wherever it can wait.
function WorldView.ready(self: WorldView, list: any, margin: number?, wait: (() -> ())?)
	local seen = seenBy(list)
	-- Nobody zooms where the camera only looks (stays).
	if seen ~= nil and not self.filled and not WorldView.stays then
		self.filled = true
		self.backend:fill(stockOf(), wait)
	end
	if seen ~= nil then
		local left, bottom = seen.x - seen.width / 2, seen.y - seen.height / 2
		self.sprites:light(list, left, bottom, left + seen.width, bottom + seen.height, margin or 0, wait)
	end
end

-- Once what the camera sees of a world is there, what it could see next is got beside the game.
local function foresee(self: any)
	local world, foreseen = Vars.world, self.foreseen
	local tiles = if world ~= nil then world.tiles else nil
	if tiles == nil or foreseen.tiles == tiles or Vars.state == nil or not Vars.state:isGame() then
		return
	end
	foreseen.tiles = tiles
	Breaks.beside(function()
		Foresight.run(
			tiles,
			function(block: any): boolean
				return block:isFloor() or block.cacheLayer == CacheLayer.walls
			end,
			self.assets,
			self.sources,
			function(): boolean
				return foreseen.tiles == tiles and Vars.world.tiles == tiles
			end
		)
	end)
end

-- Another one, for another place in the same world.
function WorldView.beside(self: WorldView): WorldView
	self.floors:keeps(SHARED)
	return WorldView.new(self.assets, self.parent, self.pause, self.images, self)
end

-- Destroys at most so many sprites of one that is shown no more. Returns whether none are left, so that leave has only the rest to do.
function WorldView.release(self: WorldView, most: number): boolean
	local backend = self.backend
	backend.over = true
	return backend:release(self.sprites:release(most)) > 0
end

-- Lets go of one that is shown no more. list: its own, with nothing in it. other: the one that is alone in the world from now on, if one is.
function WorldView.leave(self: WorldView, list: any, other: WorldView?)
	self:hide(list)
	if self.home ~= nil then
		self.home:Destroy()
	end
	if other ~= nil then
		other.floors:keeps(CHUNKS)
	end
end

-- comes: how many of its sprites come at most in each frame while nobody sees it, or nil once somebody does.
function WorldView.makes(self: WorldView, comes: number?)
	self.making = comes
	self.sprites.paced, self.sprites.again = comes ~= nil, false
	self.floors.options.jump = if comes == nil and WorldView.jumps then JUMP else nil
	self.floors.options.later = comes ~= nil
	-- None is made for what might come.
	self.backend.ready = if comes == nil then READY else 0
	self.backend.seen = comes == nil
end

-- Shows the last list again, for what of it has yet to come.
function WorldView.more(self: WorldView, list: any, width: number)
	self.sprites.again = true
	self:show(list, width, 0)
	self.sprites.again = false
end

-- Shows a finished list on a screen so many pixels wide. Returns the box it sees, or nil if it has no camera. margin is how
-- far outside that sprites are shown too.
function WorldView.show(self: WorldView, list: any, width: number, margin: number?): Box?
	if self.version ~= self.assets.version then
		-- What was made without an image may have one now.
		self.version = self.assets.version
		self.sprites:destroy()
		self.sources:retry()
		self.whites:retry()
		self.rows:reset()
		self.floors:forget()
		if self.plates ~= nil then
			self.plates:forget(0, 0)
		end
	end
	-- A mod can make other shaders, and init() makes them anew.
	table.clear(self.fades)
	table.clear(self.edges)
	if Shaders.shield ~= nil then
		self.fades[Shaders.shield], self.fades[Shaders.buildBeam] = SHIELD, BUILD_BEAM
		self.edges[Shaders.shield] = SHIELD_EDGE
	end
	self.hidden, self.settled = false, false
	-- What was in use at once is kept for the next time, as a zoom back needs it.
	local backend = self.backend
	backend.stock = math.max(backend.stock, math.min(backend:used(), STOCK))
	-- What a late client's parts cost is that they lie there, and one that keeps up tells more of them something new.
	local late = Load.level >= WorldView.BELTS
	backend.lies = if late then WorldView.LIES // LATE else WorldView.LIES
	self.images:next()
	self.lights.every = if self.slow then 1 else LIGHTS_EVERY
	local seen = seenBy(list)
	if seen == nil then
		return nil
	end
	local left, bottom = seen.x - seen.width / 2, seen.y - seen.height / 2
	local right, top = left + seen.width, bottom + seen.height
	self.sprites.comes, self.sprites.bursts = self.making or WorldView.comes, WorldView.bursts
	self.sprites.sized, self.sprites.celled, self.sprites.adds = WorldView.SIZES, WorldView.CELLS, not late
	if self.boards ~= nil then
		self.boards.late = late
	end
	self.sprites.parted = Core.camera.detail ~= nil
	backend:watch(left, bottom, right, top)
	self.rows:next(width / seen.width, left, bottom, right, top)
	local plates = self.plates
	if WorldView.PLATES then
		if plates == nil then
			plates = self.newPlates()
			self.plates = plates
		end
		self.sprites.plates = plates :: any
	elseif plates ~= nil then
		if self.sprites.plates ~= nil then
			self.sprites.plates = nil
			plates:forget(seen.x, seen.y)
		end
		plates = nil
	end
	self.sprites:show(list, left, bottom, right, top, width / seen.width, margin)
	local detail = Core.camera.detail
	if detail ~= nil then
		-- A picture of the map is under the floor (src/view/Overview), so none of it has to come at once.
		self.floors:hide()
		if detail.width > 0 then
			self.floors:finish(
				detail.x,
				detail.y,
				detail.x + detail.width,
				detail.y + detail.height,
				width / seen.width,
				true
			)
		end
		self.settled = false
		if plates ~= nil then
			plates:finish(width / seen.width, false)
		end
		self.background:next()
		return seen
	end
	local floored = not self.floors:finish(left, bottom, right, top, width / seen.width, self.calm)
		and not self.floors.busy
	self.settled = floored and not self.sprites.pending
	if plates ~= nil then
		plates:finish(width / seen.width, self.settled)
	end
	if self.making ~= nil then
		return seen
	end
	if self.settled and WorldView.jumps and not self.calm then
		foresee(self)
	end
	if WorldView.EARLY and Vars.world ~= nil and self.foreseen.tiles == Vars.world.tiles and Vars.state:isGame() then
		-- The world has been there as a whole.
		self.coming:next(Vars.state, Vars.content)
	end
	self.background:next()
	return seen
end

-- For a frame without a list: what entities drew in the last one goes where they went since, or to where xs and ys have them.
-- In a crowd its units go by turns (TURNS), but for the player's own.
function WorldView.glide(self: WorldView, xs: { number }?, ys: { number }?)
	local much = CrowdUnits.much()
	self.sprites.turns = if much ~= nil and much >= WorldView.CROWD then WorldView.TURNS else 1
	self.sprites:glide(xs, ys, if Vars.player ~= nil then Vars.player.unit else nil)
end

-- Shows nothing until the next frame: a menu is up. What a list of it draws into buffers is drawn all the same: the
-- interface shows the menu's own picture, which was drawn when that was made, between two frames.
-- Draws what a list draws into buffers, and nothing else: what is seen of the world stays.
function WorldView.buffers(self: WorldView, list: any)
	self.images:next()
	self.sprites:buffers(list)
end

function WorldView.hide(self: WorldView, list: any)
	self:buffers(list)
	self.background:next()
	if not self.hidden then
		self.hidden, self.filled = true, false
		self.sprites:destroy()
		if self.plates ~= nil then
			self.plates:forget(0, 0)
		end
		self.backend:clear()
		self.rows:reset()
		-- The units that drew the last frame.
		table.clear(list.entities)
		self.floors:forget()
	end
end

return WorldView
