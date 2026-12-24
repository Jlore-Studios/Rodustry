--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes every dialog fit the screen: what can't get as small as the room there is for it scrolls. Upstream's dialogs are
-- made for a phone's whole height. Here Roblox's own top bar has a part of it, and what has no more room is drawn over the
-- title and the buttons, or off the screen.
--
--   Fitting.fit()     before the scene acts, each frame
--
-- A dialog's content goes into a pane of its own the first time that it is too large, and stays in it. In the pane it
-- lies as it would without, for as long as it fits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local scene = core:WaitForChild("arc"):WaitForChild("scene")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Dialog = require(scene:WaitForChild("ui"):WaitForChild("Dialog")) :: any
local MapEditorDialog = require(core:WaitForChild("editor"):WaitForChild("MapEditorDialog")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local ScrollPane = require(scene:WaitForChild("ui"):WaitForChild("ScrollPane")) :: any
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any
local Table = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Table")) :: any

local Fitting = {}

-- The panes made here, by what is in them.
local panes: { [any]: any } = setmetatable({} :: any, { __mode = "k" })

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

local function dialog(it: any, width: number, height: number)
	local content = it.cont
	local pane = panes[content]
	local held = if pane ~= nil and pane.parent == it then pane else content
	if held.parent ~= it then
		return
	end
	-- What the title, the buttons and the margins take.
	limit(
		it,
		content,
		width - (it:getMinWidth() - held:getMinWidth()),
		height - (it:getMinHeight() - held:getMinHeight())
	)
	-- One that doesn't fill the screen is as large as it would like to be.
	if it:getWidth() > width or it:getHeight() > height then
		it:setSize(math.min(it:getWidth(), width), math.min(it:getHeight(), height))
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

function Fitting.fit()
	local shown = Core.scene
	if shown == nil then
		return
	end
	local width = shown:getWidth() - shown.marginLeft - shown.marginRight
	local height = shown:getHeight() - shown.marginTop - shown.marginBottom
	for _, child in shown.root:getChildren() do
		if Obj.instanceOf(child, MapEditorDialog) then
			editor(child, height)
		elseif Obj.instanceOf(child, Dialog) then
			dialog(child, width, height)
		end
	end
end

return Fitting
