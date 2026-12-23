--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/MapPlayDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(Map) is showMap.

-- Asks how to play a map: in which mode, and by which rules.
--
-- Java's show(Map) and show(Map, boolean) are showMap(map, playtesting?), since Dialog's show takes a Scene.
local BaseDialog = require("./BaseDialog")
local BorderImage = require("../BorderImage")
local Class = require("../../java/Class")
local Core = require("../../arc/Core") :: any
local CustomRulesDialog = require("./CustomRulesDialog")
local Gamemode = require("../../game/Gamemode")
local Icon = require("../../gen/Icon")
local Scaling = require("../../arc/util/Scaling")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars") :: any

local MapPlayDialog: any = setmetatable({}, BaseDialog)
MapPlayDialog.__index = MapPlayDialog
MapPlayDialog.__newindex = (BaseDialog :: any).__newindex

export type MapPlayDialog = any

function MapPlayDialog.construct(self: any)
	BaseDialog.construct(self, "")
	-- Runs as the player starts a map, if there is one.
	self.playListener = nil
	self.dialog = CustomRulesDialog.new(true)
	self.rules = nil
	self.selectedGamemode = Gamemode.survival
	self.lastMap = nil

	self:setFillParent(false)

	self:onResize(function()
		if self.lastMap ~= nil then
			local rules = self.rules
			self:showMap(self.lastMap)
			self.rules = rules
		end
	end)
end

function MapPlayDialog.new(): MapPlayDialog
	local self = setmetatable({}, MapPlayDialog)
	MapPlayDialog.construct(self)
	return self
end

local function displayGameModeHelp()
	local d: any = BaseDialog.new(Core.bundle:get("mode.help.title"))
	d:setFillParent(false)
	local help: any = Table.new()
	help:defaults():pad(1)
	local pane: any = ScrollPane.new(help)
	pane:setFadeScrollBars(false)
	help:row()
	for _, mode in Gamemode.all do
		if mode.hidden then
			continue
		end
		help:labelWrapString(`[accent]{mode:toString()}:[] [lightgray]{mode:description()}`):width(400)
		help:row()
	end

	d.cont:add(pane)
	d.buttons
		:button("@ok", function()
			d:hide()
		end)
		:size(110, 50)
		:pad(10)
	d:show()
end

function MapPlayDialog.showMap(self: MapPlayDialog, map: any, playtest: boolean?)
	local playtesting = playtest == true
	self.lastMap = map
	self.title:setText(map:name())
	self.cont:clearChildren()

	-- reset to any valid mode after switching to attack (one must exist)
	if not self.selectedGamemode:valid(map) then
		self.selectedGamemode = Gamemode.survival
		for _, m in Gamemode.all do
			if m:valid(map) then
				self.selectedGamemode = m
				break
			end
		end
	end

	self.rules = map:applyRules(self.selectedGamemode)

	local selmode: any = Table.new()
	selmode:add("@level.mode"):colspan(2)
	selmode:row()

	selmode:table(Tex.button, function(modes: any)
		local i = 0
		for _, mode in Gamemode.all do
			if mode.hidden then
				continue
			end

			modes
				:button(mode:toString(), Styles.flatToggleMenut, function()
					self.selectedGamemode = mode
					self.rules = map:applyRules(mode)
				end)
				:update(function(b: any)
					b:setChecked(self.selectedGamemode == mode)
				end)
				:size(140, if Vars.mobile then 44 else 54)
				:disabled(not mode:valid(map))
			if i % 2 == 1 then
				modes:row()
			end
			i += 1
		end
	end)

	selmode:button("?", displayGameModeHelp):width(50):fillY():padLeft(18)

	local cont = self.cont
	cont:add(selmode)
	cont:row()
	cont:button("@customize", Icon.settings, function()
		self.dialog:showRules(self.rules, function(): any
			self.rules = map:applyRules(self.selectedGamemode)
			return self.rules
		end)
	end)
		:height(50)
		:width(230)
	cont:row()
	cont:add(BorderImage.new(map:safeTexture(), 3))
		:size(if Vars.mobile and not Core.graphics:isPortrait() then 150 else 250)
		:get()
		:setScaling(Scaling.fit)
	-- only maps with survival are valid for high scores
	if Gamemode.survival:valid(map) then
		cont:row()
		cont:label(function(): string
			return Core.bundle:format("level.highscore", { map:getHighScore() })
		end):pad(3)
	end

	self.buttons:clearChildren()
	self:addCloseButton()

	self.buttons
		:button("@play", Icon.play, function()
			if self.playListener ~= nil then
				self.playListener()
			end
			Vars.control:playMap(map, self.rules, playtesting)
			self:hide()
			Vars.ui.custom:hide()
		end)
		:size(210, 64)

	self:show()
end

Class.define(MapPlayDialog, {
	name = "mindustry.ui.dialogs.MapPlayDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapPlayDialog) :: any
