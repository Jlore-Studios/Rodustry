--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/ContentInfoDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(UnlockableContent) is one method with Dialog's show.

-- What the database says of one content: its description, its stats and its details.
--
-- The translation:
-- - show(content) tells itself apart from Dialog's show(), show(stage) and show(stage, action) by the content's class.
-- - An anonymous class's superclass, whose page the wiki has, is what Class.of gives for its table here.
local Actions = require("../../arc/scene/actions/Actions")
local BaseDialog = require("./BaseDialog")
local Binding = require("../../input/Binding")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Content = require("../../ctype/Content")
local Core = require("../../arc/Core")
local Icon = require("../../gen/Icon")
local Iconc = require("../../gen/Iconc")
local Pal = require("../../graphics/Pal")
local Scaling = require("../../arc/util/Scaling")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local UI = require("../../core/UI")
local Vars = require("../../Vars")

local ContentInfoDialog: any = setmetatable({}, BaseDialog)
ContentInfoDialog.__index = ContentInfoDialog
ContentInfoDialog.__newindex = (BaseDialog :: any).__newindex

export type ContentInfoDialog = any

function ContentInfoDialog.construct(self: any)
	BaseDialog.construct(self, "@info.title")

	self:addCloseButton()

	self:keyDown(function(key: any)
		if key == Binding.blockInfo.value.key then
			Core.app:post(function()
				self:hide()
			end)
		end
	end)
end

function ContentInfoDialog.new(): ContentInfoDialog
	local self = setmetatable({}, ContentInfoDialog)
	ContentInfoDialog.construct(self)
	return self
end

local function showContent(self: ContentInfoDialog, content: any)
	local settings = Core.settings
	self.cont:clear()

	local t = Table.new()
	t:margin(10)

	--compute stats every time
	local stats = content:computeStats()
	local statMap = stats:toMap()

	t:tableCons(function(title1: any)
		title1:image(content.uiIcon):size(Vars.iconXLarge):scaling(Scaling.fit)
		title1
			:add(
				`[accent]{content.localizedName}`
					.. (if settings:getBool("console") then `\n[gray]{content.name}` else "")
			)
			:padLeft(5)
	end)

	t:row()

	if Vars.state:isGame() and Vars.state.data:isPatched(content) then
		t:tableCons(function(p: any)
			p:image(Icon.info):color(Pal.lightishGray)
			p:add("@database.patched"):color(Pal.lightishGray):padLeft(4)
		end)
			:pad(4)
			:left()

		t:row()
	end

	if content.description ~= nil then
		local any = statMap.size > 0

		if any then
			t:add("@category.purpose"):color(Pal.accent):fillX():padTop(10)
			t:row()
		end

		t:add("[lightgray]" .. UI.formatIcons(content:displayDescription()))
			:wrap()
			:fillX()
			:padLeft(if any then 10 else 0)
			:width(500)
			:padTop(if any then 0 else 10)
			:left()
		t:row()

		if not stats.useCategories and any then
			t:add("@category.general"):fillX():color(Pal.accent)
			t:row()
		end
	end

	for _, cat in statMap:keys() do
		local map = statMap:get(cat)

		if map.size == 0 then
			continue
		end

		if stats.useCategories then
			t:add(cat:localized()):color(Pal.accent):fillX()
			t:row()
		end

		for _, stat in map:keys() do
			t:tableCons(function(inset: any)
				inset:left()
				stats:statInfo(inset:add(`[lightgray]{stat:localized()}:[] `):left():top(), stat)
				local arr = map:get(stat)
				for _, value in arr do
					value(inset)
					inset:add():size(10)
				end
			end)
				:fillX()
				:padLeft(10)
			t:row()
		end
	end

	if content.details ~= nil then
		t:add(
			"[gray]"
				.. (
					if content:isUnlocked() or not content.hideDetails
						then UI.formatIcons(content.details)
						else `{utf8.char(Iconc.lock)} {Core.bundle:get("unlock.incampaign")}`
				)
		)
			:pad(6)
			:padTop(20)
			:width(400)
			:wrap()
			:fillX()
		t:row()
	end

	--TODO: move this into a final end-game credit sequence. this is temporary and thus not localized
	if content.credit ~= nil then
		t:row()
		t:add(Core.bundle:format("content.createdby", { content.credit })):color(Color.gray):padTop(40):row()
	end

	if settings:getBool("console") then
		t:button("@viewfields", Icon.link, Styles.grayt, function()
			local contentClass: any = Class.of(content)

			Core.app:openURI("https://mindustrygame.github.io/wiki/Modding%20Classes/" .. contentClass:getSimpleName())
		end)
			:margin(8)
			:pad(4)
			:padTop(16)
			:size(300, 50)
			:row()
	end

	content:displayExtra(t)

	local pane = ScrollPane.new(t)
	t:marginRight(30)
	--TODO: some things (e.g. reconstructor requirements) are too long and screw up the layout
	--pane:setScrollingDisabled(true, false)
	self.cont:add(pane)

	if self:isShown() then
		self:show(self:getScene(), Actions.fadeIn(0))
	else
		self:show()
	end
end

-- show(content), or Dialog's.
function ContentInfoDialog.show(self: ContentInfoDialog, ...: any): any
	local content = ...
	if select("#", ...) == 1 and Content.instanceOf(content) then
		showContent(self, content)
		return nil
	end
	return BaseDialog.show(self, ...)
end

Class.define(ContentInfoDialog, {
	name = "mindustry.ui.dialogs.ContentInfoDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(ContentInfoDialog) :: any
