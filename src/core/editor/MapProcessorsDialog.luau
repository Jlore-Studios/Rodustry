--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapProcessorsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The world processors of a map in the editor: finds them, adds one, and names, edits or removes each.
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Align = require("../arc/util/Align")
local Blocks = require("../content/Blocks") :: any
local Class = require("../java/Class")
local Fonts = require("../ui/Fonts")
local Icon = require("../gen/Icon")
local IconSelectDialog = require("../ui/dialogs/IconSelectDialog")
local JavaString = require("../java/JavaString")
local LogicBlock = require("../world/blocks/logic/LogicBlock") :: any
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")
local StaticWall = require("../world/blocks/environment/StaticWall")
local Styles = require("../ui/Styles")
local Team = require("../game/Team")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars") :: any

local MapProcessorsDialog: any = setmetatable({}, BaseDialog)
MapProcessorsDialog.__index = MapProcessorsDialog
MapProcessorsDialog.__newindex = BaseDialog.__newindex

export type MapProcessorsDialog = any

local rebuild, setup

-- Puts a processor on the first tile that has no building. Whether there was one.
local function addProcessor(): boolean
	for y = 0, Vars.world:height() - 1 do
		for x = 0, Vars.world:width() - 1 do
			local tile = Vars.world:rawTile(x, y)
			if not tile:synthetic() then
				tile:setNet(Blocks.worldProcessor, Team.sharded, 0)
				if Vars.ui.editor:isShown() then
					Vars.editor.renderer:updateStatic(x, y)
				end
				return true
			end
		end
	end
	return false
end

function MapProcessorsDialog.construct(self: any)
	BaseDialog.construct(self, "@editor.worldprocessors")
	self.processors = Seq.new()

	self:shown(function()
		setup(self)
	end)

	self:addCloseButton()
	self.buttons
		:button("@add", Icon.add, function()
			if not addProcessor() then
				Vars.ui:showErrorMessage("@editor.worldprocessors.nospace")
			else
				setup(self)
			end
		end)
		:size(210, 64)

	self.cont:top()
	self:getCell(self.cont):grow()

	self.cont
		:tableCons(function(s: any)
			s:image(Icon.zoom):padRight(8)
			self.search = s:field(nil, function(_text)
				rebuild(self)
			end)
				:growX()
				:get()
			self.search:setMessageText("@players.search")
		end)
		:width(440)
		:fillX()
		:padBottom(4)
		:row()

	self.cont:paneCons(function(t: any)
		self.list = t
	end)
end

function MapProcessorsDialog.new(): MapProcessorsDialog
	local self = setmetatable({}, MapProcessorsDialog)
	MapProcessorsDialog.construct(self)
	return self
end

-- Takes a processor away: where walls or privileged blocks are all around it, the wall of its floor takes its place.
local function delete(self: any, build: any)
	local surrounded = true
	for i = 0, 3 do
		local other = build.tile:nearby(i)
		if other ~= nil and not (other:block().privileged or other:block():isStatic()) then
			surrounded = false
			break
		end
	end
	if surrounded then
		local wall = build.tile:floor().wall
		build.tile:setNet(if StaticWall.instanceOf(wall) then wall else Blocks.stoneWall)
	else
		build.tile:setNet(Blocks.air)
	end
	self.processors:remove(build)
	rebuild(self)
end

local function buildRow(self: any, t: any, log: any)
	local h = 50

	t:button(
		if log.iconTag == 0
			then Styles.none
			else TextureRegionDrawable.new(Fonts.getLargeIcon(Fonts.unicodeToName(log.iconTag) :: any)),
		Styles.graySquarei,
		Vars.iconMed,
		function()
			if self.iconSelect == nil then
				-- Made when it is first asked for: it has some 500 buttons, and there are two of these dialogs.
				self.iconSelect = IconSelectDialog.new(true)
			end
			self.iconSelect:showIntc(function(ic)
				log.iconTag = ic
				rebuild(self)
			end)
		end
	):size(h)

	local name = if log.tag == nil then "<no name>\n" else `[accent]{log.tag}\n`
	t:button(`{name}[lightgray][[{log.tile.x}, {log.tile.y}]`, Styles.grayt, function()
		-- TODO, upstream's: a name changed inside the edit dialog doesn't show in the list
		log:showEditDialog(true)
	end)
		:size(if Vars.mobile then 390 else 450, h)
		:margin(10)
		:with(function(b)
			b:getLabel():setAlignment(Align.left, Align.left)
		end)

	t:button(Icon.pencil, Styles.graySquarei, Vars.iconMed, function()
		Vars.ui:showTextInput(
			"",
			"@editor.name",
			LogicBlock.maxNameLength,
			if log.tag == nil then "" else log.tag,
			function(tag)
				-- past the configuration, whose privileged checks could refuse it
				log.tag = tag
				setup(self)
			end
		)
	end):size(h)

	if Vars.state:isGame() and Vars.state:isEditor() then
		t:button(Icon.eyeSmall, Styles.graySquarei, Vars.iconMed, function()
			self:hide()
			Vars.control.input.config:showConfig(log)
			Vars.control.input:panCamera(Tmp.v1:set(log))
		end):size(h)
	end

	t:button(Icon.trash, Styles.graySquarei, Vars.iconMed, function()
		Vars.ui:showConfirm("@editor.worldprocessors.delete.confirm", function()
			delete(self, log)
		end)
	end):size(h)

	t:row()
end

function rebuild(self: any)
	local list = self.list
	list:clearChildren()

	if self.processors:isEmpty() then
		list:add("@editor.worldprocessors.none")
		return
	end

	local text = JavaString.toLowerCase(self.search:getText())

	list:defaults():pad(4)
	for _, build in self.processors do
		if
			Obj.instanceOf(build, LogicBlock.LogicBuild)
			and (
				text == ""
				or (build.tag ~= nil and string.find(JavaString.toLowerCase(build.tag), text, 1, true) ~= nil)
			)
		then
			buildRow(self, list, build)
		end
	end
end

function setup(self: any)
	self.processors:clear()

	-- the whole world, as Groups.build can be empty and the indexer is probably inaccurate
	Vars.world.tiles:eachTile(function(t)
		if t:isCenter() and t:block() == Blocks.worldProcessor then
			self.processors:add(t.build)
		end
	end)

	rebuild(self)
end

Class.define(MapProcessorsDialog, {
	name = "mindustry.editor.MapProcessorsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapProcessorsDialog) :: any
