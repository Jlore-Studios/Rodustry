--!strict
-- Rodustry: original file (GPL-3.0).
-- A world behind a menu (docs/API.md, "A world behind a menu"): the place has a menu of its own, and this client only shows the server's
-- world behind it. It has no interface, hears no key and makes no sound but the music that the place asks for, and if it fails, the player loses
-- a picture and not their game.
--
--   if Backdrop.isOn(script) then             the place's project gives this client's script the attribute RodustryBackdrop
--   Backdrop.cover(playerGui, script)         a sheet of that color lies over everything of this client's from its first moment
--   Backdrop.awaits(player)                   returns once there is somewhere to look: until then nothing has been loaded
--   local backdrop = Backdrop.new(player, said.views, sheet, said.music)
--   backdrop:prepare()                        once the settings are there
--   backdrop:update(seconds)                  before each of the game's frames is drawn
--
-- Where to look is the player's attribute RodustryLook: the name of a view, or "x,y,width,height" in tiles. The server sets it
-- (Server.look), or whatever script the place has for it. As it changes, the sheet comes over what was seen, and goes when the next is there.
--
-- How much of the world they see is the attribute RodustrySeen, which the script of the place's menu sets on the player's own machine: what lies over the
-- world is known there, and at once.
--
--   "all"      as without it
--   "dimmed"   a page of the menu lies over it: it is drawn some four times a second, without what is small or short (Reach.plain), and stands between
--   "none"     nothing of it is seen: it isn't drawn, the camera looks away from it, and the sheet is in its place
--
-- With both of these the game itself has a frame 20 times a second (apartness), which is enough for its clock and its music. As all of it is seen again
-- it is there at once, as it was, and a frame or two later as it is. Until a view is there for the first time, it is drawn as ever, under the sheet.
--
-- What it needs of the game it requires as late as it can: the game takes seconds to load, and the place's menu is already in use.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Views = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Views")) :: any

local Backdrop = {}
Backdrop.__index = Backdrop

Backdrop.MARK, Backdrop.LOOK, Backdrop.SEE = "RodustryBackdrop", Views.LOOK, Views.SEE

-- Over all of this client's ScreenGuis, which are far behind 0, and under the place's.
Backdrop.ORDER = -1
-- How many of the game's frames go by before the sheet goes: as the world comes, for its ground, its units and what is on its belts
-- come one after another, and as the camera went elsewhere in it.
Backdrop.COMES, Backdrop.SETTLES = 60, 8
-- Seconds that the sheet takes to come, and to go.
Backdrop.FADES = 0.35
-- How far apart the game's frames are while the world isn't seen well, in seconds: its clock can pass 4 ticks in one (Pace.LONGEST).
Backdrop.APART = 1 / 20
-- For how many ticks a picture of it stands while it is seen. What moves glides on between two.
Backdrop.PICTURES = 4

-- The settings that a menu's picture has: no sound, no shaking, and nothing that is there to help a player.
local SETTINGS: { [string]: any } = {
	sfxvol = 0,
	musicvol = 0,
	ambientvol = 0,
	screenshake = 0,
	indicators = false,
	playerindicators = false,
}

export type Backdrop = typeof(setmetatable(
	{} :: {
		player: Player,
		views: { any },
		sheet: Frame,
		-- Whether the world has its music: the place said when (Server.start's music).
		music: boolean,
		core: any,
		vars: any,
		-- What is looked at now, as it was asked for, and for how many frames yet it isn't there.
		looks: string?,
		waits: number,
		-- How clear the sheet is, from 0 to 1.
		clear: number,
		-- Whether the camera looks away from the world.
		away: boolean,
	},
	Backdrop
))

-- Whether this client is one, by its script.
function Backdrop.isOn(script_: Instance): boolean
	return script_:GetAttribute(Backdrop.MARK) ~= nil
end

-- Lays the sheet over everything, in the color that the attribute has as "14171c", or in black.
function Backdrop.cover(playerGui: Instance, script_: Instance): Frame
	local said = script_:GetAttribute(Backdrop.MARK)
	local gui = Instance.new("ScreenGui")
	gui.Name = "RodustryBackdrop"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = Backdrop.ORDER
	local sheet = Instance.new("Frame")
	sheet.Size = UDim2.fromScale(1, 1)
	sheet.BorderSizePixel = 0
	sheet.BackgroundColor3 = if type(said) == "string" then Color3.fromHex(said) else Color3.new(0, 0, 0)
	sheet.Parent = gui
	gui.Parent = playerGui
	return sheet
end

-- Yields until there is somewhere to look. A place whose menu nobody stays in has loaded nothing of the game for it.
function Backdrop.awaits(player: Player)
	while type(player:GetAttribute(Backdrop.LOOK)) ~= "string" do
		player:GetAttributeChangedSignal(Backdrop.LOOK):Wait()
	end
end

-- views, music: what the server says of them (Remotes.Said).
function Backdrop.new(player: Player, views: string?, sheet: Frame, music: string?): Backdrop
	local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
	return setmetatable({
		player = player,
		views = Views.read(views or ""),
		sheet = sheet,
		music = music ~= nil,
		core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any,
		vars = require(core:WaitForChild("Vars")) :: any,
		looks = nil :: string?,
		waits = 0,
		clear = 0,
		away = false,
	}, Backdrop)
end

function Backdrop.prepare(self: Backdrop)
	for name, value in SETTINGS do
		if name ~= "musicvol" or not self.music then
			self.core.settings:put(name, value)
		end
	end
end

-- What lies over the world: all of the sheet while there is none to be seen.
local function lay(self: Backdrop)
	local clear = if self.away then 0 else self.clear
	if self.sheet.BackgroundTransparency ~= clear then
		self.sheet.BackgroundTransparency = clear
	end
end

local function clears(self: Backdrop, clear: number)
	if self.clear ~= clear then
		self.clear = clear
		lay(self)
	end
end

local function said(self: Backdrop): string
	local much = self.player:GetAttribute(Backdrop.SEE)
	return if type(much) == "string" and Views.SEEN[much] then much else "all"
end

-- How much of the world is seen (Behind.place). What is asked for is made first.
function Backdrop.seen(self: Backdrop): string
	if self.looks == nil or self.waits > 0 or self.looks ~= (self.player:GetAttribute(Backdrop.LOOK) or "") then
		return "all"
	end
	return said(self)
end

-- Pace.apartness.
function Backdrop.apartness(self: Backdrop): number
	return if self:seen() == "all" then 0 else Backdrop.APART
end

-- In each of the screen's frames: whether the camera looks away now (Stage.away).
function Backdrop.between(self: Backdrop, away: boolean)
	if self.away ~= away then
		self.away = away
		lay(self)
	end
end

-- There is no picture any more, and there won't be.
function Backdrop.over(self: Backdrop)
	clears(self, 0)
end

-- Has the camera where it is to look.
local function look(self: Backdrop)
	local world, tilesize = self.vars.world, self.vars.tilesize
	local view = Views.find(self.views, self.looks or "")
		or self.views[1]
		or { x = world:width() / 2, y = world:height() / 2, width = world:width(), height = world:height() }
	local renderer, graphics = self.vars.renderer, self.core.graphics
	self.core.camera.position:set(view.x * tilesize, view.y * tilesize)
	local scale =
		math.min(graphics:getWidth() / (view.width * tilesize), graphics:getHeight() / (view.height * tilesize))
	-- As far as it takes, whatever a player's zoom may be, and at once.
	renderer.minZoom, renderer.maxZoom = 0, math.huge
	renderer.targetscale, renderer.camerascale = scale, scale
end

-- seconds: since the frame before.
function Backdrop.update(self: Backdrop, seconds: number)
	if not self.vars.state:isGame() then
		self.looks = nil
		clears(self, 0)
		return
	end
	local looks = self.player:GetAttribute(Backdrop.LOOK)
	local asked = if type(looks) == "string" then looks else ""
	-- Nobody sees it come or go.
	local step = if said(self) == "none" then 1 else seconds / Backdrop.FADES
	if self.looks == nil then
		self.looks, self.waits = asked, Backdrop.COMES
	elseif self.looks ~= asked then
		clears(self, math.max(self.clear - step, 0))
		if self.clear == 0 then
			self.looks, self.waits = asked, Backdrop.SETTLES
		end
	elseif self.waits > 0 then
		self.waits -= 1
	else
		clears(self, math.min(self.clear + step, 1))
	end
	look(self)
end

return Backdrop
