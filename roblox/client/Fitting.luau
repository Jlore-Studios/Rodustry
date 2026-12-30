--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes every dialog fit the screen: what can't get as small as the room there is for it scrolls. Upstream's dialogs are
-- made for a phone's whole height. Here Roblox's own top bar has a part of it, and what has no more room is drawn over the
-- title and the buttons, or off the screen. A hint moves out from under what tells of the wave for the same reason. And the picture that
-- a landing begins with and a launch ends with covers the whole window, where the scene ends below that bar.
--
--   Fitting.add()     once Vars.ui is there: the menu in a world lays itself out for the room that there is
--   Fitting.fit()     before the scene acts, each frame
--
-- A dialog's content goes into a pane of its own the first time that it is too large, and stays in it. In the pane it
-- lies as it would without, for as long as it fits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local scene = core:WaitForChild("arc"):WaitForChild("scene")
local Cell = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Cell")) :: any
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Dialog = require(scene:WaitForChild("ui"):WaitForChild("Dialog")) :: any
local Image = require(scene:WaitForChild("ui"):WaitForChild("Image")) :: any
local MapEditorDialog = require(core:WaitForChild("editor"):WaitForChild("MapEditorDialog")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Scl = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Scl")) :: any
local ScrollPane = require(scene:WaitForChild("ui"):WaitForChild("ScrollPane")) :: any
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any
local Table = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Table")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Vec2 = require(core:WaitForChild("arc"):WaitForChild("math"):WaitForChild("geom"):WaitForChild("Vec2")) :: any

local Fitting = {}

-- The panes made here, by what is in them.
local panes: { [any]: any } = setmetatable({} :: any, { __mode = "k" })
-- The pictures that cover the window.
local covers: { [any]: boolean } = setmetatable({} :: any, { __mode = "k" })

-- Which of its scroll bars each pane had when what it lies in was last laid out. With one, a pane is larger, and it only
-- learns that it needs one as it is laid out itself.
local bars: { [any]: string } = setmetatable({} :: any, { __mode = "k" })

-- Content that is a cell of `table`, or in a pane in that cell, gets no more than this.
local function limit(table: any, content: any, width: number, height: number)
	local pane = panes[content]
	if pane ~= nil and pane.parent ~= table then
		pane = nil
	end
	local wide, tall = content:getMinWidth() > width, content:getMinHeight() > height
	if pane == nil then
		if not wide and not tall then
			return
		end
		local cell = table:getCell(content)
		if cell == nil then
			return
		end
		pane = ScrollPane.new(nil, Styles.horizontalPane)
		pane:setFadeScrollBars(false)
		pane:setOverscroll(false, false)
		pane:setScrollingDisabled(not wide, not tall)
		cell:setElement(pane)
		pane:setWidget(content)
		panes[content] = pane
		table:invalidateHierarchy()
	end
	if pane:isScrollingDisabledX() == wide or pane:isScrollingDisabledY() == tall then
		pane:setScrollingDisabled(not wide, not tall)
		pane:invalidateHierarchy()
	end
	local has = `{pane:isScrollX()} {pane:isScrollY()}`
	if bars[pane] ~= has then
		bars[pane] = has
		pane:invalidateHierarchy()
	end
end

-- A list in a dialog gives way until nothing is left of it, and then nobody can read it nor scroll it. Each keeps this
-- much of its height, or all of what is in it if that is less, and the dialog's content scrolls for it if it must.
local LEAST = 60

-- The cells whose least height was set here. One that upstream gave a height keeps it.
local given: { [any]: number } = setmetatable({} :: any, { __mode = "k" })

local function lists(table: any, deeper: boolean)
	for _, child: any in table:getChildren() do
		if Obj.instanceOf(child, ScrollPane) then
			local least = math.min(child:getPrefHeight(), Scl.scl(LEAST))
			local cell = if child:getHeight() < least - 1 then table:getCell(child) else nil
			local was = if cell ~= nil then cell.minHeightField else nil
			if cell ~= nil and was < least and (was == Cell.unset or was == given[cell]) then
				cell:minHeight(least / Scl.scl(1))
				given[cell] = cell.minHeightField
				table:invalidateHierarchy()
			end
		elseif deeper and Obj.instanceOf(child, Table) then
			lists(child, false)
		end
	end
end

local function dialog(it: any, width: number, height: number)
	local content = it.cont
	local pane = panes[content]
	local held = if pane ~= nil and pane.parent == it then pane else content
	if held.parent ~= it then
		return
	end
	if not content:needsLayout() then
		lists(content, true)
	end
	-- What the title, the buttons and the margins take.
	limit(
		it,
		content,
		width - (it:getMinWidth() - held:getMinWidth()),
		height - (it:getMinHeight() - held:getMinHeight())
	)
	-- One that doesn't fill the screen is as large as it would like to be. As it opened it knew nothing of the scroll bar
	-- that its content has here, nor of the room that a larger window gives it.
	local wide, tall = it:getWidth(), it:getHeight()
	if panes[content] ~= nil and panes[content].parent == it and not it.fillParent then
		wide, tall = math.max(wide, it:getPrefWidth()), math.max(tall, it:getPrefHeight())
	end
	wide, tall = math.min(wide, width), math.min(tall, height)
	if wide ~= it:getWidth() or tall ~= it:getHeight() then
		it:setSize(wide, tall)
	end
end

-- The map editor has its tools, the map and the blocks beside each other, and no title.
local function editor(it: any, height: number)
	local row = it:getChildren():first()
	if row == nil then
		return
	end
	for _, column: any in table.clone(row:getChildren().items) do
		local content = if Obj.instanceOf(column, ScrollPane) then column:getWidget() else column
		if Obj.instanceOf(content, Table) then
			limit(row, content, math.huge, height)
		end
	end
end

-- A hint is in the middle of the left edge, below what tells of the wave, which is drawn over it. With Roblox's bar above
-- them there isn't always room for both, and a long hint loses its first line: it begins lower then.
local function hint()
	local text, waves = Vars.ui.hints.last, Vars.ui.hudGroup:find("statustable")
	if text == nil or waves == nil or text:needsLayout() or text:getHeight() == 0 then
		return
	end
	local room, height = text:getHeight(), text:getPrefHeight() - text:getMarginTop()
	local low = waves:localToAscendantCoordinates(Vars.ui.hudGroup, Vec2.new(0, 0)).y
	local down = math.max(0, math.min(room - height, room + height - 2 * low))
	if math.abs(down - text:getMarginTop()) > 1 then
		text:marginTop(down / Scl.scl(1))
		text:invalidate()
	end
end

-- An image that fills the scene: CoreBlock's and Accelerator's, white, and as clear as the flight has it.
local function cover(image: any, shown: any)
	if image.fillParent then
		image:setFillParent(false)
		covers[image] = true
	end
	if covers[image] then
		image:setBounds(-shown.marginLeft, -shown.marginBottom, shown:getWidth(), shown:getHeight())
	end
end

-- How much of the scene a dialog has, in its pixels.
local function room(): (number, number)
	local shown = Core.scene
	return shown:getWidth() - shown.marginLeft - shown.marginRight,
		shown:getHeight() - shown.marginTop - shown.marginBottom
end

function Fitting.add()
	local paused = Vars.ui.paused
	paused.room = room
	paused:onResize(function()
		paused:rebuild()
	end)
end

function Fitting.fit()
	local shown = Core.scene
	if shown == nil then
		return
	end
	local width, height = room()
	for _, child in shown.root:getChildren() do
		if Obj.instanceOf(child, MapEditorDialog) then
			editor(child, height)
		elseif Obj.instanceOf(child, Dialog) then
			dialog(child, width, height)
		elseif Obj.instanceOf(child, Image) then
			cover(child, shown)
		end
	end
	hint()
end

return Fitting
