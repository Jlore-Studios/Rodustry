--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's maps and their pictures, which only a player's own games and the campaign's screens need. Upstream reads them before the
-- main menu. That would be some 400 KB for each player to wait for, eight seconds at 50 KB a second, and who comes to play in the
-- server's world needs none of it.
--
--   local later = Later.new(files, own)      files: Files, own: HostFiles
--   later:install(loaded)                    once the interface is there. loaded is called in a frame, once the maps are, with what to
--                                            call once they have their pictures
--   later:update(seen)                       each frame: they come once the main menu has been seen for a while
--   later:need()                             waits for them. Where the game uses them, that is done already
--
-- A screen that shows them opens once they are there, with the game's loading screen until then. Whatever else asks for them, a class's
-- method or a save that is read, waits. A list of maps waits for the pictures too: it keeps those that it was made with.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("./Breaks")
local Files = require("./Files")
local HostFiles = require("./host/HostFiles")
local Notices = require("./Notices")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Maps = require(core:WaitForChild("maps"):WaitForChild("Maps")) :: any
local Seq = require(core:WaitForChild("arc"):WaitForChild("struct"):WaitForChild("Seq")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Later = {}
Later.__index = Later

-- After how many frames of the main menu they are asked for, so that who goes on at once doesn't wait for them on their connection.
Later.SOON = 120
-- How many seconds of each frame reading them takes when a player waits for it. Else it is Breaks.SHARE.
Later.HURRY = 0.03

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

local MAPS, PICTURES = "maps/default/", "previews/"
-- What the game asks for in the middle of a frame, as the enemy of a player's own game first builds a base (Launcher's lateBases).
local PARTS = table.freeze({ "basepartnames", "baseparts/" })
-- Maps.load needs all of upstream's maps. A place can be built without, and the specs' has a few of its files.
local ONE = "maps/default/maze.msav"

-- The entries of the main menu that lead to a screen with maps.
local ENTRIES = { "campaign", "custom", "editor", "load" }

export type Later = typeof(setmetatable(
	{} :: {
		files: Files.Files,
		own: HostFiles.HostFiles,
		loaded: (pictured: () -> ()) -> (),
		state: "waits" | "runs" | "done",
		pictured: boolean,
		-- For how many frames the main menu has been there.
		idle: number,
		-- Whether the menu has begun it. If that fails, only one who needs it tries again.
		begun: boolean,
		-- The screen that opens next.
		opens: { dialog: any }?,
	},
	Later
))

function Later.new(files: Files.Files, own: HostFiles.HostFiles): Later
	return setmetatable({
		files = files,
		own = own,
		loaded = function(_pictured: () -> ()) end,
		state = "waits" :: "waits" | "runs" | "done",
		pictured = false,
		idle = 0,
		begun = false,
		opens = nil :: { dialog: any }?,
	}, Later)
end

-- One after the other, so that a player who goes on waits for no more than that.
local function fetch(self: Later): boolean
	return self.files.fetch(MAPS) and self.files.fetch(PICTURES)
end

local function read(self: Later)
	for name, bytes in self.files.folder(PICTURES) do
		self.own:put(name, bytes)
	end
	-- The game sees all of them or none.
	local all = setmetatable({ maps = Seq.new() }, Maps) :: any
	Maps.load(all)
	Vars.maps.maps:addAll(all.maps)
	-- A save knows its map, but these were read before (SaveMeta.new).
	for _, slot in Vars.control.saves:getSaveSlots() do
		local meta = slot.meta
		if meta ~= nil and meta.map == nil then
			local name = meta.tags:get("mapname")
			meta.map = all.maps:find(function(map: any): boolean
				return map:name() == name
			end)
		end
	end
end

-- Has them, or waits for whoever gets them. Returns nothing if all went well, or what went wrong.
local function finish(self: Later): string?
	while self.state == "runs" do
		task.wait()
	end
	if self.state == "done" then
		return nil
	end
	self.state = "runs"
	local ok, fault = xpcall(function()
		if not fetch(self) then
			error("the server didn't send them", 0)
		end
		read(self)
	end, function(thrown: any): string
		return debug.traceback(tostring(thrown), 2)
	end)
	self.state = if ok then "done" else "waits"
	if not ok then
		return `couldn't load the maps: {fault}`
	end
	Core.app:post(function()
		self.loaded(function()
			self.pictured = true
		end)
	end)
	return nil
end

function Later.need(self: Later)
	local fault = finish(self)
	if fault ~= nil then
		error(fault, 0)
	end
end

-- Gets them beside the frames, and calls after with what went wrong, if something did.
local function beside(self: Later, share: number?, after: (fault: string?) -> ())
	task.spawn(function()
		-- Waiting for the server isn't work, and other work can go on meanwhile.
		if self.state == "waits" and not fetch(self) then
			after("couldn't load the maps: the server didn't send them")
			return
		end
		Breaks.beside(function()
			after(finish(self))
		end, share)
	end)
end

-- Has a dialog open once there is what it shows.
local function hold(self: Later, dialog: any, ready: () -> boolean)
	local show = dialog.show
	function dialog.show(it: any, ...: any): any
		if ready() then
			return show(it, ...)
		end
		local loading = Vars.ui.loadfrag
		local given = table.pack(...)
		local opens = { dialog = it }
		self.opens = opens
		loading:show()
		loading:setButton(function()
			self.opens = nil
			loading:hide()
		end)
		beside(self, Later.HURRY, function(fault: string?)
			local function open()
				if self.opens ~= opens then
					return
				elseif fault == nil and not ready() then
					Core.app:post(open)
					return
				end
				self.opens = nil
				loading:hide()
				if fault == nil then
					show(it, table.unpack(given, 1, given.n))
				else
					warn(`Rodustry: {fault}`)
					Notices.notLoaded()
				end
			end
			Core.app:post(open)
		end)
		return it
	end
end

function Later.install(self: Later, loaded: (pictured: () -> ()) -> ())
	self.loaded = loaded
	if not self.files.has(ONE) then
		self.state = "done"
		Core.app:post(function()
			loaded(function() end)
		end)
		return
	end
	local maps = Vars.maps
	for _, name in Later.OF_MAPS do
		maps[name] = function(it: any, ...: any): ...any
			self:need()
			return Maps[name](it, ...)
		end
	end
	local ui = Vars.ui
	for _, dialog in { ui.custom, ui.maps } do
		hold(self, dialog, function(): boolean
			return self.pictured
		end)
	end
	-- This one opens in a game too, where no pictures are loaded.
	hold(self, ui.load, function(): boolean
		return self.state == "done"
	end)
	hold(self, ui.planet, function(): boolean
		-- The owner of the server's campaign plays there, and not here.
		return self.state == "done" or Vars.net:client()
	end)
end

-- Whether the menu has an entry that leads to a screen with maps.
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

function Later.update(self: Later, seen: boolean)
	local free = seen and Vars.state:isMenu() and not Vars.net:active() and not Vars.ui.loadfrag:shown()
	self.idle = if free then self.idle + 1 else 0
	if self.idle <= Later.SOON or self.begun or self.state ~= "waits" or not leads() then
		return
	end
	self.begun = true
	beside(self, nil, function(fault: string?)
		if fault ~= nil then
			warn(`Rodustry: {fault}`)
		else
			self.files.ahead(PARTS)
		end
	end)
end

return Later
