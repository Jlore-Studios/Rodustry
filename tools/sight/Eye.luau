--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client shows of a world (tests/roblox/busyworld), twice: as it does, with all that it kept from the frames before and every short way
-- that it has, and the same moment as upstream's renderer draws it, by nothing that was kept and none of them (docs/lanes/sight.md lists them).
--
--   local eye = Eye.new({ width = 1600, height = 900, real = true, map = ..., rules = ... })
--   eye:look(x, y, scale)       where the camera is, in world units, and how many pixels go to one
--   eye:step(ticks)             the game goes on, a tick each, and the client has a frame for each
--   eye:frame(delta)            a frame of the client's (Stage.game), without the game's
--   eye:kept()                  what it shows: things and their picture (paint). It has had a few more frames then, in which no time goes by,
--                               for what comes a frame or two later
--   eye:plain()                 the same moment from nothing
local fs = require("@lune/fs")

local roblox: any = require("@lune/roblox")

local Bits = require("../../src/core/arc/struct/Bits") :: any
local BasicBulletType = require("../../src/core/entities/bullet/BasicBulletType") :: any
local BlockRenderer = require("../../src/core/graphics/BlockRenderer") :: any
local Conveyor = require("../../src/core/world/blocks/distribution/Conveyor") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Effect = require("../../src/core/entities/Effect") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Events = require("../../src/core/arc/Events") :: any
local FloorRenderer = require("../../src/core/graphics/FloorRenderer") :: any
local FogRenderer = require("../../src/core/graphics/FogRenderer") :: any
local Fonts = require("../../src/core/ui/Fonts") :: any
local Icon = require("../../src/core/gen/Icon") :: any
local Idle = require("../../src/core/entities/Idle") :: any
local Images = require("./images")
local LightRenderer = require("../../src/core/graphics/LightRenderer") :: any
local Mathf = require("../../src/core/arc/math/Mathf") :: any
local MinimapRenderer = require("../../src/core/graphics/MinimapRenderer") :: any
local OverlayRenderer = require("../../src/core/graphics/OverlayRenderer") :: any
local Pictures = require("../../src/view/Pictures") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Reach = require("../../src/view/Reach") :: any
local Renderer = require("../../src/core/core/Renderer") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local Settings = require("../../src/core/arc/Settings") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureRegionDrawable = require("../../src/core/arc/scene/style/TextureRegionDrawable") :: any
local Threads = require("../../src/core/arc/util/Threads") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local allowed = require("./allowed")
local busyworld = require("../../tests/roblox/busyworld") :: any
local compare = require("./compare")
local gamefonts = require("../../tests/gamefonts") :: any
local hosts = require("../../tests/roblox/host")
local paint = require("./paint")

local Eye = {}
Eye.__index = Eye

export type Options = {
	width: number,
	height: number,
	-- Whether with upstream's sprites, which its packer has to have made here, or with made up ones.
	real: boolean,
	map: any?,
	rules: { [string]: any }?,
	units: number?,
	settings: { [string]: any }?,
	-- How many seconds a frame of the screen's takes, where that matters: what waits for one waits then, as for the images Roblox makes, and
	-- the clock goes by them. Without it nothing waits. And whether the images made are left empty, which nobody looks at then.
	seconds: number?,
	blank: boolean?,
}

export type Shown = { things: { paint.Thing }, picture: paint.Picture }

local SETTINGS: { [string]: any } = {
	animatedwater = true,
	atmosphere = true,
	blockstatus = true,
	bridgeopacity = 100,
	destroyedblocks = true,
	drawlight = true,
	effects = true,
	hidedisplays = false,
	indicators = true,
	lasersopacity = 100,
	pixelate = false,
	playerindicators = true,
	screenshake = 0,
	showotherbuildplans = true,
	showpings = true,
	showweather = true,
	unitlaseropacity = 100,
	bloom = false,
}

local function set(more: { [string]: any }?)
	for name, value in SETTINGS do
		Core.settings:put(name, value)
	end
	for name, value in more or {} do
		Core.settings:put(name, value)
	end
end

local function no(): boolean
	return false
end

local function silent(fields: { [string]: any }): any
	return setmetatable(fields, {
		__index = function()
			return function() end
		end,
	})
end

-- The switches that init.client.luau turns on.
local function short(on: boolean)
	BlockRenderer.joins, BlockRenderer.later = on, on
	OverlayRenderer.apart = if on then 2 else nil
	-- Stage sets them for each of the client's own pictures.
	BasicBulletType.joined, Conveyor.rows = nil, nil
	FloorRenderer.dynamic, MinimapRenderer.later = true, on
	FloorRenderer.jumps = on
	DrawList.sees = if on then Reach.sees else nil
	Renderer.drawGroup = if on then Pictures.group else nil
end

-- For Roblox an image and a content are one property, and what is set last holds. Lune keeps both.
local run = hosts.run
local function asRoblox(path: string, source: string, environment: { [string]: any }): any
	if string.find(path, "render/Groups", 1, true) ~= nil then
		local count
		source, count =
			string.gsub(source, "\n\t\tlabel%.Image = ", "\n\t\tlabel.ImageContent = Content.none label.Image = ")
		assert(count == 1, "sight: Groups sets its images otherwise")
	end
	return run(path, source, environment)
end

-- Frames that take so long, with Roblox's own work between them.
local function slow(self: any, world: any, seconds: number)
	local clock = 0
	self.waiting = {}
	local function wait(): number
		if coroutine.isyieldable() then
			table.insert(self.waiting, coroutine.running())
			coroutine.yield()
		end
		return seconds
	end
	world.task.wait, self.images.service.slow = wait, wait
	world.os = setmetatable({
		clock = function(): number
			-- What is asked for the time does some work in between.
			clock += 0.001
			return clock
		end,
	}, { __index = os })
	function self.pass()
		clock += seconds
		local now = self.waiting
		self.waiting = {}
		for _, thread in now do
			local ok, fault = coroutine.resume(thread)
			if not ok then
				error(fault, 0)
			end
		end
	end
end

function Eye.new(options: Options): any
	local self: any = setmetatable({ options = options, scale = 4, x = 0, y = 0 }, Eye)
	-- What sheets showed in the last look (allowed.watch).
	self.joined, self.legged, self.bodied, self.burst, self.spilt = {}, {}, {}, {}, {}
	self.settings = Core.settings
	Core.settings = Settings.new()
	set(options.settings)
	self.random, self.sclField, self.spares = Mathf.rand, Draw.sclField, Effect.spares
	self.outline = Fonts.outline
	Threads.setBeside(function(work: () -> ())
		work()
	end)

	hosts.run = asRoblox
	local world = hosts.new()
	self.host = world
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	self.images = Images.new(world, options.real)
	self.images.blank = options.blank == true
	if options.seconds ~= nil then
		slow(self, world, options.seconds)
	end
	-- Floors cut their edges by it as they load.
	Draw.sclField = 0.25
	-- Upstream draws what units discover as polygons, and only on loading a world the tiles that are known. So the plain picture has to have
	-- the same discoveries.
	self.discovered = {}
	self.drop = Events.collect(function()
		self.busy = busyworld.new(options.units or 0, options.width, options.height, options.rules, options.map)
	end)
	if options.real then
		-- As the client has them (Launcher): what is seen from far up is of these colors.
		local files = Core.files
		Core.files = {
			internal = function(_: any, path: string): any
				return {
					readBytes = function(): buffer
						return buffer.fromstring(fs.readFile(`upstream/mindustry/core/assets/{path}`))
					end,
					toString = function(): string
						return path
					end,
				}
			end,
		} :: any
		Vars.content:loadColors()
		Core.files = files
	end
	-- The world has settings of its own, where nothing is on.
	set(options.settings)
	local fog, handleEvent = Vars.renderer.fog, FogRenderer.handleEvent
	function fog.handleEvent(own: any, hi: number, lo: number)
		table.insert(self.discovered, { hi, lo })
		handleEvent(own, hi, lo)
	end
	function fog.copyFromCpu(own: any)
		local known = Vars.fogControl:getDiscovered(Vars.player.team)
		self.known = if known ~= nil then Bits.new(known:length()) else nil
		for i = 0, if known ~= nil then known:length() - 1 else -1 do
			if known:get(i) then
				self.known:set(i)
			end
		end
		table.clear(self.discovered)
		for i = 0, own.events.size - 1 do
			table.insert(self.discovered, { own.events:get(i) })
		end
		FogRenderer.copyFromCpu(own)
	end
	local graphics, frameId = Core.graphics, 1
	function graphics.getFrameId(): number
		return frameId
	end
	function graphics.incrementFrameId()
		frameId += 1
	end
	graphics.getDeltaTime = function(): number
		return Time.delta / 60
	end
	local renderer = Vars.renderer
	-- As ClientLoadEvent has it, for one who hears no others.
	local cracks = {}
	for size = 1, BlockRenderer.maxCrackSize do
		cracks[size] = {}
		for i = 0, BlockRenderer.crackRegions - 1 do
			cracks[size][i + 1] = Core.atlas:find(`cracks-{size}-{i}`)
		end
	end
	renderer.blocks.cracks = cracks
	renderer:loadFluidFrames()
	for _, block in Vars.content:blocks() do
		-- One that drew in an earlier world of this process has its atlas's sprites, and that one's for a sprite that isn't there.
		if block.region ~= nil or block.rotateRegions ~= nil then
			block:load()
		end
	end
	for _, kind in Vars.content:units() do
		if kind.region ~= nil then
			kind:load()
		end
	end
	local icon = TextureRegionDrawable.new(Core.atlas:find("warning-icon"))
	self.icons = { Icon.warning or false, Icon.adminSmall or false }
	Icon.warning, Icon.adminSmall = icon, icon
	Fonts.outline = gamefonts.font("outline", gamefonts.world())
	local input = Vars.control.input
	input.isUsingSchematic, input.isDroppingItem, input.logicCutscene = no, no, false
	Vars.ui.hudfrag = silent({
		blockfrag = silent({}),
		shown = function(): boolean
			return true
		end,
	})
	-- Nobody presses anything.
	Core.input = silent({
		keyDown = no,
		getKeyboard = function(): any
			local none = { size = 0 }
			return silent({ isTapped = no, isPressed = no, justPressed = none, justReleased = none, axes = none })
		end,
		isTouched = no,
	})
	-- As roblox/client/Textures has the images that aren't the atlas's: by the name that tools/upload gives them.
	self.loaded = Core.assets
	local sizes, textures = world.load("roblox/client/Pictures"), {}
	Core.assets = silent({
		isLoaded = function(): boolean
			return true
		end,
		load = function(): any
			return {}
		end,
		get = function(_self: any, name: string): any
			local size = assert(sizes[name], name)
			if textures[name] == nil then
				textures[name] = Texture.new((string.gsub(name, "^sprites/", "")), size[1], size[2])
				if name == "sprites/clouds.png" then
					-- As Renderer.init has it.
					textures[name]:setWrap(Texture.TextureWrap["repeat"])
				end
			end
			return textures[name]
		end,
	})
	self.scene = Core.scene
	Core.scene =
		silent({ root = { children = Seq.new() }, hasKeyboard = no, hasMouse = no, hasField = no, hasDialog = no })
	self.minimap = renderer.minimap

	self.folder = roblox.Instance.new("Folder")
	local Assets = world.load("roblox/client/render/Assets")
	self.assets = Assets.new()
	self.assets.assets = self.images.assets
	-- As init.client.luau has it.
	self.WorldView = world.load("roblox/client/render/WorldView")
	self.WorldView.jumps, self.WorldView.comes = true, 400
	self.WorldView.PLATES, self.WorldView.LINES = true, true
	short(true)
	local Stage = world.load("roblox/client/Stage")
	local camera = { ViewportSize = roblox.Vector2.new(options.width, options.height) }
	local atlas = Core.atlas
	self.stage = Stage.new(camera, self.folder)
	-- Its own atlas is one white pixel.
	Core.atlas = atlas
	Core.camera = require("../../src/core/arc/graphics/Camera").new()
	self.stage.assets.assets = self.images.assets
	self.stage.assets.version += 1
	world.workspace.CurrentCamera = camera
	-- What a world's shadows and darkness are drawn into is this list's.
	Events.fire(EventType.WorldLoadEvent.new())
	return self
end

-- Whoever draws by chance has the same luck each time.
local function lucky()
	Mathf.rand = Rand.new(7)
	Core.graphics.incrementFrameId()
end

function Eye.look(self: any, x: number, y: number, scale: number?)
	self.x, self.y, self.scale = x, y, scale or self.scale
	local renderer = Vars.renderer
	renderer.camerascale, renderer.targetscale = self.scale, self.scale
	renderer.minZoom, renderer.maxZoom = 0.1, 100
	Core.camera.position:set(x, y)
end

function Eye.frame(self: any, delta: number)
	-- With them off there is little to see, and nothing differs.
	assert(Core.settings:getBool("effects") and Core.settings:getInt("unitlaseropacity") > 0, "the settings are gone")
	local before = Time.delta
	Time.delta = delta
	Core.camera.position:set(self.x, self.y)
	Core.graphics.incrementFrameId()
	allowed.insects(self.stage.view)
	local seen = self.stage.view
	if seen ~= nil and self.rows ~= seen.rows then
		self.rows, self.rowed = seen.rows, allowed.watchRows(seen.rows)
	end
	local ok, fault = xpcall(self.stage.game, debug.traceback, self.stage)
	Time.delta = before
	if not ok then
		error(fault, 0)
	end
	if self.pass ~= nil then
		self.pass()
	end
	local plates = self.stage.view.plates
	if plates ~= nil then
		-- A chunk of blocks is an image once it has stood for some seconds (Plates): a frame is one.
		self.stood = (self.stood or os.clock()) + 1
		plates.now = function(): number
			return self.stood
		end
	end
end

function Eye.step(self: any, ticks: number)
	for _ = 1, ticks do
		busyworld.step(self.busy)
		self:frame(1)
	end
end

function Eye.see(self: any, folder: any): Shown
	-- A core that lands or starts has the camera follow it, and zooms.
	local camera = Core.camera
	self.x, self.y, self.scale = camera.position.x, camera.position.y, self.options.width / camera.width
	local pixelsOf = self.images.pixelsOf
	local things = paint.read(folder, pixelsOf)
	allowed.soften(things, self.burst)
	allowed.softSpills(things, {}, self.spilt)
	return {
		things = things,
		picture = paint.draw(things, {
			x = self.x,
			y = self.y,
			width = self.options.width,
			height = self.options.height,
			scale = self.scale,
		}, pixelsOf),
	}
end

-- How many frames more it has: the fog is drawn every sixth, a jump's sprites come 400 in each, and images of blocks (Plates) one after the
-- other, each of them 10 frames before its sprites go.
local SETTLES = 32

function Eye.kept(self: any, settles: number?): Shown
	if settles == 0 then
		-- Just as the last frame left it.
		return self:see(self.folder)
	end
	local rests, random = self.stage.RESTS, Mathf.rand
	local Stage = getmetatable(self.stage)
	Stage.RESTS = false
	-- A parade of all that there is has more white images than a client has room for, and then what flashes is only tinted (Whites).
	self.stage.view.whites.pixels = 0
	local pictures = self.stage.list.pictures
	local view = self.stage.view
	allowed.still(view)
	self.joined, self.legged, self.bodied = allowed.watch(pictures, view)
	self.burst = allowed.watchBursts(view.bursts)
	self.spilt = allowed.watchSpills(view.spills)
	for _ = 1, settles or SETTLES do
		lucky()
		self:frame(0)
	end
	Stage.RESTS, Mathf.rand, pictures.join = rests, random, nil
	-- The parts that show more than one belt.
	self.lined = {}
	local boards = view.sprites.boards
	for _, known in if boards ~= nil and boards.lines ~= nil then boards.lines.known else {} do
		for _, member in known.out.members do
			if member.looks ~= nil then
				self.lined[member] = true
			end
		end
	end
	-- What images of blocks show in place of their sprites.
	self.plated = {}
	for _, record in if view.plates ~= nil then view.plates.records else {} do
		for _, item in record.standing.items do
			if record.seen == view.plates.frame - 1 and item.ceded then
				self.plated[item] = true
			end
		end
	end
	view.strides.again, view.bodies.draw, view.bursts.again, view.spills.again = nil, nil, nil, nil
	return self:see(self.folder)
end

function Eye.plain(self: any): Shown
	local renderer, random = Vars.renderer, Mathf.rand
	local before = {}
	for _, name in { "blocks", "fog", "lights" } do
		before[name] = renderer[name]
	end
	local visible, flags = {}, {}
	for _, tile in Vars.world.tiles do
		local build = tile.build
		if build ~= nil and rawequal(build.tile, tile) then
			visible[build] = build.wasVisible
			flags[build] = { build.visibleFlagsHi, build.visibleFlagsLo }
		end
	end
	local WorldView = self.WorldView
	local wake, batch = Idle.wake, Core.batch
	local jumps, comes, plates = WorldView.jumps, WorldView.comes, WorldView.PLATES
	local folder = roblox.Instance.new("Folder")
	local list = DrawList.new()
	local view: any = nil
	local unlegs, unstep = nil :: (() -> ())?, nil :: (() -> ())?
	local unburst: (() -> ())?, unspill: (() -> ())? = nil, nil
	local drop: (() -> ())? = nil
	local delta = Time.delta
	-- A client has no such view: its images take none of the client's memory.
	local service = self.images.service
	local holds, clients = service.holds, table.clone(service.images)
	service.holds = nil
	-- Nor has upstream's renderer a picture of the map in place of it.
	local detail, overview = Core.camera.detail, renderer.overview
	Core.camera.detail, renderer.overview = nil, nil
	local ok, fault = xpcall(function()
		Idle.wake = function() end
		short(false)
		Renderer.drawGroup = allowed.ordered(self.joined)
		unlegs = allowed.legs(self.stage.view, self.legged)
		unstep = allowed.steps(self.stage.view, self.bodied)
		unburst = allowed.bursts(self.burst)
		unspill = allowed.spills(self.spilt)
		WorldView.jumps, WorldView.comes, WorldView.PLATES = false, nil, false
		view = WorldView.new(self.stage.assets, folder)
		local options = view.sprites.options
		-- The discs stay: without them a disc has the mean of its middle's color and its edge's, where upstream goes from one to the other.
		options.floors, options.circle, options.ahead, options.still = nil, nil, nil, 0
		view.slow = true
		-- What a logic display shows was drawn into its buffer once, as its processor said so. There is no other.
		local images, others = view.images, self.stage.images
		local find = getmetatable(images).find
		function images.find(own: any, texture: any, pixmap: any): ...any
			local object, map, black = find(own, texture, pixmap)
			if object ~= nil then
				return object, map, black
			end
			return others:find(texture, pixmap)
		end
		view.backend.createGroup = false
		Core.batch = list
		list:begin()
		drop = Events.collect(function()
			renderer.blocks = BlockRenderer.new()
			renderer.fog = FogRenderer.new()
			if self.known ~= nil then
				function renderer.fog.copyFromCpu(own: any)
					local control = Vars.fogControl
					function control.getDiscovered()
						return self.known
					end
					FogRenderer.copyFromCpu(own)
					control.getDiscovered = nil
				end
				for _, event in self.discovered do
					renderer.fog:handleEvent(event[1], event[2])
				end
			end
			renderer.lights = LightRenderer.new()
		end)
		renderer.blocks.cracks, renderer.blocks.brokenFade = before.blocks.cracks, before.blocks.brokenFade
		Time.delta = 0
		renderer.blocks:reload()
		renderer.blocks.floor:reload()
		for _ = 1, 2 do
			-- What reloads draws into buffers.
			lucky()
			renderer:draw()
			list:finish()
			view:show(list, Core.graphics:getWidth(), 0)
			list:begin()
		end
	end, debug.traceback)
	Core.camera.detail, renderer.overview = detail, overview
	service.holds = holds
	for image in service.images do
		if clients[image] == nil then
			image.apart = true
		end
	end
	Time.delta = delta
	Core.batch = batch
	Idle.wake = wake
	short(true)
	WorldView.jumps, WorldView.comes, WorldView.PLATES = jumps, comes, plates
	if unlegs ~= nil then
		unlegs()
	end
	if unstep ~= nil then
		unstep()
	end
	if unburst ~= nil then
		unburst()
	end
	if unspill ~= nil then
		unspill()
	end
	if drop ~= nil then
		drop()
	end
	for name, value in before do
		renderer[name] = value
	end
	for build, was in visible do
		build.wasVisible = was
		build.visibleFlagsHi, build.visibleFlagsLo = flags[build][1], flags[build][2]
	end
	Mathf.rand = random
	if not ok then
		error(fault, 0)
	end
	local seen = self:see(folder)
	view.sprites:destroy()
	view.backend:clear()
	folder:Destroy()
	return seen
end

-- What differs between the two now, the largest patch first.
function Eye.patches(self: any, most: number?, settles: number?): ({ compare.Patch }, Shown, Shown)
	local kept = self:kept(settles)
	local plain = self:plain()
	local options = self.options
	local view = { x = self.x, y = self.y, width = options.width, height = options.height, scale = self.scale }
	local world = Vars.world
	local edge = { -4, -4, world:width() * 8 - 4, world:height() * 8 - 4 }
	local soft = allowed.soft(self.burst)
	allowed.softSpills({}, soft, self.spilt)
	allowed.softRows(soft, self.rowed)
	if Vars.renderer.overview ~= nil and Core.camera.detail ~= nil then
		allowed.far(soft, edge, Core.camera.detail)
	end
	return compare.patches(kept, plain, view, self.images.nameOf, most, edge, soft), kept, plain
end

function Eye.close(self: any)
	short(false)
	FloorRenderer.dynamic = false
	Mathf.rand, Draw.sclField, Effect.spares, Fonts.outline = self.random, self.sclField, self.spares, self.outline
	Threads.setBeside(nil)
	hosts.run = run
	-- As the world had them, and then as it found them.
	Core.scene, Core.assets = self.scene, self.loaded
	Icon.warning, Icon.adminSmall = self.icons[1] or nil, self.icons[2] or nil
	self.busy.close()
	self.drop()
	Core.settings = self.settings
end

return Eye
