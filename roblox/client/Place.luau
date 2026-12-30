--!strict
-- Rodustry: original file (GPL-3.0).
-- What the place says of the way into its server's world and out of it (Server.start's straight, menu, paused and onLeave,
-- which come by Remotes.said). Without any of it, all is as upstream has it: the main menu, and it again after a game.
--
--   local place = Place.new(said, provider)     provider: host/HostNet
--   place:ahead()         once the content and the player are there: asks for the world, if the place wants a player in it at once
--   place:prepare()       once the interface is there, before its first resize, which makes the menus
--   place:start()         once the game is up: into the world at once, if the place wants that
--   place:update()        each frame
--
-- Someone is out of the world once nothing connects them to it, and they have read why, if they were told. The main menu is
-- there then, or if the place hears of those who leave, the server is told, and the screen waits for the place to send
-- them elsewhere. If it doesn't, a button brings them back.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Entries = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Entries")) :: any
local HostNet = require("./host/HostNet")
local Notices = require("./Notices")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local Dialog = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local JavaString = require(core:WaitForChild("java"):WaitForChild("JavaString")) :: any
local MenuFragment = require(core:WaitForChild("ui"):WaitForChild("fragments"):WaitForChild("MenuFragment")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Time = require(arc:WaitForChild("util"):WaitForChild("Time")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Place = {}
Place.__index = Place

-- How long the place has to send a player elsewhere before they may come back, in ticks.
Place.PATIENCE = 15 * 60

export type Said = { straight: boolean, leaves: boolean, menu: { string }?, paused: { any }?, source: string? }

export type Place = typeof(setmetatable(
	{} :: {
		said: Said,
		provider: HostNet.HostNet,
		-- Whether the main menu isn't to be seen.
		hidden: boolean,
		-- Whether they went into the server's world, and what comes after it is still to be seen to.
		entered: boolean,
		-- Since when they wait to be sent elsewhere, in Time's ticks.
		leaving: number?,
	},
	Place
))

function Place.new(said: Said, provider: HostNet.HostNet): Place
	local self = setmetatable({
		said = said,
		provider = provider,
		hidden = said.straight,
		entered = false,
		leaving = nil :: number?,
	}, Place)
	if said.straight then
		MenuFragment.black = function(): boolean
			return self.hidden
		end
	end
	return self
end

local function setOf(names: { string }): { [string]: boolean }
	local out = {}
	for _, name in names do
		out[name] = true
	end
	return out
end

function Place.prepare(self: Place)
	local ui, said = Vars.ui, self.said
	if said.menu ~= nil then
		ui.menufrag.entries, ui.menufrag.desktopButtons = setOf(said.menu), nil
	end
	if said.paused ~= nil then
		local names = {}
		for _, entry in said.paused do
			if type(entry) == "string" then
				table.insert(names, entry)
			end
		end
		ui.paused.entries, ui.paused.own = setOf(names), Entries.own(said.paused)
		function ui.paused.pressed(id: string)
			self.provider:pressed(id)
		end
	end
	ui.paused.ways = true
	-- The license wants that everyone can read whose work this is, so it is where they do come by, whatever the place has in
	-- its menus.
	ui.paused.credits = said.straight or (said.menu ~= nil and table.find(said.menu, "about") == nil)
	Notices.about(ui.about, said.source)
	if said.leaves then
		-- The menu's Quit.
		function Core.app.exit(_app: any)
			self:leave()
		end
	end
	if said.leaves or said.straight then
		-- All of the menu but its background, which is the first.
		local menu = ui.menuGroup:getChildren():first():getChildren()
		for i = 1, menu.size - 1 do
			menu:get(i):visible(function(): boolean
				return not self.hidden
			end)
		end
	end
end

local function enter(self: Place)
	self.hidden, self.entered, self.leaving = true, true, nil
	Vars.ui.join:connect(HostNet.ADDRESS, Vars.port)
end

-- The content and the player are there. Who goes straight into the world asks for it now, and has a part of the wait behind them once the rest
-- of the game is there too.
function Place.ahead(self: Place)
	-- JoinDialog lets nobody without a name in.
	if self.said.straight and JavaString.trim(Vars.player.name) ~= "" then
		self.provider:ahead()
	end
end

function Place.start(self: Place)
	if self.said.straight then
		enter(self)
	end
end

-- Tells the server that the player is done here, and waits to be sent elsewhere.
function Place.leave(self: Place)
	self.hidden, self.leaving = true, Time.globalTime
	Vars.ui.loadfrag:show(Notices.LEAVING)
	self.provider:quit()
end

-- Whether a dialog is open, as the one that says why the server let them out.
local function reads(): boolean
	local all = Core.scene.root:getChildren()
	for i = 0, all.size - 1 do
		if Obj.instanceOf(all:get(i), Dialog) then
			return true
		end
	end
	return false
end

function Place.update(self: Place)
	local loadfrag = Vars.ui.loadfrag
	if self.leaving ~= nil then
		if Time.globalTime - self.leaving >= Place.PATIENCE then
			self.leaving = nil
			loadfrag:setButton(function()
				loadfrag:hide()
				if self.said.straight then
					enter(self)
				else
					self.hidden = false
				end
			end)
		end
	elseif Vars.net:client() then
		self.entered = true
	elseif self.entered and Vars.state:isMenu() and not loadfrag:shown() and not reads() then
		self.entered = false
		if self.said.leaves then
			self:leave()
		else
			self.hidden = false
		end
	end
end

return Place
