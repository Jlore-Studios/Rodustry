--!strict
-- Rodustry: original file (GPL-3.0).
-- DatabaseDialog against upstream's: the "database" case of tools/extract/VectorsSystemsDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local logicdialogs = require("../../../logicdialogs")
local screens = require("../../../screens")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local Core = require("../../../../src/core/arc/Core") :: any
local DatabaseDialog = require("../../../../src/core/ui/dialogs/DatabaseDialog")
local Image = require("../../../../src/core/arc/scene/ui/Image")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local Items = require("../../../../src/core/content/Items") :: any
local Liquids = require("../../../../src/core/content/Liquids") :: any
local Obj = require("../../../../src/core/java/Obj")
local Planets = require("../../../../src/core/content/Planets") :: any
local Rules = require("../../../../src/core/game/Rules")
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Stack = require("../../../../src/core/arc/scene/ui/layout/Stack")
local TextureRegionDrawable = require("../../../../src/core/arc/scene/style/TextureRegionDrawable")
local Time = require("../../../../src/core/arc/util/Time")
local UnitTypes = require("../../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../../src/core/Vars") :: any

local TEXTS = { "", "ce", "E", "xx", "Ea", "de" }

-- The picture of an item with a letter of its own, or a block without.
local function picture(v: number): any
	local some = if v == 0 then Liquids.water else Blocks.duo
	for i = 0, screens.count() - 1 do
		local e = screens.element(i)
		if Obj.instanceOf(e, Image) and Obj.instanceOf(e.parent, Stack) then
			local drawable = e:getDrawable()
			if Obj.instanceOf(drawable, TextureRegionDrawable) and drawable:getRegion() == some.uiIcon then
				return e
			end
		end
	end
	error(some.name)
end

return keep({ Core, Vars, Time }, {
	["it sorts, filters and shows the contents as upstream does"] = function()
		logicdialogs.content()
		local tabs = Items.copper.databaseTabs
		logicdialogs.play("database", function()
			-- enough tabs for a second row, some of them no planets, and none with a planet's id: Java orders those by a set's
			for i = 8, 16 do
				tabs:add(Vars.content:items():get(i))
			end
			tabs:add(Planets.tantros)
			Blocks.berylliumWall.hideDatabase = true
			-- in the menu neither shows, nor counts for the order
			logicdialogs.patched[Blocks.duo] = true
			Vars.state.rules.bannedBlocks:add(Blocks.duo)
			for _, b in Vars.content:blocks() do
				if b.id % 38 == 0 then
					Vars.state.rules.bannedBlocks:add(b)
				end
			end
			Blocks.coalCentrifuge.allDatabaseTabs = true
			Blocks.duo.localizedName = "abE"
			dialogs.all = { DatabaseDialog.new(), Vars.ui.content }
		end, {
			type = function(v)
				dialogs.type(0, TEXTS[v + 1])
			end,
			rules = function(v)
				local rules: any = Rules.new()
				Vars.state.rules = rules
				if v == 1 then
					rules.planet = Planets.serpulo
					rules.bannedBlocks:add(Blocks.duo)
					rules.bannedUnits:add(UnitTypes.dagger)
					logicdialogs.patched[Blocks.duo] = true
					logicdialogs.patched[Items.copper] = true
				elseif v == 2 then
					rules.sector = SectorPresets.groundZero.sector
				elseif v == 3 then
					rules.sector = Planets.erekir.sectors:first()
				elseif v == 4 then
					rules.planet = Planets.gier
				end
			end,
			find = function(v)
				picture(v):fireClick()
			end,
			onto = function(v)
				screens.pointer(picture(v), InputEvent.InputEventType.enter)
			end,
			off = function(v)
				screens.pointer(picture(v), InputEvent.InputEventType.exit)
			end,
			whole = function()
				logicdialogs.few = false
			end,
			list = function()
				local dialog = DatabaseDialog.new()
				dialogs.all[1] = dialog
				dialog:checkTabList()
				dialog:sortContents()
				for _, tab in dialog.allTabs do
					dialogs.tell(tab.name)
				end
				for _, cat in dialog.sortedContents:entries() do
					for _, tag in cat.value:entries() do
						dialogs.tell(`{cat.key}/{tag.key}: ` .. tag.value:toString(",", function(u: any): string
							return `{u.name}=`
								.. u.databaseTabs:toSeq():sort():toString("+", function(t: any): string
									return t.name
								end)
								.. (if u.allDatabaseTabs then "*" else "")
								.. (if u.hideDatabase then "-" else "")
								.. (if u:isHidden() then "!" else "")
						end))
					end
				end
			end,
		})
	end,
})
