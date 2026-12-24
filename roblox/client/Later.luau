--!strict
-- Rodustry: original file (GPL-3.0).
-- What only a player's own games and the campaign's screens need: the maps and their pictures, the parts of the enemy's bases,
-- and the ground of the planets, as it is drawn. Upstream has all of it before the main menu. That would be 600 KB for each
-- player to wait for, and seconds of work, and who comes to play in the server's world needs none of it.
--
--   local later = Later.new(files, own)      files: Files, own: HostFiles
--   later:withoutGround(load)                load the content, whose planets get their ground when it is drawn or needed
--   later:install()                          once the interface is there, and nothing is asked for
--   later:update(seen)                       each frame: while the main menu is up and seen, it is made beside the frames
--   later:need("maps", "bases")              waits for it. Where the game uses it, that is done already.
--
-- A screen that shows some of it opens once that is there, with the game's loading screen until then. Whatever else asks for the
-- maps, a class's method or a save that is read, waits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("./Breaks")
local Files = require("./Files")
local HostFiles = require("./host/HostFiles")
local Notices = require("./Notices")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local AssetManager = require(arc:WaitForChild("assets"):WaitForChild("AssetManager")) :: any
local BaseRegistry = require(core:WaitForChild("ai"):WaitForChild("BaseRegistry")) :: any
local Content = require(core:WaitForChild("ctype"):WaitForChild("Content")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Events = require(arc:WaitForChild("Events")) :: any
local EventType = require(core:WaitForChild("game"):WaitForChild("EventType")) :: any
local MapPreviewLoader = require(core:WaitForChild("maps"):WaitForChild("MapPreviewLoader")) :: any
local Maps = require(core:WaitForChild("maps"):WaitForChild("Maps")) :: any
local ObjectSet = require(arc:WaitForChild("struct"):WaitForChild("ObjectSet")) :: any
local PlanetGrid = require(core:WaitForChild("graphics"):WaitForChild("g3d"):WaitForChild("PlanetGrid")) :: any
local Seq = require(arc:WaitForChild("struct"):WaitForChild("Seq")) :: any
local Texture = require(arc:WaitForChild("graphics"):WaitForChild("Texture")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Later = {}
Later.__index = Later

-- After how many frames of the main menu it begins, so that who goes on at once doesn't wait for it on their connection.
Later.SOON = 120
-- How many seconds of each frame it takes meanwhile, how many when a player waits for it, and how many of what has begun when
-- the player has gone into a world.
Later.SHARE, Later.HURRY, Later.LITTLE = 0.006, 0.03, 0.001

-- The methods of Maps that read or change its list.
Later.OF_MAPS = table.freeze({
	"all",
	"byName",
	"customMaps",
	"defaultMaps",
	"importMap",
	"loadPreviews",
	"moddedMaps",
	"reload",
	"removeMap",
	"saveMap",
})

-- The entries of the main menu that lead to it.
local ENTRIES = { "campaign", "custom", "editor", "load" }

-- "maps", "pictures", "bases" or "ground".
type Name = string

type Work = {
	-- What it reads, and which of that has to be there: a place can be built without.
	files: { string },
	there: string?,
	run: (self: Later) -> (),
	state: "waits" | "runs" | "done",
}

export type Later = typeof(setmetatable(
	{} :: {
		files: Files.Files,
		own: HostFiles.HostFiles,
		works: { [Name]: Work },
		-- The planets' parts that aren't made: the makers of each.
		grounds: { { planet: any, field: string, make: () -> any, stands: any } },
		-- For how many frames the main menu has been there.
		idle: number,
		-- What goes on beside the frames, and whether something went wrong, which only one who needs it tries again.
		fetching: boolean,
		working: boolean,
		failed: boolean,
		-- How many wait for it now.
		waiting: number,
		-- The screen that opens next.
		opens: { dialog: any }?,
	},
	Later
))

-- In the order they are made: the campaign is the menu's first entry.
local ORDER: { Name } = { "ground", "maps", "bases", "pictures" }

-- Maps.createAllPreviews makes the pictures of all the maps that have none in one frame, and a map can take a second. So it
-- gets one map a frame. A place has the pictures of upstream's own maps (tools/files): these are the player's.
local function makePictures()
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
		Core.app:post(makePictures)
	end)
end

local function loadMaps(_self: Later)
	-- The game sees all of them or none.
	local read = setmetatable({ maps = Seq.new() }, Maps) :: any
	Maps.load(read)
	Vars.maps.maps:addAll(read.maps)
	-- A save knows its map, but these were read before (SaveMeta.new).
	for _, slot in Vars.control.saves:getSaveSlots() do
		local meta = slot.meta
		if meta ~= nil and meta.map == nil then
			local name = meta.tags:get("mapname")
			meta.map = read.maps:find(function(map: any): boolean
				return map:name() == name
			end)
		end
	end
end

local function loadPictures(self: Later)
	for name, bytes in self.files.folder("previews/") do
		self.own:put(name, bytes)
	end
	-- Not Core.assets, which the game's frames may use while this one waits.
	local assets = AssetManager.new()
	assets:setLoader(Texture, "." .. Vars.mapExtension, MapPreviewLoader.new())
	assets:loadRun("contentcreate", Content, function() end)
	Maps.loadPreviews(Vars.maps, assets)
	while not assets:update() do
		Breaks.rest()
	end
	-- Those that have none are known from the next frame on.
	Core.app:post(function()
		Core.app:post(makePictures)
	end)
end

local function loadBases(_self: Later)
	-- Here too, all or nothing.
	local read = BaseRegistry.new()
	read:load()
	for name, value in read do
		Vars.bases[name] = value
	end
end

local function makeGround(self: Later)
	while #self.grounds > 0 do
		local ground = self.grounds[1]
		local made = ground.make()
		if ground.planet[ground.field] == ground.stands then
			ground.planet[ground.field] = made
		elseif made ~= nil then
			-- The game has made it anew in the meantime.
			made:dispose()
		end
		table.remove(self.grounds, 1)
	end
	PlanetGrid.release()
end

function Later.new(files: Files.Files, own: HostFiles.HostFiles): Later
	local function work(names: { string }, there: string?, run: (self: Later) -> ()): Work
		return { files = names, there = there, run = run, state = "waits" }
	end
	return setmetatable({
		files = files,
		own = own,
		works = {
			ground = work({}, nil, makeGround),
			-- Maps.load needs all of upstream's maps, and the specs' place has a few of its files.
			maps = work({ "maps/default/" }, "maps/default/maze.msav", loadMaps),
			pictures = work({ "previews/" }, "maps/default/maze.msav", loadPictures),
			bases = work({ "basepartnames", "baseparts/" }, "basepartnames", loadBases),
		},
		grounds = {},
		idle = 0,
		fetching = false,
		working = false,
		failed = false,
		waiting = 0,
		opens = nil :: { dialog: any }?,
	}, Later)
end

-- A planet with sectors is a mesh of up to 80,000 triangles, and clouds. The other planets are small, and stay as they are:
-- making a rock also gives it its color.
function Later.withoutGround(self: Later, load: () -> ())
	local makers: { [any]: { [string]: any } } = {}
	for _, planet in Vars.content:planets() do
		if planet.grid == nil then
			continue
		end
		makers[planet] = {}
		for _, field in { "mesh", "cloudMesh" } do
			local maker = planet[field .. "Loader"]
			makers[planet][field] = maker
			planet[field .. "Loader"] = function(): any
				local stands = {
					render = function(_self: any, ...: any)
						self:need("ground")
						local made = planet[field]
						if made ~= nil then
							made:render(...)
						end
					end,
					dispose = function() end,
				}
				table.insert(self.grounds, { planet = planet, field = field, make = maker, stands = stands })
				return stands
			end
		end
	end
	load()
	for planet, fields in makers do
		for field, maker in fields do
			planet[field .. "Loader"] = maker
		end
	end
end

local function fetch(self: Later, work: Work): boolean
	for _, path in work.files do
		if not self.files.fetch(path) then
			return false
		end
	end
	return true
end

-- Does it, or waits for whoever does it. Returns nothing if all went well, or what went wrong.
local function finish(self: Later, name: Name): string?
	local work = self.works[name]
	while work.state == "runs" do
		task.wait()
	end
	if work.state == "done" then
		return nil
	end
	work.state = "runs"
	local ok, fault = xpcall(function()
		if work.there == nil or self.files.has(work.there) then
			if not fetch(self, work) then
				error("the server didn't send its files", 0)
			end
			work.run(self)
		end
	end, function(thrown: any): string
		return debug.traceback(tostring(thrown), 2)
	end)
	work.state = if ok then "done" else "waits"
	return if ok then nil else `couldn't load the {name}: {fault}`
end

-- How much of a frame there is for it.
local function pace(self: Later)
	if self.waiting > 0 then
		Breaks.give(Later.HURRY)
	else
		Breaks.give(if self.working and self.idle == 0 then Later.LITTLE else nil)
	end
end

local function waits(self: Later, more: number)
	self.waiting += more
	pace(self)
end

function Later.need(self: Later, ...: Name)
	for _, name in { ... } do
		if self.works[name].state ~= "done" then
			waits(self, 1)
			local fault = finish(self, name)
			waits(self, -1)
			if fault ~= nil then
				error(fault, 0)
			end
		end
	end
end

local function done(self: Later, names: { Name }): boolean
	for _, name in names do
		if self.works[name].state ~= "done" then
			return false
		end
	end
	return true
end

-- Makes them beside the frames, and calls after with what went wrong, if something did.
local function beside(self: Later, names: { Name }, after: (fault: string?) -> ())
	-- Waiting for the server isn't work, and other work can go on meanwhile.
	task.spawn(function()
		for _, name in names do
			local work = self.works[name]
			if work.state == "waits" and (work.there == nil or self.files.has(work.there)) then
				fetch(self, work)
			end
		end
		Breaks.beside(function()
			local fault = nil
			for _, name in names do
				fault = fault or finish(self, name)
			end
			after(fault)
		end, Later.SHARE)
	end)
end

-- Has a dialog open once it has what it shows.
local function hold(self: Later, dialog: any, needs: () -> { Name })
	local show = dialog.show
	function dialog.show(it: any, ...: any): any
		local names = needs()
		if done(self, names) then
			return show(it, ...)
		end
		local loading = Vars.ui.loadfrag
		local given = table.pack(...)
		local opens = { dialog = it }
		local waited = false
		local result: string? = nil
		local over = false
		local function open()
			if self.opens ~= opens then
				return
			end
			self.opens = nil
			if result == nil then
				show(it, table.unpack(given, 1, given.n))
			else
				warn(`Rodustry: {result}`)
				Notices.notLoaded()
			end
		end
		self.opens = opens
		waits(self, 1)
		beside(self, names, function(fault: string?)
			waits(self, -1)
			result, over = fault, true
			if waited then
				Core.app:post(function()
					if self.opens == opens then
						loading:hide()
						open()
					end
				end)
			end
		end)
		if over then
			open()
			return it
		end
		waited = true
		loading:show()
		loading:setButton(function()
			self.opens = nil
			loading:hide()
		end)
		return it
	end
end

function Later.install(self: Later)
	local maps = Vars.maps
	for _, name in Later.OF_MAPS do
		maps[name] = function(it: any, ...: any): ...any
			self:need("maps")
			return Maps[name](it, ...)
		end
	end
	local function games(): { Name }
		return { "maps", "bases", "pictures" }
	end
	local ui = Vars.ui
	hold(self, ui.custom, games)
	hold(self, ui.maps, games)
	hold(self, ui.load, games)
	hold(self, ui.planet, function(): { Name }
		-- The owner of the server's campaign plays there, and not here.
		return if Vars.net:client() then { "ground" } else { "ground", "maps", "bases" }
	end)
	-- Whatever way led to a game of the player's own, its enemy can build.
	Events.on(EventType.WorldLoadEvent, function()
		if not Vars.net:client() then
			self:need("bases")
		end
	end)
end

-- Whether the menu has an entry that leads to it.
local function leads(): boolean
	local entries = Vars.ui.menufrag.entries
	if entries == nil then
		return true
	end
	for _, name in ENTRIES do
		if entries[name] then
			return true
		end
	end
	return false
end

-- The first of a work's files that isn't here.
local function missing(self: Later, work: Work): string?
	if work.there ~= nil and self.files.has(work.there) then
		for _, path in work.files do
			if not self.files.here(path) then
				return path
			end
		end
	end
	return nil
end

function Later.update(self: Later, seen: boolean)
	local free = seen and Vars.state:isMenu() and not Vars.net:active() and not Vars.ui.loadfrag:shown()
	self.idle = if free then self.idle + 1 else 0
	pace(self)
	if self.idle <= Later.SOON or self.failed or not leads() then
		return
	end
	-- One file, or folder, and one work at a time, so that a player who goes on waits for no more than that.
	for _, name in ORDER do
		local work = self.works[name]
		if work.state ~= "waits" then
			continue
		end
		local path = missing(self, work)
		if path ~= nil then
			if not self.fetching then
				self.fetching = true
				task.spawn(function()
					self.failed = not self.files.fetch(path) or self.failed
					self.fetching = false
				end)
			end
		elseif not self.working then
			self.working = true
			Breaks.beside(function()
				local fault = finish(self, name)
				self.working = false
				if fault ~= nil then
					self.failed = true
					warn(`Rodustry: {fault}`)
				end
			end, Later.SHARE)
		end
	end
end

return Later
