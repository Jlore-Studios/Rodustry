--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapInfoDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A map's name, description and author, and buttons for the dialogs of what else it has.
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Class = require("../java/Class")
local CustomRulesDialog: any = require("../ui/dialogs/CustomRulesDialog")
local GenerateFilter = require("../maps/filters/GenerateFilter")
local Icon = require("../gen/Icon")
local JsonIO = require("../io/JsonIO")
local MapAssetsDialog: any = require("./data/MapAssetsDialog")
local MapGenerateDialog: any = require("./MapGenerateDialog")
local MapLocales: any = require("../type/MapLocales")
local MapLocalesDialog: any = require("./MapLocalesDialog")
local MapObjectivesDialog: any = require("./MapObjectivesDialog")
local MapProcessorsDialog: any = require("./MapProcessorsDialog")
local Rules = require("../game/Rules")
local Styles = require("../ui/Styles")
local Tex = require("../gen/Tex")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars") :: any
local WaveInfoDialog: any = require("./WaveInfoDialog")

local MapInfoDialog: any = setmetatable({}, BaseDialog)
MapInfoDialog.__index = MapInfoDialog
MapInfoDialog.__newindex = BaseDialog.__newindex

export type MapInfoDialog = any

local function setup(self: any)
	self.cont:clear()

	local tags = Vars.editor.tags

	self.cont
		:paneCons(function(t)
			t:add("@editor.mapname"):padRight(8):left()
			t:defaults():padTop(15)

			local name = t:field(tags:get("name", ""), function(text)
				tags:put("name", text)
			end)
				:size(400, 55)
				:maxTextLength(50)
				:get()
			name:setMessageText("@unknown")

			t:row()
			t:add("@editor.description"):padRight(8):left()

			local description = t:area(tags:get("description", ""), Styles.areaField, function(text)
				tags:put("description", text)
			end)
				:size(400, 140)
				:maxTextLength(1000)
				:get()

			t:row()
			t:add("@editor.author"):padRight(8):left()

			local author = t:field(tags:get("author", ""), function(text)
				tags:put("author", text)
			end)
				:size(400, 55)
				:maxTextLength(50)
				:get()
			author:setMessageText("@unknown")

			t:row()

			t:table(Tex.button, function(r: any)
				r:defaults():width(230):height(60)

				local style = Styles.flatt

				r:button("@editor.rules", Icon.list, style, function()
					self.ruleInfo:showRules(Vars.state.rules, function()
						Vars.state.rules = Rules.new()
						return Vars.state.rules
					end)
					self:hide()
				end):marginLeft(10)

				r:button("@editor.waves", Icon.units, style, function()
					self.waveInfo:show()
					self:hide()
				end):marginLeft(10)

				r:row()

				r:button("@editor.objectives", Icon.info, style, function()
					local all = Vars.state.rules.objectives.all
					self.objectives:showObjectives(all, function(out)
						all:set(out)
					end)
					self:hide()
				end):marginLeft(10)

				r:button("@editor.generation", Icon.terrain, style, function()
					--randomize so they're not all the same seed
					local res = Vars.maps:readFilters(Vars.editor.tags:get("genfilters", ""))
					res:each(GenerateFilter.randomize)

					self.generate:show(res, function(filters)
						--reset seed to 0 so it is not written
						filters:each(function(f)
							f.seed = 0
						end)
						Vars.editor.tags:put("genfilters", JsonIO.write(filters))
					end)
					self:hide()
				end):marginLeft(10)

				r:row()

				r:button("@editor.locales", Icon.fileText, style, function()
					local ok, thrown: any = (pcall :: any)(function()
						local res = JsonIO.read(MapLocales, Vars.editor.tags:get("locales", "{}"))
						self.locales:showLocales(res)
					end)
					if not ok then
						local e = Throwable.of(thrown)
						self.locales:showLocales(MapLocales.new())
						Vars.ui:showException(e)
					end
					self:hide()
				end):marginLeft(10)

				r:button("@editor.worldprocessors", Icon.logic, style, function()
					self:hide()
					self.processors:show()
				end):marginLeft(10)

				r:row()

				r:button("@asset.title", Icon.fileCode, style, function()
					self:hide()
					self.patches:show()
				end)
					:marginLeft(10)
					:colspan(2)
					:width(460)
					:row()
			end)
				:colspan(2)
				:center()

			name:change()
			description:change()
			author:change()

			t:margin(16)
		end)
		:growX()
		:scrollX(false)
end

function MapInfoDialog.construct(self: any)
	BaseDialog.construct(self, "@editor.mapinfo")
	self.waveInfo = WaveInfoDialog.new()
	self.generate = MapGenerateDialog.new(false)
	self.ruleInfo = CustomRulesDialog.new()
	self.objectives = MapObjectivesDialog.new()
	self.locales = MapLocalesDialog.new()
	self.processors = MapProcessorsDialog.new()
	self.patches = MapAssetsDialog.new()

	self:addCloseButton()

	self:shown(function()
		setup(self)
	end)
end

function MapInfoDialog.new(): MapInfoDialog
	local self = setmetatable({}, MapInfoDialog) :: any
	MapInfoDialog.construct(self)
	return self
end

Class.define(MapInfoDialog, {
	name = "mindustry.editor.MapInfoDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapInfoDialog) :: any
