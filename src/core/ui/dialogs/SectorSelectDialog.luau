--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/SectorSelectDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(planet, cons) is showPlanet.

-- Picks a sector that has a preset, by its name. Internal use only!
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Icon = require("../../gen/Icon")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Planets = require("../../content/Planets")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Vars = require("../../Vars")

local SectorSelectDialog: any = setmetatable({}, BaseDialog)
SectorSelectDialog.__index = SectorSelectDialog
SectorSelectDialog.__newindex = (BaseDialog :: any).__newindex

export type SectorSelectDialog = any

function SectorSelectDialog.construct(self: any)
	BaseDialog.construct(self, "@database-category.sector")
	self.sectors = Table.new()
	self.planet = (Planets :: any).serpulo
	self.cons = function(_s: any) end
	self.search = nil

	self.cont:top()
	self.cont:tableCons(function(s: any)
		s:image(Icon.zoom)
		self.search = s:field("", function(_ignored: string)
			self:rebuild()
		end)
			:width(300)
			:get()
		self.search:keyDown(KeyCode.enter, function()
			local text = JavaString.toLowerCase(self.search:getText())
			local found = Vars.content:sectors():find(function(sec: any): boolean
				return self:matches(sec, text)
			end)
			if found ~= nil then
				self.cons(found)
				self:hide()
			end
		end)
	end)
	self.cont:row()

	self.cont:pane(self.sectors):grow():top()
	self.sectors:top()

	self:addCloseButton()

	self:shown(function()
		self.search:clearText()
		self.search:requestKeyboard()
		Core.app:post(function()
			self.search:requestKeyboard()
		end)
		self:rebuild()
	end)
end

function SectorSelectDialog.new(): SectorSelectDialog
	local self = setmetatable({}, SectorSelectDialog)
	SectorSelectDialog.construct(self)
	return self
end

function SectorSelectDialog.showPlanet(self: SectorSelectDialog, planet: any, cons: (any) -> ())
	self.planet = planet
	self.cons = cons

	self:show()
end

-- Package-private.
function SectorSelectDialog.rebuild(self: SectorSelectDialog)
	self.sectors:clear()

	local text = JavaString.toLowerCase(self.search:getText())

	for _, sector in Vars.content:sectors() do
		if self:matches(sector, text) then
			self.sectors
				:button(sector.localizedName, TextureRegionDrawable.new(sector.uiIcon), Styles.grayt, 32, function()
					self.cons(sector)
					self:hide()
				end)
				:size(400, 50)
				:margin(4)
				:pad(3)
			self.sectors:row()
		end
	end
end

-- Package-private.
function SectorSelectDialog.matches(self: SectorSelectDialog, sector: any, text: string): boolean
	return sector.planet == self.planet
		and sector.requireUnlock
		and (
			text == ""
			or string.find(JavaString.toLowerCase(sector.name), text, 1, true) ~= nil
			or string.find(JavaString.toLowerCase(sector.localizedName), text, 1, true) ~= nil
		)
end

Class.define(SectorSelectDialog, {
	name = "mindustry.ui.dialogs.SectorSelectDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(SectorSelectDialog) :: any
