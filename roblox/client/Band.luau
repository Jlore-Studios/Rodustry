--!strict
-- Rodustry: original file (GPL-3.0).
-- The band at the top of the screen: what stands there is one bar, as high as Roblox's own, with an edge that the box with the
-- waves hangs from. Upstream's HUD begins below what a phone's notch takes, and Roblox's top bar is higher than that and has only a
-- few buttons at its left. The rest of it is the game's here:
--
--   - A phone's five buttons, which upstream has in a row of their own.
--   - At a computer a button for the menu, with a key beside it. Upstream has none there, since everyone tries Escape. That key is
--     Roblox's own, and what opens the menu here is Backspace, and the key under Escape (host/Keys).
--   - At a computer what the core has of each item, which upstream has in the middle under the bar. It takes as many rows as it needs,
--     and the band is then higher. Without an item there is none, and the band ends after the button.
--
-- The small map goes up to the window's corner, beside the band.
--
--   Band.add()      once Vars.ui has its hud
--   Band.fit()      before the scene acts, each frame
--
-- Where Roblox doesn't say what is free (HostGraphics.getTopBar), or that is too small, all of it is where upstream has it, and the
-- menu's button is over the box with the waves.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local layout = arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout")
local Align = require(arc:WaitForChild("util"):WaitForChild("Align")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Icon = require(core:WaitForChild("gen"):WaitForChild("Icon")) :: any
local Pal = require(core:WaitForChild("graphics"):WaitForChild("Pal")) :: any
local Scl = require(layout:WaitForChild("Scl")) :: any
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any
local Table = require(layout:WaitForChild("Table")) :: any
local Tex = require(core:WaitForChild("gen"):WaitForChild("Tex")) :: any
local Touchable = require(arc:WaitForChild("scene"):WaitForChild("event"):WaitForChild("Touchable")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Band = {}

-- The key that every keyboard names alike.
Band.KEY = "Backspace"
-- The menu's button's height over the box with the waves, and its picture's size.
Band.HEIGHT, Band.ICON = 40, 24

-- The box with the waves, which upstream makes as wide as five buttons and an edge.
local WIDTH = 65 * 5 + 4
-- The band's lower edge, which is the box's upper one.
local EDGE = 4
-- An item with its number, as CoreItemsDisplay lays it out, and the room beside them.
local ITEM, GAP = 24 + 3 + 52 + 3, 8
-- The fewest items that a row of the band has, and its most rows. With less room they stay under Roblox's bar.
local FEWEST, ROWS = 3, 3

-- The menu's button, or a phone's five, what moves it up into the band and back, and what it does each frame.
type Control = { control: any, raise: () -> (), lower: () -> (), each: () -> () }
-- What add() made, and where each thing is while there is no band.
type Parts = {
	bar: any,
	before: any,
	first: any,
	second: any,
	own: Control,
	-- What is under the band and goes down with it, and the map, which goes up.
	below: { any },
	corner: any,
	map: any,
	-- The core's items and the cell that upstream has them in.
	items: any,
	itemsCell: any,
}
local parts: Parts? = nil
-- What is so now: whether there is a band, whether the items are in it and how many beside each other, how far what is under it goes
-- down and the map up.
local raised, joined, across, down, up = false, false, 0, 0, 0
-- How far from the left the button begins, how wide the items are, and how high the band is.
local lead, wide, high = 0, 0, 0

local function shown(): boolean
	return Vars.ui.hudfrag:shown()
end

-- What is written on the key under Escape, on the player's own keyboard: Roblox's codes go by where a key is. Nil if that is no single
-- letter or sign.
local function near(): string?
	local told, text = pcall(function(): string
		return UserInputService:GetStringForKeyCode(Enum.KeyCode.Backquote)
	end)
	if not told or utf8.len(text) ~= 1 or string.find(text, "^[%s%c]$") ~= nil then
		return nil
	end
	return text
end

local function menuButton(): any
	local key = near()
	local text = Core.bundle:get("menu")
	if key == nil then
		text = `{text}  [lightgray]{Band.KEY}[]`
	end
	local button = Table.new()
		:button(text, Icon.menu, Styles.cleart, Band.ICON, function()
			Vars.ui.paused:show()
		end)
		:get()
	button.name = "menu"
	button:marginLeft(12):marginRight(12)
	button:getLabel():setAlignment(Align.left)
	button:getLabelCell():padLeft(12)
	if key ~= nil then
		-- As a key looks, so that a sign as small as ` is seen as one.
		local label, cell, both = button:getLabel(), button:getLabelCell(), Table.new()
		cell:setElement(both):left()
		label:setWrap(false)
		both.touchableField = Touchable.disabled
		both:add(label)
		local cap = both:table(Tex.whitePane):height(28):minWidth(28):padLeft(10):get()
		cap:margin(0):add((string.gsub(key, "%[", "[["))):style(Styles.outlineLabel):pad(0, 8, 0, 8)
		cap.color:set(Pal.gray)
	end
	return button
end

-- A phone's: upstream's row of buttons goes up, and what drew the bar behind Roblox's buttons and the edge under the row goes.
local function phoneParts(corner: any): Control
	local buttons = corner:find("mobile buttons")
	local cells = corner:getCells()
	-- In upstream's order: behind the notch, "paused" of a phone that is held upright, the buttons, and the edge.
	local behind, paused, row, edge = cells:get(0), cells:get(1), cells:get(2), cells:get(3)
	local back, label, line = behind.element, paused.element, edge.element
	-- The edge at their right, which the band has.
	local last = buttons:getChildren():peek()
	local told = false
	return {
		control = buttons,
		raise = function()
			behind:setElement(nil)
			edge:setElement(nil):height(0)
			row:setElement(nil)
			buttons:background(nil)
			last.visibleField = false
		end,
		lower = function()
			behind:setElement(back)
			edge:setElement(line):height(4)
			row:setElement(buttons)
			buttons:background(Styles.black6)
			last.visibleField = true
		end,
		-- Upstream has "paused" over the buttons, which would be under Roblox's. It has a row under the band.
		each = function()
			local now = raised and label.visibleField
			if now ~= told then
				told = now
				paused:padTop(if now then 4 else -40)
				corner:invalidateHierarchy()
			end
		end,
	}
end

-- A computer's: the button is new, and has a row over the box while there is no band.
local function computerParts(corner: any): Control
	local button = menuButton()
	local box = corner:find("waves/editor")
	local place = corner:getCell(box)
	local both = Table.new()
	both:top():left()
	local row = both:table(Styles.black6):size(WIDTH, Band.HEIGHT):left():visibleBoolp(shown):get()
	local own = row:add():grow()
	both:row()
	both:image():height(EDGE):width(WIDTH):left():color(Pal.gray):visibleBoolp(shown)
	both:row()
	local under = both:add():top():left()
	return {
		control = button,
		raise = function()
			place:setElement(box)
		end,
		lower = function()
			under:setElement(box)
			own:setElement(button)
			place:setElement(both)
		end,
		each = function() end,
	}
end

function Band.add()
	local hud = Vars.ui.hudGroup
	local corner = hud:find("overlaymarker")
	-- What counts the frames is beside the box, seen or not. Where that is higher, the box would be in the middle of the row.
	corner:getCell(corner:find("waves/editor")):top()
	local own = if Vars.mobile then phoneParts(corner) else computerParts(corner)
	if not Vars.mobile then
		own.lower()
	end
	local items = Vars.ui.hudfrag.coreItems.parent
	local bar, before, first, second
	hud:fill(function(band: any)
		band.name = "band"
		band:top():left():visible(function(): boolean
			return raised and (Vars.mobile or shown())
		end)
		-- Nothing is built nor shot at through it.
		bar = band:table(Tex.paneRight):touchable(Touchable.enabled)
		local into = bar:get()
		into:margin(0):left()
		before = into:add()
		first = into:add():growY()
		second = into:add()
		into:add():grow()
		into:row()
		into:image():color(Pal.gray):height(EDGE):growX():colspan(4)
	end)
	parts = {
		bar = bar,
		before = before,
		first = first,
		second = second,
		own = own,
		below = { corner, hud:find("coreinfo"), hud:find("paused"), hud:find("pause-disabled") },
		corner = hud:find("minimap/position"),
		map = hud:find("minimap"),
		items = items,
		itemsCell = items.parent:getCell(items),
	}
	raised, joined, across, down, up = false, false, 0, 0, 0
	lead, wide, high = 0, 0, 0
end

-- The items go into the band, so many beside each other, or back to where upstream has them.
local function join(it: Parts, columns: number?)
	local display = Vars.ui.hudfrag.coreItems
	display.across = columns
	display:rebuild()
	if columns ~= nil then
		it.second:setElement(it.items)
	else
		it.itemsCell:setElement(it.items)
	end
	joined, across = columns ~= nil, columns or 0
end

function Band.fit()
	local it = parts
	if it == nil or Vars.state:isMenu() then
		return
	end
	local scene, unit = Core.scene, Scl.scl(1)
	local left, top = scene.marginLeft, scene.marginTop
	local edge = scene:getWidth() - scene.marginRight
	local from, to = Core.graphics:getTopBar()
	-- What the menu's button, or a phone's five, take. A phone's have the band's edge at their right already.
	local control = it.own.control
	local own = control:getPrefWidth() - (if Vars.mobile then EDGE * unit else 0)
	local tall = if Vars.mobile then control:getPrefHeight() else Band.HEIGHT * unit
	local begins = if from ~= nil then math.max(from, left) + GAP * unit else 0
	local ends = if to ~= nil then math.min(to, edge) else 0
	local fits = from ~= nil and top >= tall + EDGE * unit and begins + own + EDGE * unit <= ends
	if fits ~= raised then
		raised = fits
		if fits then
			it.own.raise()
			it.first:setElement(control)
		else
			if joined then
				join(it, nil)
			end
			it.own.lower()
		end
		it.corner:invalidateHierarchy()
	end

	-- The map goes up if Roblox has nothing over it and the band's buttons end before it.
	local lift, room = 0, ends
	if raised and it.corner.visibleField then
		local before = edge - it.map:getPrefWidth()
		if to :: number >= edge - 1 and begins + own + 2 * GAP * unit <= before then
			lift, room = top, before
		end
	end

	local columns: number? = nil
	local display = Vars.ui.hudfrag.coreItems
	local count = display.usedItems.size
	if raised and not Vars.mobile then
		local most = math.floor((room - begins - own - 3 * GAP * unit) / (ITEM * unit))
		if most >= FEWEST and math.ceil(count / most) <= ROWS then
			-- Two rows are as high as the bar. A few items need one.
			columns = math.clamp(math.ceil(count / 2), math.min(4, most), most)
		end
	end
	if columns ~= (if joined then across else nil) then
		join(it, columns)
	end

	-- How large the band is.
	local seen = joined and count > 0 and not it.items:isCollapsed()
	local nowLead = begins - left
	-- A cell of no width is as wide as what is in it, seen or not.
	local nowWide = if seen then display:getPrefWidth() else 1
	local nowHigh = if seen then math.max(top, display:getPrefHeight() + 2 * EDGE * unit) else top
	if raised and (nowLead ~= lead or nowWide ~= wide or nowHigh ~= high) then
		lead, wide, high = nowLead, nowWide, nowHigh
		it.before:width(lead / unit)
		it.second:width(wide / unit):padLeft(if seen then GAP else 0):padRight(if seen then GAP else 0)
		it.bar:height(high / unit):minWidth(WIDTH):padTop(-top / unit)
		it.bar:get():invalidateHierarchy()
	end

	local nowDown = if raised then nowHigh - top else 0
	if nowDown ~= down then
		down = nowDown
		for _, one in it.below do
			one:marginTop(down / unit)
			one:invalidateHierarchy()
		end
	end
	if lift ~= up then
		up = lift
		it.corner:marginTop(-lift / unit)
		it.corner:invalidateHierarchy()
	end
	it.own.each()
end

return Band
