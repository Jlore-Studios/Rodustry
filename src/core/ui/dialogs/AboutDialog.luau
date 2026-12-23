--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/AboutDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The game's links, and who made it.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Icon = require("../../gen/Icon")
local Links = require("../Links")
local Num = require("../../java/Num")
local ObjectSet = require("../../arc/struct/ObjectSet")
local Pal = require("../../graphics/Pal")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Seq = require("../../arc/struct/Seq")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local bannedItems = ObjectSet.with("google-play", "itch.io", "dev-builds", "f-droid")

local AboutDialog: any = setmetatable({}, BaseDialog)
AboutDialog.__index = AboutDialog
AboutDialog.__newindex = (BaseDialog :: any).__newindex

export type AboutDialog = any

-- text.split("\n"), which leaves out the empty texts at the end, unless there's only one.
local function lines(text: string): { string }
	local split = string.split(text, "\n")
	while #split > 1 and split[#split] == "" do
		table.remove(split)
	end
	return split
end

function AboutDialog.construct(self: any)
	BaseDialog.construct(self, "@about.button")
	self.contributors = Seq.new()

	local function setup()
		self:setup()
	end

	self:shown(function()
		self.contributors = Seq.with(table.unpack(lines(Core.files:internal("contributors"):readString("UTF-8"))))
		Core.app:post(setup)
	end)

	self:shown(setup)
	self:onResize(setup)
end

function AboutDialog.new(): AboutDialog
	local self = setmetatable({}, AboutDialog)
	AboutDialog.construct(self)
	return self
end

function AboutDialog.setup(self: AboutDialog)
	self.cont:clear()
	self.buttons:clear()

	local h = if Core.graphics:isPortrait() then 90 else 80
	local w = if Core.graphics:isPortrait() then 400 else 600

	local inside = Table.new()
	local pane = ScrollPane.new(inside)

	for _, link in Links.getLinks() do
		if (Vars.ios or Vars.steam) and bannedItems:contains(link.name) then
			continue
		end

		local entry = Table.new(Styles.grayPanel)
		entry:margin(0)
		entry
			:tableCons(function(img: any)
				img:image():height(h - 5):width(40):color(link.color)
				img:row()
				img:image():height(5):width(40):color(link.color:cpy():mul(f32(0.6), f32(0.6), f32(0.8), 1))
			end)
			:expandY()

		entry
			:tableCons(function(i: any)
				i:background(Styles.grayPanel)
				i:image(link.icon)
			end)
			:size(h - 5, h)

		entry
			:tableCons(function(inset: any)
				inset:add("[accent]" .. link.title):growX():left()
				inset:row()
				inset:labelWrapString(link.description):width(w - 100 - h):color(Color.lightGray):growX()
			end)
			:padLeft(8)

		entry
			:button(Icon.link, Styles.clearNonei, function()
				if link.name == "wiki" then
					Events.fire(EventType.Trigger.openWiki)
				end

				if not Core.app:openURI(link.link) then
					Vars.ui:showErrorMessage("@linkfail")
					Core.app:setClipboardText(link.link)
				end
			end)
			:size(h - 5, h)

		inside:add(entry):size(w, h):padTop(5):row()
	end

	self:shown(function()
		Time.run(1, function()
			Core.scene:setScrollFocus(pane)
		end)
	end)

	self.cont:add(pane):growX()

	self:addCloseButton()

	self.buttons
		:button("@credits", function()
			self:showCredits()
		end)
		:size(200, 64)
end

function AboutDialog.showCredits(self: AboutDialog)
	local dialog = BaseDialog.new("@credits")
	dialog:addCloseButton()
	dialog.cont:add("@credits.text"):fillX():wrap():get():setAlignment(Align.center)
	dialog.cont:row()
	if not self.contributors:isEmpty() then
		dialog.cont:image():color(Pal.accent):fillX():height(3):pad(3)
		dialog.cont:row()
		dialog.cont:add("@contributors")
		dialog.cont:row()
		local names = Table.new()
		names:left()
		for i, c in self.contributors do
			names:add("[lightgray]" .. c):left():pad(3):padLeft(6):padRight(6)
			if (i + 1) % 3 == 0 then
				names:row()
			end
		end
		dialog.cont:pane(names)
	end
	dialog:show()
end

Class.define(AboutDialog, {
	name = "mindustry.ui.dialogs.AboutDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(AboutDialog) :: any
