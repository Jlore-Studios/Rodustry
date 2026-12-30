--!strict
-- Rodustry: original file (GPL-3.0).
-- One place for all that stands at the bottom of the screen in the middle. Upstream has the hints for building there and the controls of
-- a schematic, of which there is only ever one, and each is at the very bottom. Here there is more, as what comes after a captured
-- sector (view/NextSector), and one lay on the other. Now each has its place over the one before.
--
--   Foot.fit()      before the scene acts, each frame
--
-- What stands there is known by how it is laid out: a table over all of the screen whose content is at the bottom in the middle, in the
-- HUD or in a group of its. So whatever comes later has its place too, and what goes elsewhere is left alone.
--
-- What belongs to the HUD itself is the lowest, since it stays longer and has buttons. Over it are the input's hints, which come and go.
-- Where they would reach the middle of the screen, which has the player's unit, they are to the left of the lowest instead.
--
-- All of it is over the chat's lines while these are read, unless it would reach the unit then, and over the blocks to build where they
-- come so far, as on a phone that is held upright.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Band = require("./Band")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Align = require(arc:WaitForChild("util"):WaitForChild("Align")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Scl = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Scl")) :: any
local Table = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Table")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Foot = {}

-- What stays free between two of them, and about the player's unit.
local GAP, UNIT = 4, 30

-- Where each that was moved is: how far up, and how much further from the right than from the left.
local places: { [any]: { up: number, left: number } } = setmetatable({} :: any, { __mode = "k" })
-- What stands there in this frame, from the lowest.
local standing: { any } = {}

-- What came last is the lowest: a schematic's controls lie under the hints that fade away as they come, and don't move once those are gone.
local function gather(group: any)
	local children = group.children
	for i = children.size - 1, 0, -1 do
		local child = children:get(i)
		if not child.visibleField or not child.fillParent or not Obj.instanceOf(child, Table) then
			continue
		end
		local align = child.alignField
		if Align.isBottom(align) and not Align.isLeft(align) and not Align.isRight(align) then
			table.insert(standing, child)
		end
	end
end

local function put(element: any, up: number, left: number)
	local now = places[element]
	if now == nil then
		now = { up = 0, left = 0 }
		places[element] = now
	end
	if now.up ~= up or now.left ~= left then
		now.up, now.left = up, left
		element:marginBottom(up / Scl.scl(1)):marginRight(left / Scl.scl(1))
		element:invalidate()
	end
end

-- How high the chat's lines go that are read now, and how far to the right, as ChatFragment.draw has them.
local function chat(): (number, number)
	local fragment, scene = Vars.ui.chatfrag, Core.scene
	if not fragment.visibleField then
		return 0, 0
	end
	local high, i = 0, 0
	while
		i < fragment.messages.size - fragment.scrollPos
		and fragment.lines[i] ~= nil
		and (i < fragment.fadetime or fragment.shownField)
	do
		high += fragment.lines[i].height + fragment.textspacing
		i += 1
	end
	if i == 0 then
		return 0, 0
	end
	return high + fragment.offsety + fragment.chatspace + fragment:getMarginBottom(),
		fragment.offsetx + math.min(Core.graphics:getWidth() / 1.5, Scl.scl(700)) + Scl.scl(4) + scene.marginLeft
end

function Foot.fit()
	if Vars.state:isMenu() then
		return
	end
	table.clear(standing)
	local hud = Vars.ui.hudGroup
	gather(hud)
	local children = hud.children
	for i = 0, children.size - 1 do
		local child = children:get(i)
		if child.visibleField and child.children ~= nil and not Obj.instanceOf(child, Table) then
			gather(child)
		end
	end
	if #standing == 0 then
		return
	end

	local scene, gap = Core.scene, GAP * Scl.scl(1)
	local wide = scene:getWidth() - scene.marginLeft - scene.marginRight
	local limit = (scene:getHeight() - scene.marginBottom - scene.marginTop) / 2 - UNIT * Scl.scl(1)
	-- Without the margins that they were given here.
	local function size(element: any): (number, number)
		local now = places[element]
		return element:getPrefWidth() - (if now ~= nil then now.left else 0),
			element:getPrefHeight() - (if now ~= nil then now.up else 0)
	end
	local all, widest = 0, 0
	for i, element in standing do
		local width, height = size(element)
		all += height + (if i > 1 then gap else 0)
		widest = math.max(widest, width)
	end
	local base = 0
	-- On a phone that is held upright the blocks to build reach over the middle.
	local panelLeft, _, panelHigh = Band.blocks()
	if panelHigh > 0 and scene.marginLeft + (wide + widest) / 2 > panelLeft then
		local over = panelHigh - scene.marginBottom + gap
		base = if over + all <= 2 * limit then over else 0
	end
	local lines, right = chat()
	if
		lines + gap > base
		and lines > 0
		and scene.marginLeft + (wide - widest) / 2 < right
		and lines + gap + all <= limit
	then
		base = lines + gap
	end

	-- The columns go from the middle to the left.
	local up, middle, column = base, 0, 0
	for _, element in standing do
		local width, height = size(element)
		if up > base and up + height > limit and wide / 2 - (middle + column / 2 + gap + width) >= 0 then
			middle += column / 2 + gap + width / 2
			-- Beside the unit it may be higher.
			base = if lines > 0 and lines + gap + height <= 2 * limit then lines + gap else 0
			up, column = base, 0
		end
		put(element, up, 2 * middle)
		up += height + gap
		column = math.max(column, width)
	end
end

return Foot
