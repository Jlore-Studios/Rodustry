--!strict
-- Rodustry: original file (GPL-3.0).
-- Dialogs on the screen of a small phone (roblox/client/Fitting), in the whole client (clients.luau).
local assert = require("../assert")
local BaseDialog = require("../../src/core/ui/dialogs/BaseDialog") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Image = require("../../src/core/arc/scene/ui/Image") :: any
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any

-- An iPhone SE's, held sideways, with Roblox's bar at the top.
local function load(shown: clients.Shown)
	shown.player.camera.ViewportSize = roblox.Vector2.new(667, 375)
	shown.player.bars = { 0, 58, 0, 0 }
	shown.load()
end

-- An element's bottom, left, top and right in the window, and whether all of it is in what the scene has of that.
local function box(element: any): (number, number, number, number, boolean)
	local low = element:localToStageCoordinates(Vec2.new(0, 0))
	local left, bottom = low.x, low.y
	local right, top = left + element:getWidth(), bottom + element:getHeight()
	local scene = Core.scene
	return bottom,
		left,
		top,
		right,
		bottom >= -1 and left >= -1 and top <= scene:getHeight() - scene.marginTop + 1 and right <= scene:getWidth() + 1
end

local tests = {}

tests["what is too tall for a phone scrolls between the title and the buttons"] = clients.playing(
	true,
	function(shown: clients.Shown)
		load(shown)
		assert.equal(Core.scene.marginTop, 58)
		for _, fills in { true, false } do
			local dialog = BaseDialog.new("Settings")
			dialog:setFillParent(fills)
			dialog:addCloseButton()
			local rows = {}
			for i = 1, 12 do
				rows[i] = dialog.cont:button(`row {i}`, function() end):size(210, 60):get()
				dialog.cont:row()
			end
			dialog:show()
			shown.frame(40)

			local title, _, _, _, titleIn = box(dialog.titleTable)
			local _, _, buttons, _, buttonsIn = box(dialog.buttons)
			assert.truthy(titleIn and buttonsIn)
			local pane = dialog.cont.parent
			assert.truthy(getmetatable(pane) == ScrollPane)
			local bottom, _, top = box(pane)
			assert.truthy(bottom >= buttons - 1 and top <= title + 1)
			assert.truthy(select(3, box(rows[1])) <= top + 1)
			assert.truthy((box(rows[12])) < bottom)
			pane:setScrollPercentY(1)
			shown.frame(60)
			assert.truthy((box(rows[12])) >= bottom - 1)

			-- With less in it, there is nothing to scroll.
			dialog.cont:clear()
			dialog.cont:add("OK")
			shown.frame(2)
			assert.equal(pane:isScrollY(), false)
			dialog:hide()
			shown.frame(60)
		end

		-- One that fits stays as it is.
		local dialog = BaseDialog.new("Settings")
		dialog.cont:add("OK")
		dialog:show()
		shown.frame(2)
		assert.truthy(dialog.cont.parent == dialog)
	end
)

tests["the map editor's tools scroll beside the map on a phone"] = clients.playing(true, function(shown: clients.Shown)
	load(shown)
	Vars.ui.editor:show()
	shown.frame(40)
	local columns = Vars.ui.editor:getChildren():first():getChildren()
	assert.equal(columns.size, 3)
	local scrolls = 0
	for _, column in columns do
		assert.truthy((select(5, box(column))))
		scrolls += if getmetatable(column) == ScrollPane and column:isScrollY() then 1 else 0
	end
	assert.equal(scrolls, 1)
end)

tests["the map editor's tools make room for their scroll bar when the screen gets smaller"] = clients.playing(
	true,
	function(shown: clients.Shown)
		load(shown)
		Vars.ui.editor:show()
		shown.frame(40)
		local pane = Vars.ui.editor:getChildren():first():getCells():first():get()
		assert.equal(pane:isScrollY(), true)
		local width = pane:getWidth()
		assert.near(width, pane:getPrefWidth(), 0.5)
		shown.player.camera.ViewportSize = roblox.Vector2.new(1280, 720)
		shown.frame(10)
		assert.equal(pane:isScrollY(), false)
		shown.player.camera.ViewportSize = roblox.Vector2.new(667, 375)
		shown.frame(10)
		assert.equal(pane:isScrollY(), true)
		assert.near(pane:getWidth(), width, 0.5)
	end
)

tests["the white that a landing begins with covers what is behind Roblox's bar too"] = clients.playing(
	true,
	function(shown: clients.Shown)
		load(shown)
		-- As CoreBuild.beginLaunch has it.
		local image = Image.new()
		image:setFillParent(true)
		Core.scene:add(image)
		for _, size in { roblox.Vector2.new(667, 375), roblox.Vector2.new(1920, 1080) } do
			shown.player.camera.ViewportSize = size
			shown.frame(2)
			assert.equal(Core.scene.marginTop, 58)
			assert.equal({ box(image) }, { 0, 0, size.Y, size.X, false })
		end
		image:remove()
	end
)

return keep({ Core, Vars, FileSystem }, tests)
