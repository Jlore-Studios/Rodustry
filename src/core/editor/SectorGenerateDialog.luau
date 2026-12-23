--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/SectorGenerateDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Asks which sector's map to generate in the editor.
local Align = require("../arc/util/Align")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Class = require("../java/Class")
local Icon = require("../gen/Icon")
local Pal = require("../graphics/Pal")
local Planets: any = require("../content/Planets")
local Strings = require("../arc/util/Strings")
local Styles = require("../ui/Styles")
local Tex = require("../gen/Tex")
local Vars = require("../Vars")
local WorldParams = require("../world/WorldParams")

local SectorGenerateDialog: any = setmetatable({}, BaseDialog)
SectorGenerateDialog.__index = SectorGenerateDialog
SectorGenerateDialog.__newindex = BaseDialog.__newindex

export type SectorGenerateDialog = any

function SectorGenerateDialog.construct(self: any)
	BaseDialog.construct(self, "@editor.sectorgenerate")
	self.planet = Planets.erekir
	self.sector, self.seed = 0, 0
	self:setup()
end

function SectorGenerateDialog.new(): SectorGenerateDialog
	local self = setmetatable({}, SectorGenerateDialog)
	SectorGenerateDialog.construct(self)
	return self
end

function SectorGenerateDialog.setup(self: SectorGenerateDialog)
	local cont, buttons = self.cont, self.buttons
	cont:clear()
	buttons:clear()

	self:addCloseButton()

	cont:defaults():left()

	cont:add("@editor.planet"):padRight(10)

	cont:button(self.planet.localizedName, function()
		local dialog = BaseDialog.new("")
		dialog.cont:paneCons(function(p)
			p:background(Tex.button):margin(10)
			local i = 0

			for _, plan in Vars.content:planets() do
				if plan.generator == nil or plan.sectors.size == 0 or not plan.accessible then
					continue
				end

				p:button(plan.localizedName, Styles.flatTogglet, function()
					self.planet = plan
					self.sector = math.min(self.sector, self.planet.sectors.size - 1)
					self.seed = 0
					dialog:hide()
				end)
					:size(110, 45)
					:checked(self.planet == plan)

				i += 1
				if i % 4 == 0 then
					p:row()
				end
			end
		end)
		dialog:setFillParent(false)
		dialog:addCloseButton()
		dialog:show()
	end)
		:size(200, 40)
		:get()
		:getLabel()
		:setTextProv(function(): string
			return self.planet.localizedName
		end)

	cont:row()

	cont:add("@editor.sector"):padRight(10)

	cont:field(tostring(self.sector), function(text)
		self.sector = Strings.parseInt(text)
	end)
		:width(200)
		:valid(function(text: string): boolean
			return self.planet.sectors.size > Strings.parseInt(text, 99999) and Strings.parseInt(text, 9999) >= 0
		end)

	cont:row()

	cont:add("@editor.seed"):padRight(10)

	cont:field(tostring(self.seed), function(text)
		self.seed = Strings.parseInt(text)
	end)
		:width(200)
		:valid(Strings.canParseInt)

	cont:row()

	cont:label(function(): string
		local size = self.planet.sectors:get(self.sector):getSize()
		return `[ {size}x{size} ]`
	end)
		:color(Pal.accent)
		:center()
		:labelAlign(Align.center)
		:padTop(5)
		:colspan(2)

	buttons:button("@editor.apply", Icon.ok, function()
		Vars.ui:loadAnd(function()
			self:apply()
			self:hide()
		end)
	end)
end

function SectorGenerateDialog.apply(self: SectorGenerateDialog)
	Vars.ui:loadAnd(function()
		local editor = Vars.editor
		editor:clearOp()
		editor:load(function()
			local sectorobj = self.planet.sectors:get(self.sector)

			-- remove presets during generation: massive hack, but it works
			local preset = sectorobj.preset
			sectorobj.preset = nil

			-- TODO: is this a good idea? all rules and map state are cleared, but it fixes inconsistent gen
			Vars.logic:reset()
			local params: any = WorldParams.new()
			params.seedOffset = self.seed
			params.saveInfo = false
			Vars.world:loadSector(sectorobj, params)

			sectorobj.preset = preset

			editor:updateRenderer()
			Vars.state.rules.sector = nil
			-- clear extra filters
			editor.tags:put("genfilters", "{}")
		end)
	end)
end

Class.define(SectorGenerateDialog, {
	name = "mindustry.editor.SectorGenerateDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(SectorGenerateDialog) :: any
