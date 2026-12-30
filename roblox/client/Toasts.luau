--!strict
-- Rodustry: original file (GPL-3.0).
-- Lines that the place shows to a player and that go away by themselves (Server's `tell`), as upstream's toasts look: at the
-- top, between what the interface has there. Nothing of them can be touched, and what is under one can.
--
--   Toasts.show("Your clan has won the week.")
--
-- Several are under each other, and the oldest is the first to go.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local scene = arc:WaitForChild("scene")
local Actions = require(scene:WaitForChild("actions"):WaitForChild("Actions")) :: any
local Align = require(arc:WaitForChild("util"):WaitForChild("Align")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Interp = require(arc:WaitForChild("math"):WaitForChild("Interp")) :: any
local Label = require(scene:WaitForChild("ui"):WaitForChild("Label")) :: any
local Scl = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Scl")) :: any
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any
local Table = require(scene:WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Table")) :: any
local Touchable = require(scene:WaitForChild("event"):WaitForChild("Touchable")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Vec2 = require(arc:WaitForChild("math"):WaitForChild("geom"):WaitForChild("Vec2")) :: any

local Toasts = {}

-- How many there are at once.
Toasts.MOST = 3
-- How many seconds one stays: the least, one more for so many letters, and the most.
Toasts.LEAST, Toasts.LETTERS, Toasts.LONGEST = 5, 25, 12
-- How many letters are shown. What has to be read whole is for `say`.
Toasts.MOST_LETTERS = 160
-- How wide a line can be, and the least room between the interface's corners that it stays in.
Toasts.WIDEST, Toasts.NARROWEST = 480, 220
-- A screen that is no higher than this is a low one.
Toasts.LOW = 480

local FADE = 0.5
local GAP = 10

local shown: { any } = {}
-- What a line is made of, how wide it is unbroken, and the most that it had room for.
local parts: { [any]: { label: any, cell: any, whole: number, most: number } } =
	setmetatable({} :: any, { __mode = "k" })
local box: any = nil
local corner = Vec2.new()

local function letters(text: string): number
	return utf8.len(text) or #text
end

local function cut(text: string): string
	if letters(text) <= Toasts.MOST_LETTERS then
		return text
	end
	local short = string.sub(text, 1, utf8.offset(text, Toasts.MOST_LETTERS + 1) :: number - 1)
	-- Not in the middle of what is written for a color.
	return (string.gsub(short, "%[[^%[%]]*$", "")) .. "..."
end

-- Where an element of the interface is on the screen, if it is seen: its left, right and bottom.
local function place(element: any): (number?, number, number)
	if element == nil or element:getWidth() <= 0 or element:getHeight() <= 0 then
		return nil, 0, 0
	end
	local at = element
	while at ~= nil do
		if not at.visibleField then
			return nil, 0, 0
		end
		at = at.parent
	end
	element:localToStageCoordinates(corner:set(0, 0))
	return corner.x, corner.x + element:getWidth(), corner.y
end

-- The middle of the room at the top, how wide it is, and where it begins.
local function room(): (number, number, number)
	local all = Core.scene
	local left, right = all.marginLeft, all:getWidth() - all.marginRight
	local top = all:getHeight() - all.marginTop
	local statusLeft, statusRight, statusBottom = place(Vars.ui.hudGroup:find("statustable"))
	-- At a computer's low window the list of blocks is as high as the map over it.
	local low = top - all.marginBottom < Toasts.LOW
	local mapLeft, _, mapBottom = place(Vars.ui.hudGroup:find("minimap"))
	local listLeft = place(Vars.ui.hudGroup:find("inputTable"))
	-- The map gives way to the list, to its left (Band).
	local beside = mapLeft ~= nil and listLeft ~= nil and mapLeft < listLeft
	local blocksLeft = if low and not Vars.mobile and not beside then listLeft else nil
	local from, to = if statusLeft ~= nil then statusRight else left, blocksLeft or mapLeft or right
	if to - from >= Toasts.NARROWEST then
		left, right = from, to
	elseif beside and listLeft :: number - left >= Toasts.NARROWEST then
		-- Under both, where all is free up to the list.
		right = listLeft :: number
		top = math.min(top, mapBottom, if statusLeft ~= nil then statusBottom else top)
	end
	-- What the core has is at the top in the middle.
	local itemsLeft, itemsRight, itemsBottom = place(Vars.ui.hudfrag.coreItems)
	if itemsLeft ~= nil and itemsLeft < right and itemsRight > left then
		top = math.min(top, itemsBottom)
	end
	return (left + right) / 2, right - left, top - GAP
end

local function clear()
	if box ~= nil then
		box:remove()
		box = nil
	end
	table.clear(shown)
end

local function fill()
	box:clearChildren()
	for _, one in shown do
		box:add(one):padBottom(4):row()
	end
end

-- Breaks a line for the room that there is, which changes as the map moves.
local function wrap(one: any, wide: number)
	local part = parts[one]
	local most = math.min(wide - 2 * GAP - 8, Toasts.WIDEST)
	if part.most == most then
		return
	end
	part.most = most
	part.label:setWrap(part.whole > most)
	part.cell:width(math.min(part.whole, most) / Scl.scl(1))
	one:invalidateHierarchy()
end

function Toasts.show(text: string)
	local middle, wide = room()
	text = cut(text)
	local label: any = Label.new((string.gsub(text, "^@", " @")), Styles.outlineLabel)
	label:setAlignment(Align.center)
	local one: any = Table.new(Styles.black3)
	local cell = one:margin(4):add(label)
	parts[one] = { label = label, cell = cell, whole = label:getPrefWidth(), most = 0 }
	wrap(one, wide)
	local stays = math.min(Toasts.LEAST + math.floor(letters(text) / Toasts.LETTERS), Toasts.LONGEST)
	one:actions({
		Actions.delay(stays - FADE),
		Actions.fadeOut(FADE, Interp.fade),
		Actions.run(function()
			local i = table.find(shown, one)
			if i ~= nil then
				table.remove(shown, i)
				if #shown == 0 then
					clear()
				else
					fill()
				end
			end
		end),
	})
	table.insert(shown, one)
	if #shown > Toasts.MOST then
		table.remove(shown, 1)
	end
	if box == nil then
		local new: any = Table.new()
		new.name = "toasts"
		new.touchableField = Touchable.disabled
		new:visible(function(): boolean
			return Vars.ui.hudfrag.shownField
		end)
		new:update(function()
			if Vars.state:isMenu() then
				clear()
				return
			end
			local x, now, y = room()
			for _, each in shown do
				wrap(each, now)
			end
			new:pack()
			new:setPosition(x, y, Align.top)
		end)
		box = new
		new:setPosition(middle, Core.scene:getHeight(), Align.top)
		Core.scene:add(new)
	end
	fill()
end

return Toasts
