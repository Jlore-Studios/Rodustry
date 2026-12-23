--!strict
-- Rodustry: original file (GPL-3.0).
-- PausedDialog against upstream's: the "paused" case of tools/extract/VectorsArcSaveDialogs.java.
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local savedialogs = require("../../../savedialogs")
local CheckBox = require("../../../../src/core/arc/scene/ui/CheckBox")
local Icon = require("../../../../src/core/gen/Icon") :: any
local JsonIO = require("../../../../src/core/io/JsonIO")
local PausedDialog = require("../../../../src/core/ui/dialogs/PausedDialog")
local Planets = require("../../../../src/core/content/Planets") :: any
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Vars = require("../../../../src/core/Vars") :: any

local case = savedialogs.case
local tell = dialogs.tell

-- Plays the case. first runs before it, in its scene.
local function play(first: (() -> ())?)
	savedialogs.content()
	local preset = SectorPresets.groundZero
	local description = preset.description

	local ok, thrown = pcall(savedialogs.play, "paused", function()
		savedialogs.slot(1, 1000, 65000, nil, 3, "{}"):setName("abc")
		savedialogs.slot(2, 1000, 65000, nil, 8, "{}"):setName("cab")
		preset.description = "abc cab"
		if first ~= nil then
			first()
		end
		dialogs.all = { PausedDialog.new() }
	end, {
		sector = function(v: number)
			Vars.state.rules.sector = if v < 0
				then nil
				elseif v > 0 then preset.sector
				else Planets.serpulo.sectors:get(3)
		end,
		allowed = function(v: number)
			Vars.state.rules.allowEditRules = v > 0
		end,
		rules = function()
			tell(`{Vars.state.rules.winWave} {JsonIO.write(Vars.state.rules)}`)
		end,
		quits = function(v: number)
			dialogs.all[1]:runExitSave(v > 0)
		end,
		testing = function(v: number)
			Vars.state.playtestingMap = if v > 0 then Vars.maps:all():first() else nil
		end,
		confirm = function(v: number)
			Vars.confirmExit = v > 0
		end,
		unsaved = function(v: number)
			Vars.disableSave = v > 0
		end,
		autosave = function(v: number)
			case.saves:getSaveSlots():get(0):setAutosave(v > 0)
		end,
		check = function(v: number)
			dialogs.nth(CheckBox, v):fireClick()
		end,
	})
	preset.description = description
	if not ok then
		error(thrown, 0)
	end
end

-- The button for hosting a game in a new menu.
local function hosting(): any
	local dialog: any = PausedDialog.new()
	dialog:rebuild()
	for _, child in dialog.cont:getChildren() do
		for _, inner in child:getChildren() do
			if inner.getDrawable ~= nil and inner:getDrawable() == Icon.host then
				-- It asks whether it is disabled as it updates.
				child:act(0)
				return child
			end
		end
	end
	error("no button for hosting")
end

return keep({}, {
	["the menu of a game, a campaign's and the editor's, on a computer, on Steam and on a phone, and how it's left"] = function()
		play()
	end,

	["where no game can be hosted, its button is disabled, on a computer and on a phone"] = function()
		play(function()
			local was = Vars.mobile
			for _, mobile in { false, true } do
				Vars.mobile = mobile
				for _, can in { true, false } do
					function Vars.net.canHost(_self: any): boolean
						return can
					end
					assert.equal(hosting():isDisabled(), not can, `mobile {mobile}, can host {can}`)
				end
			end
			Vars.mobile = was
			function Vars.net.canHost(_self: any): boolean
				return true
			end
		end)
	end,
})
