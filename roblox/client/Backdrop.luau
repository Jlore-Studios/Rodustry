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
--   backdrop:quiet(Vars.control.sound)        once the game's modules are there
--   backdrop:plain(Vars.content:blocks())     the same
--   backdrop:update(seconds)                  before each of the game's frames is drawn
--   if backdrop:rests(whole) then             as each of the game's frames begins: whether it has nothing to do, for nobody sees the world. whole:
--                                             whether what is looked at was drawn, all of it (Stage.whole)
--
-- Where to look is the player's attribute RodustryLook: the name of a view, or "x,y,width,height" in tiles. The server sets it
-- (Server.look), or whatever script the place has for it. As it changes, the sheet comes over what was seen, and goes when the next is there,
-- with its floor.
--
-- How much of it is seen is the player's attribute RodustrySeen, which the server sets with it (Views.HOW). Behind a page that covers it, "none", nothing
-- is drawn or worked out, and nothing of it is on the screen (Launcher), but it is all there and back in the frame in which that ends. Behind one
-- that dims it, "dimmed", it is drawn every DIMMED ticks and stands between, and the game has a frame in three of the screen's. Both begin once what
-- is looked at has been drawn as a whole, so that is made ready behind any page.
--
-- What the player may look at next is RodustryNext, which the server has from prepare. Its picture is made beside the one that is seen, in small pieces
-- (Stage.prepare), and so is that of a place to look at that wasn't prepared. Until all of it is there the old one stays. Then the camera turns from the
-- one to the other, under a sheet that comes and goes in DIPS each: Roblox has one camera, and a thousand sprites that fade one by one cost more than the
-- battle does. Only a place that overlaps what is seen can't be made so, for its sprites would be seen there: for that the sheet waits, as for the first.
-- The server hears as each is whole (tells).
--
-- A world that is only looked at does without what nobody misses there. It is drawn every DRAWN ticks, and what goes, glides on in every frame between
-- (Stage.between). Of effects that lie on each other there is one, as on a client that is half late (Load.least, LATE). No building has the corner that
-- says whose it is, which is for who plays. And a turret that is out of the view isn't kept awake to be heard (Horizon.EARSHOT). init.client sets these.
--
-- What it needs of the game it requires as late as it can: the game takes seconds to load, and the place's menu is already in use.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Views = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Views")) :: any

local Backdrop = {}
Backdrop.__index = Backdrop

Backdrop.MARK, Backdrop.LOOK, Backdrop.SEEN = "RodustryBackdrop", Views.LOOK, Views.SEEN
Backdrop.NEXT, Backdrop.CALL = Views.NEXT, Views.WHOLE

-- Over all of this client's ScreenGuis, which are far behind 0, and under the place's.
Backdrop.ORDER = -1
-- How many of the game's frames go by before the sheet goes: as the world comes, for its ground, its units and what is on its belts
-- come one after another, and as the camera went elsewhere in it.
Backdrop.COMES, Backdrop.SETTLES = 60, 8
-- For how many seconds after that it waits for a picture that isn't whole: the floor's sprites may have to be loaded, and without them it is black.
-- Then a battle on black is better than none.
Backdrop.PATIENCE = 20
-- Seconds that the sheet takes to come, and to go.
Backdrop.FADES = 0.35
-- And between two pictures that are both there: a quarter of a second for both ways at 60 frames a second.
Backdrop.DIPS = 0.11
-- After how many ticks a world that is dimmed is drawn again.
Backdrop.DIMMED = 15
-- And one that is seen: 15 times a second, where play has 30.
Backdrop.DRAWN = 4
-- What part of a late client's sparing it has at the least (Load).
Backdrop.LATE = 0.5

-- The settings that a menu's picture has: no sound, no shaking, and nothing that is there to help a player.
local SETTINGS: { [string]: any } = {
	sfxvol = 0,
	musicvol = 0,
	ambientvol = 0,
	screenshake = 0,
	indicators = false,
	playerindicators = false,
}

-- Stage's side of this.
type Stage = {
	prepare: (self: any, spot: Spot?) -> boolean,
	piece: (self: any) -> (),
	ready: (self: any, name: string) -> boolean,
	swap: (self: any) -> (),
	whole: (self: any) -> boolean,
}

type Spot = { name: string, x: number, y: number, width: number, height: number }

export type Backdrop = typeof(setmetatable(
	{} :: {
		player: Player,
		views: { any },
		sheet: Frame,
		-- Whether the world has its music: the place said when (Server.start's music).
		music: boolean,
		core: any,
		vars: any,
		groups: any,
		-- What is looked at now, as it was asked for, and for how many frames yet it isn't there.
		looks: string?,
		waits: number,
		-- Of which world that was.
		tiles: any,
		-- How clear the sheet is, from 0 to 1.
		clear: number,
		-- Whether nothing of the world is worked out now, and how many bullets there were as that began.
		resting: boolean,
		bullets: number,
		-- The host's: has the world drawn every so many ticks, or as ever for 0.
		dims: ((ticks: number) -> ())?,
		-- What makes the next picture, and whether the sheet is over one that is there.
		stage: Stage?,
		dipped: boolean,
		-- For how many seconds the sheet has waited for a picture to be whole (PATIENCE).
		late: number,
		-- Of which views the server knows that they are whole: the one that is looked at, and the next one.
		toldLook: string?,
		toldNext: string?,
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
		groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any,
		looks = nil :: string?,
		waits = 0,
		tiles = nil :: any,
		clear = 0,
		resting = false,
		bullets = 0,
		dims = nil :: any,
		stage = nil :: Stage?,
		dipped = false,
		late = 0,
		toldLook = nil :: string?,
		toldNext = nil :: string?,
	}, Backdrop)
end

function Backdrop.prepare(self: Backdrop)
	for name, value in SETTINGS do
		if name ~= "musicvol" or not self.music then
			self.core.settings:put(name, value)
		end
	end
end

-- Nothing that stands in the world is asked for its sound any more, as each belt is by itself. sound: the game's, which goes on with the music.
function Backdrop.quiet(_self: Backdrop, sound: any)
	sound.updateLoops = function() end
	sound.addAmbientSource = function() end
end

-- No building says whose it is by its corner. blocks: all there are, a Seq.
function Backdrop.plain(_self: Backdrop, blocks: any)
	for i = 0, blocks.size - 1 do
		blocks:get(i).drawTeamOverlay = false
	end
end

local function clears(self: Backdrop, clear: number)
	if self.clear ~= clear then
		self.clear = clear
		self.sheet.BackgroundTransparency = clear
	end
end

-- There is no picture any more, and there won't be.
function Backdrop.over(self: Backdrop)
	clears(self, 0)
end

-- How much of the world is seen, as the place has it.
local function seen(self: Backdrop): string
	local said = self.player:GetAttribute(Backdrop.SEEN)
	return if type(said) == "string" and table.find(Views.HOW, said) ~= nil then said else "all"
end

local function asks(self: Backdrop): string
	local said = self.player:GetAttribute(Backdrop.LOOK)
	return if type(said) == "string" then said else ""
end

-- Whether what is looked at is what the place asked for, and has been there for long enough.
local function there(self: Backdrop): boolean
	return self.vars.state:isGame()
		and self.looks == asks(self)
		and self.waits == 0
		and self.tiles == self.vars.world.tiles
end

function Backdrop.rests(self: Backdrop, whole: boolean): boolean
	local how = seen(self)
	local rests = how == "none" and there(self) and (self.resting or whole)
	if rests ~= self.resting then
		self.resting = rests
		-- The sheet has the menu's color, and the camera sees black then.
		self.clear = 1
		self.sheet.BackgroundTransparency = if rests then 0 else 1
		self.bullets = self.groups.bullet:size()
	end
	return rests
end

-- In each frame that rests: a bullet that the server told of stays nowhere, for nothing moves that would end it.
function Backdrop.clean(self: Backdrop)
	local bullets = self.groups.bullet
	while bullets:size() > self.bullets do
		local bullet = bullets:index(bullets:size() - 1)
		-- Not one that comes to its end, which has sparks and pieces.
		bullet.hit = true
		bullet:remove()
	end
end

-- What is to be made ready, if anything is.
local function comes(self: Backdrop): string?
	local said = self.player:GetAttribute(Backdrop.NEXT)
	return if type(said) == "string" and said ~= "" then said else nil
end

-- Where the camera is for a view, and how many pixels go to a unit then.
local function spotOf(self: Backdrop, name: string): (Spot, number)
	local world, tilesize = self.vars.world, self.vars.tilesize
	local view = Views.find(self.views, name)
		or self.views[1]
		or { x = world:width() / 2, y = world:height() / 2, width = world:width(), height = world:height() }
	local graphics = self.core.graphics
	local width, height = graphics:getWidth(), graphics:getHeight()
	local scale = math.min(width / (view.width * tilesize), height / (view.height * tilesize))
	local spot =
		{ name = name, x = view.x * tilesize, y = view.y * tilesize, width = width / scale, height = height / scale }
	return spot, scale
end

-- Has the camera where it is to look.
local function look(self: Backdrop)
	local renderer = self.vars.renderer
	local spot, scale = spotOf(self, self.looks or "")
	self.core.camera.position:set(spot.x, spot.y)
	-- As far as it takes, whatever a player's zoom may be, and at once.
	renderer.minZoom, renderer.maxZoom = 0, math.huge
	renderer.targetscale, renderer.camerascale = scale, scale
end

-- Tells the server once what is whole, for the place to hear.
local function tells(self: Backdrop, stage: Stage)
	local looks, next = self.looks, comes(self)
	local whole = there(self) and (self.resting or stage:whole())
	if self.toldLook ~= looks then
		self.toldLook = nil
	end
	if self.toldNext ~= next then
		self.toldNext = nil
	end
	local function tell(view: string, isNext: boolean)
		self.vars.net:send(
			{ call = Backdrop.CALL, intent = { type = Backdrop.CALL, view = view, next = isNext } },
			true
		)
	end
	if whole and looks ~= nil and self.toldLook == nil then
		self.toldLook = looks
		tell(looks, false)
	end
	if next ~= nil and self.toldNext == nil and (stage:ready(next) or (whole and looks == next)) then
		self.toldNext = next
		tell(next, true)
	end
end

-- Has the next picture made that the place asked for, if there is one that isn't seen already. Then the server hears of what is there.
local function readies(self: Backdrop)
	local stage, next = self.stage, comes(self)
	if stage == nil then
		return
	end
	stage:prepare(if next ~= nil and next ~= self.looks then (spotOf(self, next)) else nil)
	tells(self, stage)
end

-- In each frame that rests: goes on with that.
function Backdrop.goesOn(self: Backdrop)
	readies(self)
	if self.stage ~= nil then
		self.stage:piece()
	end
end

-- Turns to another place whose picture is made beside this one, or waits for that. False if it can't be made so.
local function turns(self: Backdrop, asked: string, step: number): boolean
	local stage = self.stage
	if stage == nil or self.waits > 0 or not stage:prepare((spotOf(self, asked))) then
		return false
	elseif not stage:ready(asked) then
		clears(self, math.min(self.clear + step, 1))
		return true
	end
	clears(self, math.max(self.clear - step, 0))
	if self.clear == 0 then
		stage:swap()
		self.looks, self.dipped = asked, true
	end
	return true
end

-- seconds: since the frame before.
function Backdrop.update(self: Backdrop, seconds: number)
	if not self.vars.state:isGame() then
		self.looks = nil
		clears(self, 0)
		return
	end
	local asked = asks(self)
	if self.tiles ~= self.vars.world.tiles then
		-- Another one came while nobody saw it.
		self.tiles, self.looks = self.vars.world.tiles, nil
		self.toldLook, self.toldNext, self.dipped = nil, nil, false
		clears(self, 0)
	end
	local step = seconds / Backdrop.FADES
	if self.looks == nil then
		self.looks, self.waits = asked, Backdrop.COMES
	elseif self.looks ~= asked then
		if not turns(self, asked, seconds / Backdrop.DIPS) then
			clears(self, math.max(self.clear - step, 0))
			if self.clear == 0 then
				self.looks, self.waits, self.dipped = asked, Backdrop.SETTLES, false
			end
		end
	elseif self.waits > 0 then
		self.waits, self.late = self.waits - 1, 0
	elseif
		self.clear == 0
		and not self.dipped
		and self.stage ~= nil
		and not self.stage:whole()
		and self.late < Backdrop.PATIENCE
	then
		self.late += seconds
	else
		clears(self, math.min(self.clear + if self.dipped then seconds / Backdrop.DIPS else step, 1))
	end
	look(self)
	if self.looks == asked then
		readies(self)
	end
	if self.dims ~= nil then
		self.dims(if seen(self) == "dimmed" and there(self) then Backdrop.DIMMED else 0)
	end
end

return Backdrop
