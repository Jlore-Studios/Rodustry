--!strict
-- Rodustry: original file (GPL-3.0).
-- The buttons on the screen, for a gamepad's pointer (Gamepad): which is the next one that way, and which is close by. A field, a
-- slider and whatever else hears a click count too. Places are the scene's, from the bottom left.
--
--   Buttons.beside(x, y, dx, dy)    the next one from a place, to the right (1, 0), up (0, 1) and so on, or nil. In the dialog that
--                                   lies on top, if there is one. A list has all of its buttons, also those it would scroll to
--   Buttons.near(x, y, far)         the one that is there, or else one not farther than that, or nil
--   Buttons.middle(button)          its middle
--   Buttons.inside(button, x, y)    the place in it that is closest and well within its edges
--   Buttons.bring(button, part)     scrolls to it, or moves the tree it is in by a part of what is missing
--   Buttons.move(tree, x, y)        moves the tree of the research
--   Buttons.isThere(button)         whether it is still on the screen
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local scene = arc:WaitForChild("scene")
local ClickListener = require(scene:WaitForChild("event"):WaitForChild("ClickListener")) :: any
local Collapser = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Collapser")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local ScrollPane = require(scene:WaitForChild("ui"):WaitForChild("ScrollPane")) :: any
local Slider = require(scene:WaitForChild("ui"):WaitForChild("Slider")) :: any
local TextField = require(scene:WaitForChild("ui"):WaitForChild("TextField")) :: any
local Touchable = require(scene:WaitForChild("event"):WaitForChild("Touchable")) :: any
local Vec2 = require(arc:WaitForChild("math"):WaitForChild("geom"):WaitForChild("Vec2")) :: any

local Buttons = {}

-- How far within its edges a place is well within a button, and how far from the screen's edges one is brought.
Buttons.WITHIN, Buttons.EDGE = 14, 60

type Box = { left: number, bottom: number, right: number, top: number }

local corner = Vec2.new()

local function boxOf(element: any): Box
	local low = element:localToStageCoordinates(corner:set(0, 0))
	local left, bottom = low.x, low.y
	local high = element:localToStageCoordinates(corner:set(element:getWidth(), element:getHeight()))
	return { left = left, bottom = bottom, right = high.x, top = high.y }
end

local function isButton(element: any): boolean
	if element.touchableField ~= Touchable.enabled or (element.isDisabled ~= nil and element:isDisabled()) then
		return false
	end
	if element.isChecked ~= nil or Obj.instanceOf(element, TextField) or Obj.instanceOf(element, Slider) then
		return true
	end
	for _, listener in element:getListeners() do
		if Obj.instanceOf(listener, ClickListener) and rawget(listener, "clicked") ~= nil then
			return true
		end
	end
	return false
end

local function hidden(element: any): boolean
	return element.visibleField == false
		or element.touchableField == Touchable.disabled
		or element.color.a < 0.05
		or (Obj.instanceOf(element, Collapser) and element:isCollapsed())
end

local function walk(element: any, out: { any })
	if hidden(element) then
		return
	end
	if isButton(element) then
		table.insert(out, element)
	end
	if element.getChildren ~= nil then
		for _, child in element:getChildren() do
			walk(child, out)
		end
	end
end

-- The button that takes a press at a place.
local function at(x: number, y: number): any?
	local element = Core.scene:hit(x, y, true)
	while element ~= nil do
		if isButton(element) then
			return element
		end
		element = element.parent
	end
	return nil
end

-- How far apart two stretches are: nothing if they overlap.
local function apart(low: number, high: number, low2: number, high2: number): number
	return math.max(0, low2 - high, low - high2)
end

function Buttons.beside(x: number, y: number, dx: number, dy: number): any?
	local all: { any } = {}
	walk(Core.scene:getDialog() or Core.scene.root, all)
	local on = at(x, y)
	local from = if on ~= nil then boxOf(on) else { left = x, bottom = y, right = x, top = y }
	local fromX, fromY = (from.left + from.right) / 2, (from.bottom + from.top) / 2
	local best, least = nil, math.huge
	for _, button in all do
		local box = boxOf(button)
		local toX, toY = (box.left + box.right) / 2 - fromX, (box.bottom + box.top) / 2 - fromY
		local along = toX * dx + toY * dy
		local across = if dx ~= 0
			then apart(from.bottom, from.top, box.bottom, box.top)
			else apart(from.left, from.right, box.left, box.right)
		if button ~= on and along > 1 and across < along * 2 then
			local gap = if dx ~= 0
				then apart(from.left, from.right, box.left, box.right)
				else apart(from.bottom, from.top, box.bottom, box.top)
			-- What lies straight ahead goes before what is closer to one side.
			local aside = if dx ~= 0 then math.abs(toY) else math.abs(toX)
			local far = gap + across * 3 + aside / 10
			if far < least then
				best, least = button, far
			end
		end
	end
	return best
end

function Buttons.near(x: number, y: number, far: number): any?
	local on = at(x, y)
	if on ~= nil or far <= 0 then
		return on
	end
	for _, part in { 0.5, 1 } do
		for i = 0, 7 do
			local angle = i * math.pi / 4
			on = at(x + math.cos(angle) * far * part, y + math.sin(angle) * far * part)
			if on ~= nil then
				return on
			end
		end
	end
	return nil
end

function Buttons.middle(button: any): (number, number)
	local box = boxOf(button)
	return (box.left + box.right) / 2, (box.bottom + box.top) / 2
end

function Buttons.inside(button: any, x: number, y: number): (number, number)
	local box = boxOf(button)
	local wide = math.min(Buttons.WITHIN, (box.right - box.left) / 2)
	local high = math.min(Buttons.WITHIN, (box.top - box.bottom) / 2)
	return math.clamp(x, box.left + wide, box.right - wide), math.clamp(y, box.bottom + high, box.top - high)
end

-- What is missing for a stretch to be on the screen, and off its edges.
local function missing(low: number, high: number, size: number): number
	local edge = Buttons.EDGE
	return if low < edge then edge - low elseif high > size - edge then size - edge - high else 0
end

function Buttons.move(tree: any, x: number, y: number)
	tree.panX += x / tree.scaleX
	tree.panY += y / tree.scaleY
	tree:clamp()
end

function Buttons.bring(button: any, part: number)
	local around = button.parent
	while around ~= nil do
		if Obj.instanceOf(around, ScrollPane) then
			local place = button:localToAscendantCoordinates(around:getWidget(), corner:set(0, 0))
			around:scrollTo(place.x, place.y, button:getWidth(), button:getHeight())
		elseif around.panX ~= nil and around.clamp ~= nil then
			-- The tree of the research, which a player drags.
			local box = boxOf(button)
			local x = missing(box.left, box.right, Core.graphics:getWidth())
			local y = missing(box.bottom, box.top, Core.graphics:getHeight())
			if x ~= 0 or y ~= 0 then
				Buttons.move(around, x * part, y * part)
			end
		end
		around = around.parent
	end
end

function Buttons.isThere(button: any): boolean
	local element, last = button, nil
	while element ~= nil do
		if element.visibleField == false then
			return false
		end
		element, last = element.parent, element
	end
	return last == Core.scene.root
end

return Buttons
