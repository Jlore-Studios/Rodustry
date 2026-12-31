--!strict
-- Rodustry: original file (GPL-3.0).
-- Starts the game on a client, as upstream's ClientLauncher does and in its order: each frame loads some of the assets
-- and shows the loading screen, and once all are there the modules start, and the main menu is up.
--
--   Interface.prepare()
--   app:addListener(Launcher.new(stage, screen, provider, place, later))     provider: host/HostNet, the way to the server
--                                                                            place: the way in and out (Place)
--                                                                            later: the maps (Later)
--                                                                            backdrop: nil, or what has the game as a picture (Backdrop)
--
-- What differs from upstream's setup():
--   - Interface.prepare() has done what waits for the server's files: the settings, the texts and the atlas.
--   - Vars.renderer draws into Stage's list, and the interface into Screen's. What a module draws as it starts goes into
--     the list of the frames it draws.
--   - The sounds and the music are those of the place's SoundPack, through HostFiles. One that isn't in it is silent. The loading screen
--     has music (audio/Opening).
--   - The enemies' base parts, the planets' meshes, the maps and their pictures are loaded when something needs them, or beside the menu
--     (lateBases, planets, Later, previews).
--   - block_colors.png is made by upstream's packer (tools/sprites/run.sh). In a place built without it, a block's color on
--     a map is its own only where the code says it.
--   - There is no code in a mod (Mods), no OpenGL to describe and no limit on frames but Roblox's.
--   - There are no links: Roblox opens no web page, and its rules let a game send players to few. So the main menu has no
--     button to upstream's Discord server, and the About dialog is the place's own (Notices.about).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Backdrop = require("./Backdrop")
local Band = require("./Band")
local Breaks = require("./Breaks")
local First = require("./audio/First")
local Fitting = require("./Fitting")
local Foot = require("./Foot")
local HostNet = require("./host/HostNet")
local HostPlatform = require("./host/HostPlatform")
local Invites = require("./Invites")
local Later = require("./Later")
local Opening = require("./audio/Opening")
local OwnMenu = require("./OwnMenu")
local PlayerStats = require("./PlayerStats")
local Notices = require("./Notices")
local Place = require("./Place")
local Screen = require("./Screen")
local Stage = require("./Stage")
local Textures = require("./Textures")
local WayOut = require("./WayOut")

local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any
local Api = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc, coreCore = core:WaitForChild("arc"), core:WaitForChild("core")
local game_, graphics = core:WaitForChild("game"), core:WaitForChild("graphics")
local ApplicationCore = require(arc:WaitForChild("ApplicationCore")) :: any
local ApplicationListener = require(arc:WaitForChild("ApplicationListener")) :: any
local Class = require(core:WaitForChild("java"):WaitForChild("Class")) :: any
local Color = require(arc:WaitForChild("graphics"):WaitForChild("Color")) :: any
local Content = require(core:WaitForChild("ctype"):WaitForChild("Content")) :: any
local ContentLoader = require(coreCore:WaitForChild("ContentLoader")) :: any
local Control = require(coreCore:WaitForChild("Control")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(arc:WaitForChild("graphics"):WaitForChild("g2d"):WaitForChild("Draw")) :: any
local Events = require(arc:WaitForChild("Events")) :: any
local EventType = require(game_:WaitForChild("EventType")) :: any
local FileTree = require(coreCore:WaitForChild("FileTree")) :: any
local Fill = require(arc:WaitForChild("graphics"):WaitForChild("g2d"):WaitForChild("Fill")) :: any
local Fonts = require(core:WaitForChild("ui"):WaitForChild("Fonts")) :: any
local Links = require(core:WaitForChild("ui"):WaitForChild("Links")) :: any
local LoadRenderer = require(graphics:WaitForChild("LoadRenderer")) :: any
local Log = require(arc:WaitForChild("util"):WaitForChild("Log")) :: any
local Logic = require(coreCore:WaitForChild("Logic")) :: any
local MapEditor = require(core:WaitForChild("editor"):WaitForChild("MapEditor")) :: any
local MapObjectives = require(game_:WaitForChild("MapObjectives")) :: any
local MapPreviewLoader = require(core:WaitForChild("maps"):WaitForChild("MapPreviewLoader")) :: any
local Mods = require(core:WaitForChild("mod"):WaitForChild("Mods")) :: any
local Net = require(core:WaitForChild("net"):WaitForChild("Net")) :: any
local Music = require(arc:WaitForChild("audio"):WaitForChild("Music")) :: any
local MusicLoader = require(arc:WaitForChild("assets"):WaitForChild("loaders"):WaitForChild("MusicLoader")) :: any
local Musics = require(core:WaitForChild("gen"):WaitForChild("Musics")) :: any
local NetClient = require(coreCore:WaitForChild("NetClient")) :: any
local NetServer = require(coreCore:WaitForChild("NetServer")) :: any
local ObjectSet = require(arc:WaitForChild("struct"):WaitForChild("ObjectSet")) :: any
local PerfCounter = require(coreCore:WaitForChild("PerfCounter")) :: any
local PixmapPacker = require(arc:WaitForChild("graphics"):WaitForChild("g2d"):WaitForChild("PixmapPacker")) :: any
local Renderer = require(coreCore:WaitForChild("Renderer")) :: any
local Schematics = require(game_:WaitForChild("Schematics")) :: any
local Signs = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("Signs")) :: any
local Sound = require(arc:WaitForChild("audio"):WaitForChild("Sound")) :: any
local SoundLoader = require(arc:WaitForChild("assets"):WaitForChild("loaders"):WaitForChild("SoundLoader")) :: any
local Sounds = require(core:WaitForChild("gen"):WaitForChild("Sounds")) :: any
local SoundPriority = require(core:WaitForChild("audio"):WaitForChild("SoundPriority")) :: any
local Texture = require(arc:WaitForChild("graphics"):WaitForChild("Texture")) :: any
local Seq = require(arc:WaitForChild("struct"):WaitForChild("Seq")) :: any
local Threads = require(arc:WaitForChild("util"):WaitForChild("Threads")) :: any
local Throwable = require(core:WaitForChild("java"):WaitForChild("Throwable")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any
local UI = require(coreCore:WaitForChild("UI")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Version = require(coreCore:WaitForChild("Version")) :: any

local Launcher = setmetatable({}, ApplicationCore)
Launcher.__index = Launcher

local LOADING_FPS = 10
-- How many times as long as its picture took the loading goes on until the next: on a slow computer a picture takes 0.2 s.
local LOADS = 4
-- How long the loading screen takes to fade out, in seconds. Upstream's 0.5 hide nothing here: the world has come, and the player can play in it.
local CLEARS = 0.15
-- After how many frames with their unit in a world that has come it is on the screen: its first pictures are the longest there are. And how many
-- frames that is waited for at most: who watches has none.
local SHOWN, APPEARS = 60, 180
-- What a step of the start takes at least to have a line of its own (Marks).
local STEP = 0.015
-- The ticks after which a game that has begun has settled.
local CALM = 600

-- Core.assets tells what it loads apart by its class, whose names Class has only for what content is made of. Asking for one looks through
-- all of Class's, so this isn't done as this module loads: the entry script has gone through them before (Class.scan).
local function named()
	for name, module in
		{
			["mindustry.core.ContentLoader"] = ContentLoader,
			["mindustry.core.Control"] = Control,
			["mindustry.core.UI"] = UI,
			["mindustry.ctype.Content"] = Content,
			["mindustry.game.Schematics"] = Schematics,
			["mindustry.mod.Mods"] = Mods,
			["arc.graphics.g2d.PixmapPacker"] = PixmapPacker,
		} :: { [string]: any }
	do
		if Class.ofModule(module) == nil then
			Class.define(module, { name = name, kind = "class", opaque = true })
		end
	end
end

export type Launcher = any

function Launcher.new(
	stage: Stage.Stage,
	screen: Screen.Screen,
	provider: HostNet.HostNet,
	place: Place.Place,
	later: Later.Later,
	backdrop: Backdrop.Backdrop?
): Launcher
	named()
	local self: any = setmetatable({}, Launcher)
	ApplicationCore.construct(self)
	self.stage, self.screen, self.provider, self.place, self.later = stage, screen, provider, place, later
	self.backdrop = backdrop
	-- Behind a menu of the place's own there is no loading screen.
	self.opening = if backdrop == nil then Opening.new() else nil
	if self.opening ~= nil then
		First.into(Core.settings)
		-- By then there are the modules (setup).
		self.opening.heard = function(): boolean
			return Vars.control.sound:beginAhead()
		end
	end
	self.finished, self.written = false, false
	-- Whether all of the content is there: its init() makes the last of it.
	self.content = false
	-- Whether the server was asked for the world before the game was up.
	self.asked = false
	self.loader = nil
	-- The listener that is the interface, where there is one that a player sees.
	self.interface = nil
	-- For how many frames yet a world that came counts as one that loads (Breaks.loads).
	self.comes, self.appears = 0, 0
	self.beginTime = 0
	-- Whether what this does counts for the start (Marks), and whether the player's unit was seen.
	self.marked, self.alive = true, false
	return self
end

-- A module as a listener. Not all have every method, and what one draws goes where around() has it.
local function listener(module: any, around: ((run: () -> ()) -> ())?, update: (() -> ())?): any
	local out = {}
	for _, name in { "init", "resize", "update", "pause", "resume", "dispose" } do
		out[name] = function(_self: any, ...: any)
			(module[name] or ApplicationListener[name])(module, ...)
		end
	end
	if around ~= nil then
		local init = out.init
		function out.init(self: any)
			around(function()
				init(self)
			end)
		end
	end
	local updates: any = update or out.update
	function out.update(self: any)
		-- Nothing of the module before is half done.
		Breaks.slice()
		updates(self)
	end
	return setmetatable(out, { __index = ApplicationListener })
end

-- Loads a sound when it is first played.
local function sounds(resolver: (name: string) -> any): any
	local loader = SoundLoader.new(resolver)
	function loader.loadAsync() end
	function loader.loadSync(_self: any, _manager: any, _fileName: string, file: any, parameter: any?): any
		local sound = if parameter ~= nil and parameter.sound ~= nil then parameter.sound else Sound.new()
		sound:loadLazy(file)
		return sound
	end
	return loader
end

-- Loads music apart from the rest.
local function music(resolver: (name: string) -> any): any
	local loader = MusicLoader.new(resolver)
	function loader.loadAsync() end
	function loader.loadSync(_self: any, _manager: any, _fileName: string, file: any, parameter: any?): any
		local loaded = if parameter ~= nil and parameter.music ~= nil then parameter.music else Music.new()
		Core.executor:submit(function(): any
			local ok, thrown = pcall(loaded.load, loaded, file)
			if not ok then
				Log.errThrowable(`Error loading music: {file:path()}`, Throwable.of(thrown))
			end
			return nil
		end)
		return loaded
	end
	return loader
end

-- The parts of the enemy's bases are for a game or a map of the player's own, which most never make: two hundred files, read when the
-- first of them is asked for.
local function lateBases(bases: any): any
	local loaded = false
	return setmetatable({}, {
		__index = function(_: any, name: string): any
			if not loaded then
				loaded = true
				if Core.files:internal("basepartnames"):exists() then
					bases:load()
				end
			end
			return bases[name]
		end,
	})
end

-- Whether the player is in the menu, and not on the way into a game: then what they may want to see there is made.
local function inMenu(place: any): boolean
	return not place.hidden and Vars.state:isMenu() and not Vars.net:active()
end

-- The planets' meshes, one after another beside the frames, before somebody looks at the planets: in the menu, and in a campaign after its
-- first seconds. In any other game they wait until somebody does.
local function planets(place: any)
	local waiting, loaded = {}, 0
	for _, planet in Vars.content:planets() do
		if planet.unmade then
			table.insert(waiting, function()
				planet:loadMeshes()
			end)
		elseif planet.mesh ~= nil and planet.mesh.unmade ~= nil then
			table.insert(waiting, function()
				planet.mesh:make()
			end)
		end
	end
	Events.on(EventType.WorldLoadEvent, function()
		loaded = Time.globalTime
	end)
	local function next_()
		if #waiting == 0 then
			return
		elseif inMenu(place) or (Vars.state:isCampaign() and Time.globalTime - loaded > CALM) then
			local make = table.remove(waiting, 1) :: any
			Threads.beside(function()
				make()
				Core.app:post(next_)
			end)
		else
			Core.app:post(next_)
		end
	end
	next_()
end

-- Maps.createAllPreviews makes the pictures of all the maps that have none in one frame, and a map can take a second. So it
-- gets one map a frame. A place has the pictures of upstream's own maps (tools/files): these are the player's.
local function makePreviews()
	local maps = Vars.maps
	local waiting = maps.previewList
	if waiting.size == 0 then
		return
	end
	local map = waiting:first()
	waiting:remove(map)
	maps.previewList = ObjectSet.with(map)
	maps:createAllPreviews()
	Core.app:post(function()
		-- With what came in the meantime.
		waiting:addAll(maps.previewList)
		maps.previewList = waiting
		Core.app:post(makePreviews)
	end)
end

-- The pictures of the maps, for the menu's lists. Upstream loads them before anything is up. Here Control loads one after another, while the
-- menu is there: each takes some milliseconds. Calls done once all that the place has are there.
local function previews(place: any, done: () -> ())
	local waiting = Vars.maps:all():copy()
	local function next_()
		if inMenu(place) and Core.assets:isFinished() then
			if waiting.size == 0 then
				done()
				makePreviews()
				return
			end
			Vars.maps:loadPreviews(Seq.with(waiting:removeInt(0)))
		end
		Core.app:post(next_)
	end
	next_()
end

function Launcher.init(self: Launcher)
	self:setup()
	Marks.say("the assets are asked for")
	Marks.away("frames")
end

function Launcher.setup(self: Launcher)
	if not Core.files:internal("sprites/error.png"):exists() then
		error("This place has none of upstream's files: run tools/files before it's built (docs/lanes/ui.md)", 0)
	end
	Vars.checkLaunch()
	Vars.loadLogger()

	self.loader = LoadRenderer.new()
	Events.fire(EventType.ClientCreateEvent.new())

	Vars.loadFileLogger()
	PerfCounter.nanos = function(): number
		return os.clock() * 1e9
	end
	Vars.platform = HostPlatform.new(self.provider)
	NetClient.randomBytes = HostPlatform.randomBytes
	self.beginTime = Time.millis()

	local assets = Core.assets
	Vars.tree = FileTree.new()
	local function resolver(name: string): any
		return Vars.tree:resolve(name)
	end
	assets:setLoader(Texture, Textures.new(resolver))
	assets:setLoader(Texture, "." .. Vars.mapExtension, MapPreviewLoader.new())

	assets:setLoader(Sound, sounds(resolver))
	assets:setLoader(Music, music(resolver))

	assets:load("sprites/error.png", Texture)
	Vars.net = Net.new(Vars.platform:getNet())
	MapPreviewLoader.setupLoaders()
	Vars.mods = Mods.new()

	Version.init(Version.RODUSTRY)
	Vars.init()
	Vars.initWorld()
	Vars.editor = MapEditor.new()
	Vars.modDirectory:mkdirs()
	Vars.mods:load()
	Vars.schematics = Schematics.new()

	-- Upstream's come after the font. They are references of some bytes here, and the loading screen has its music from its first frames.
	Musics.load()

	Fonts.loadDefaultFont()

	Sounds.load()

	assets:loadRun("contentcreate", Content, function()
		Vars.content:createBaseContent()
		if Core.files:internal("sprites/block_colors.png"):exists() then
			Vars.content:loadColors()
		end
	end, function()
		Vars.content:createModContent()
	end)

	assets:load(Vars.mods)

	local stage: Stage.Stage, screen: Screen.Screen = self.stage, self.screen
	local function add(name: string, module: any, around: ((run: () -> ()) -> ())?, update: (() -> ())?)
		Vars[name] = module
		local made = listener(module, around, update)
		self:add(made)
		if name == "ui" and self.backdrop == nil then
			self.interface = made
		end
		-- Autoloads modules when necessary.
		if module.loadAsync ~= nil then
			assets:load(module)
		end
	end
	add("logic", Logic.new())
	add("control", Control.new())
	local backdrop: Backdrop.Backdrop? = self.backdrop
	add("renderer", Renderer.new(), nil, function()
		if backdrop ~= nil then
			backdrop:update(Core.graphics:getDeltaTime())
		end
		stage:game()
	end)
	local ui = UI.new()
	ui.quick = true
	-- Upstream queues this before the interface's fonts. HostFonts puts the icons on a font's page, so they come first.
	assets:loadRun("mergeUI", PixmapPacker, function() end, function()
		Fonts.mergeFontAtlas(Core.atlas)
	end)
	add("ui", ui, function(run)
		screen:into(run)
	end, function()
		if backdrop ~= nil then
			-- There is an interface, for much of the game asks it, but nobody sees it.
			self.provider:update()
			self.place:update()
			return
		end
		screen:turn(function()
			WayOut.give()
			Band.fit()
			Foot.fit()
			Fitting.fit()
			self.provider:update()
			self.place:update()
			self.later:update(not self.place.hidden)
			Vars.ui:update()
		end, stage.rests)
	end)
	add("netServer", NetServer.new())
	add("netClient", NetClient.new())

	assets:load(Vars.schematics)

	assets:loadRun("contentinit", ContentLoader, function()
		Vars.content:init()
		self.content = true
	end, function()
		Vars.content:load()
		Vars.mods:loadModPatches()
		-- As the server does: from here on no class gets another method.
		Breaks.rest(true)
		Api.settleClasses()
	end)
	-- Maps.new has it make the maps' pictures, which previews does.
	assets:getLoader(ContentLoader).loaded = function() end

	Vars.bases = lateBases(Vars.bases)

	assets:load("sprites/schematic-background.png", Texture).loaded = function(texture: any)
		texture:setWrap(Texture.TextureWrap["repeat"])
	end
end

function Launcher.resize(self: Launcher, width: number, height: number)
	-- The loading screen reads the size as it draws.
	if self.finished then
		ApplicationCore.resize(self, width, height)
	end
end

local function start(self: Launcher)
	self.loader:dispose()
	self.loader = nil
	SoundPriority.init()
	Links.links = {}
	for _, module in self.modules do
		module:init()
	end
	Core.scene:find("discord"):remove()
	Vars.ui.loadfrag.fades = CLEARS
	Vars.ui.host.show = Notices.cantHost
	Vars.ui.mods.show = Notices.noMods
	Vars.mods.getScripts = Notices.scripts
	Notices.keepCode(Vars.ui.logic)
	Band.add()
	WayOut.add()
	Fitting.add()
	OwnMenu.follow()
	Invites.add(self.place.said.paused)
	if self.place.said.robloxList then
		PlayerStats.useRobloxList()
	end
	MapObjectives.drawText = Signs.draw
	if self.backdrop ~= nil then
		self.backdrop:quiet(Vars.control.sound)
		self.backdrop:plain(Vars.content:blocks())
	end
	self.place:prepare()
	self.later:install(function(pictured: () -> ())
		previews(self.place, pictured)
	end)
	self.finished = true
	-- The player's own worlds, and the server's.
	Events.on(EventType.WorldLoadBeginEvent, function()
		Breaks.loads(true)
	end)
	Events.on(EventType.WorldLoadEvent, function()
		Marks.say("the world is made")
		self.comes, self.appears = SHOWN, APPEARS
	end)
	Events.fire(EventType.ClientLoadEvent.new())
	if self.opening ~= nil then
		self.opening:into(Vars.control.sound)
		self.opening = nil
	else
		First.over()
	end
	Log.info("Total time to load: @ms", { Time.timeSinceMillis(self.beginTime) })
	Vars.clientLoaded = true
	local function resize()
		ApplicationCore.resize(self, Core.graphics:getWidth(), Core.graphics:getHeight())
	end
	resize()

	-- Four frames on, it is up.
	local function after(frames: number, run: () -> ())
		if frames == 0 then
			run()
			return
		end
		Core.app:post(function()
			after(frames - 1, run)
		end)
	end
	Marks.say("the game comes up")
	after(4, function()
		Marks.say("four frames of it")
		resize()
		Breaks.loads(false)
		-- Marks the start as done.
		Vars.finishLaunch()
		self.place:start()
		planets(self.place)
	end)
end

-- Whether nobody sees the world, all of which was drawn. Its sprites are off the screen from this frame on, or back.
local function rests(self: Launcher, backdrop: Backdrop.Backdrop): boolean
	local still = backdrop:rests(self.stage:whole())
	self.stage:turnAway(still)
	return still
end

-- A frame of such a world. No tick of it is worked out, and nothing is drawn. What the server sends has come before (HostNet), and what that has the
-- game do a little later goes on, without the sparks and the smoke (Effect.spares). So does the place's music.
local function unseen(self: Launcher, backdrop: Backdrop.Backdrop)
	Core.assets:update()
	Vars.control.sound:update()
	Time.update()
	backdrop:clean()
	backdrop:goesOn()
	self.provider:update()
	self.place:update()
	Vars.netClient:update()
end

-- A frame in which the player pressed something: the interface goes first, before the game's own part of it, and shows the press as soon as
-- it is heard. In a fight the rest of a frame takes several of Roblox's (Pace). It is the interface's one turn in the frame, and to the game the
-- same as if the last frame had ended with it.
local function answers(self: Launcher)
	local interface = self.interface
	interface:update()
	for _, module in self.modules do
		if module ~= interface then
			module:update()
		end
	end
end

-- What Core.assets loads next.
local function next_(): string
	local assets = Core.assets
	if assets.tasks.size > 0 then
		return assets.tasks:peek().assetDesc.fileName
	end
	return if assets.loadQueue.size > 0 then assets.loadQueue:first().fileName else "the last asset"
end

function Launcher.update(self: Launcher)
	if self.marked then
		Marks.back()
	end
	PerfCounter.update:begin()

	if not self.finished then
		-- Its panels wait for a font. Once that is there a frame shows them, and does hardly more, however fast the rest comes.
		local written = Core.assets:isLoaded("tech")
		local shows = written and not self.written
		self.written = written
		local began = os.clock()
		if self.backdrop == nil then
			Marks.away("pictures")
			self.screen:frame(function()
				-- What the glow's clear color does upstream.
				Draw.color(Color.black)
				Fill.crect(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
				Draw.color()
				self.loader:draw()
			end, true)
			Marks.back()
			-- It is there to be seen from now on.
			Breaks.loads(true)
			Breaks.rest(true)
		end
		if self.opening ~= nil then
			self.opening:update(Core.graphics:getDeltaTime())
		end
		-- Core.assets:update(1000 / LOADING_FPS), but for the clock: the game's own stands still while a frame runs.
		local before = os.clock()
		local most = math.max(1 / LOADING_FPS, (before - began) * LOADS)
		local asks, player = false, Vars.player
		repeat
			local name = next_()
			local done = Core.assets:update()
			Marks.say(name, STEP)
			-- A place that goes straight into its world asks for it before the longest part of all, and what a frame sends is on its way once it
			-- is over. A player who was made in this frame isn't known yet.
			asks = self.content and not self.asked and self.place.said.straight
			if asks and player ~= nil then
				self.asked = true
				self.place:ahead()
				Marks.say("asked for the world")
			end
			if done and not asks then
				start(self)
			end
			shows = shows or (not written and Core.assets:isLoaded("tech"))
			Breaks.rest()
		until done or shows or asks or os.clock() - before > most
	elseif self.backdrop ~= nil and rests(self, self.backdrop) then
		unseen(self, self.backdrop)
	else
		Vars.asyncCore:begin()
		if Core.input.pointed and self.interface ~= nil then
			answers(self)
		else
			ApplicationCore.update(self)
		end
		Vars.asyncCore:end_()
		if self.backdrop == nil then
			First.remember(Core.settings:getInt("musicvol") / 100)
		end
		if self.marked and not self.alive and not Vars.player:dead() then
			self.alive = true
			Marks.say("the player's unit is there")
		end
		if self.comes > 0 then
			-- The world is there to be seen.
			Breaks.opens()
			self.appears -= 1
			if self.appears <= 0 or not Vars.player:dead() then
				self.comes -= 1
			end
			if self.comes == 0 then
				Breaks.loads(false)
				if self.marked then
					self.marked = false
					Marks.say("a second of play")
				end
			end
		end
	end

	PerfCounter.update:end_()

	local rawUpdate = PerfCounter.update:latestValueNs()
	for _, other in PerfCounter.displayedCounters do
		if other ~= PerfCounter.other then
			rawUpdate -= other:latestValueNs()
		end
	end
	PerfCounter.other:add(rawUpdate)

	for _, counter in PerfCounter.all do
		counter:checkUpdate()
	end
	if self.marked then
		Marks.away("frames")
	end
end

function Launcher.exit(_self: Launcher)
	Vars.finishLaunch()
end

function Launcher.pause(self: Launcher)
	-- A phone's player may leave for good, without another word.
	if Vars.mobile then
		Vars.finishLaunch()
	end
	if self.finished then
		ApplicationCore.pause(self)
	end
end

function Launcher.resume(self: Launcher)
	if self.finished then
		ApplicationCore.resume(self)
	end
end

return Launcher
