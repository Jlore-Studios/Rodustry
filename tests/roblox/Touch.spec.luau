--!strict
-- Rodustry: original file (GPL-3.0).
-- A player with fingers and the whole client (docs/lanes/touch.md): what happens to the game when Roblox does to a phone
-- what Android doesn't.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Element = require("../../src/core/arc/scene/Element") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GestureDetector = require("../../src/core/arc/input/GestureDetector") :: any
local keep = require("../keep")
local KeyCode = require("../../src/core/arc/input/KeyCode") :: any
local players = require("./players")
local Timer = require("../../src/core/arc/util/Timer") :: any
local Vars = require("../../src/core/Vars") :: any

local tests: { [string]: () -> () } = {}

-- A long press is a timer: without them nobody shoots, or draws a line of blocks, by touch.
for name, phone in { ["on a phone"] = true, ["at a computer"] = false } do
	tests[`who comes back from another app finds the game's timers running, {name}`] = clients.playing(
		phone,
		function(shown: clients.Shown)
			shown.load()
			shown.frame(10)
			Core.settings:put("bloom", true)
			Vars.renderer:toggleBloom(true)
			local ran = 0
			local function wait()
				Timer.schedule(function()
					ran += 1
				end, 0.3)
				shown.frame(30)
			end
			wait()
			assert.equal(ran, 1)
			shown.player.uis.WindowFocusReleased:fire()
			shown.frame(3)
			shown.player.uis.WindowFocused:fire()
			shown.frame(3)
			wait()
			assert.equal(ran, 2)
		end
	)
end

-- Mining asks the scene what the mouse is over. A finger that keeps still never moves, so Roblox tells of no move.
tests["a finger that keeps still isn't over the button that was touched before"] = clients.playing(
	true,
	function(shown: clients.Shown)
		shown.load()
		shown.frame(10)
		local uis = shown.player.uis
		local function tap(x: number, y: number)
			local insets, height = Core.graphics:getSafeInsets(), Core.graphics:getHeight()
			local finger = players.event("Touch", nil, x - insets[1], height - y - insets[3])
			uis.InputBegan:fire(finger, false)
			shown.frame(3)
			uis.InputEnded:fire(finger, false)
			shown.frame(3)
		end
		local button = Element.new()
		button:setBounds(0, 0, 60, 40)
		Core.scene:clear()
		Core.scene:add(button)
		tap(30, 20)
		assert.equal(Core.scene:getHoverElement(), button)
		tap(300, 200)
		assert.equal(Core.scene:hasMouse(), false)
	end
)

-- A tap is upstream's while the finger is within 20 pixels, of a phone that has two or three to a point.
for name, case in { ["on a phone"] = { true, 10 }, ["at a computer"] = { false, 20 } } :: { [string]: { any } } do
	tests[`a finger that moves far enough pans, {name}`] = clients.playing(case[1], function(shown: clients.Shown)
		shown.load()
		shown.frame(10)
		local detector = Vars.control.input.detector
		local pans = 0
		detector.listener = setmetatable({
			pan = function(): boolean
				pans += 1
				return false
			end,
		}, GestureDetector.GestureListener)
		detector:touchDown(100, 100, 0, KeyCode.mouseLeft)
		detector:touchDragged(100 + case[2] - 1, 100, 0)
		assert.equal(pans, 0)
		detector:touchDragged(100 + case[2], 100, 0)
		assert.equal(pans, 1)
		detector:touchUp(100 + case[2], 100, 0, KeyCode.mouseLeft)
		-- And one whose size is set later.
		detector:setTapSquareSize(14)
		assert.equal(detector.tapRectangleWidth, 14 * case[2] / 20)
	end)
end

return keep({ Core, Vars, FileSystem }, tests)
