--!strict
-- Rodustry: original file (GPL-3.0).
-- Looks at the whole client's screens as a player has them, on every size of screen, for what a program can see is wrong
-- (Screens.spec and its kin).
--
--   screens.playing("phone", function(it) ... end)      a test: the client with upstream's texts and maps, loaded
--   it.press(screens.find("Back"))                      a finger, or the mouse, on a button
--   it.faults()                                         what is wrong with what is on the screen now, a line each
local fs = require("@lune/fs")
local clients = require("./clients")
local ClickListener = require("../../src/core/arc/scene/event/ClickListener") :: any
local Collapser = require("../../src/core/arc/scene/ui/layout/Collapser") :: any
local Core = require("../../src/core/arc/Core") :: any
local Dialog = require("../../src/core/arc/scene/ui/Dialog") :: any
local files = require("../../tools/files/lib")
local GameFiles = require("./host").new().load("roblox/shared/GameFiles")
local Image = require("../../src/core/arc/scene/ui/Image") :: any
local Label = require("../../src/core/arc/scene/ui/Label") :: any
local Obj = require("../../src/core/java/Obj") :: any
local players = require("./players")
local roblox: any = require("@lune/roblox")
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local Slider = require("../../src/core/arc/scene/ui/Slider") :: any
local TextField = require("../../src/core/arc/scene/ui/TextField") :: any
local Touchable = require("../../src/core/arc/scene/event/Touchable") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any

local screens = {}

-- What more a test gives a player before their client starts, as the sprites' images (tools/sight/window.luau).
screens.dress = nil :: ((player: players.Player) -> ())?

-- Roblox's top bar.
local BAR = 58

-- A screen's size in points, and what its edges take: left, top, right, bottom.
export type Size = { width: number, height: number, edges: { number }, fingers: boolean }

screens.SIZES = {
	wide = { width = 1920, height = 1080, edges = { 0, 0, 0, 0 }, fingers = false },
	window = { width = 1280, height = 720, edges = { 0, 0, 0, 0 }, fingers = false },
	phone = { width = 852, height = 393, edges = { 59, 0, 59, 21 }, fingers = true },
	small = { width = 720, height = 360, edges = { 0, 0, 0, 0 }, fingers = true },
	-- The largest of them, whose units are as large as a phone's get.
	large = { width = 956, height = 440, edges = { 62, 0, 62, 21 }, fingers = true },
	tablet = { width = 1180, height = 820, edges = { 0, 0, 0, 20 }, fingers = true },
} :: { [string]: Size }

-- How wide Helvetica's letters are, in thousandths of an em, from the space on. Roblox's font isn't far from it.
local WIDTHS = {
	278,
	278,
	355,
	556,
	556,
	889,
	667,
	191,
	333,
	333,
	389,
	584,
	278,
	333,
	278,
	278,
	556,
	556,
	556,
	556,
	556,
	556,
	556,
	556,
	556,
	556,
	278,
	278,
	584,
	584,
	584,
	556,
	1015,
	667,
	667,
	722,
	722,
	667,
	611,
	778,
	722,
	278,
	500,
	667,
	556,
	833,
	722,
	778,
	667,
	778,
	722,
	667,
	611,
	722,
	667,
	944,
	667,
	667,
	611,
	278,
	278,
	278,
	469,
	556,
	333,
	556,
	556,
	500,
	556,
	556,
	278,
	556,
	556,
	222,
	222,
	500,
	222,
	833,
	556,
	556,
	556,
	556,
	333,
	500,
	278,
	556,
	500,
	722,
	500,
	500,
	500,
	334,
	260,
	334,
	584,
}

local all: { [string]: string }? = nil

-- Upstream's files, as tools/files packs them.
local function gameFiles(): { [string]: string }
	if all ~= nil then
		return all
	end
	local found: { [string]: string } = {}
	local function walk(folder: string)
		for _, name in fs.readDir(`{files.SOURCE}/{folder}`) do
			local path = folder .. name
			if fs.isDir(`{files.SOURCE}/{path}`) then
				walk(path .. "/")
			elseif
				GameFiles.forClients(path)
				and (
					string.match(path, "^bundles/") == nil
					or path == "bundles/bundle.properties"
					or path == "bundles/global.properties"
				)
			then
				found[path] = fs.readFile(`{files.SOURCE}/{path}`)
			end
		end
	end
	assert(fs.isDir(files.SOURCE), "no upstream/: sh tools/fetch-upstream.sh")
	walk("")
	for name, list in files.LISTS do
		found[name] = list(function(folder: string): { string }
			return fs.readDir(`{files.SOURCE}/{folder}`)
		end)
	end
	all = found
	return found
end

export type Screens = {
	shown: clients.Shown,
	size: Size,
	resize: (size: Size) -> (),
	faults: () -> { string },
	settle: () -> (),
	-- A finger, or the mouse, on the middle of an element, which a list moves into view.
	press: (element: any) -> (),
	-- A key of a computer, by its name in Roblox.
	key: (key: string) -> (),
	look: (root: any) -> { string },
}

local function name(element: any): string
	if element == nil then
		return "nothing"
	end
	local out = {}
	local function walk(one: any)
		if one.getText ~= nil then
			table.insert(out, `"{one:getText()}"`)
		elseif one.getChildren ~= nil then
			for _, child in one:getChildren() do
				walk(child)
			end
		elseif Obj.instanceOf(one, Image) then
			local drawable = one:getDrawable()
			local region = if drawable ~= nil and drawable.getRegion ~= nil then drawable:getRegion() else nil
			table.insert(out, if region ~= nil then tostring(region.name) else "an image")
		end
	end
	walk(element)
	local text = string.gsub(table.concat(out, " "), "\n", "\\n")
	text = if #text > 90 then string.sub(text, 1, 87) .. "..." else text

	return if type(element.name) == "string" then `{element.name} {text}` else text
end
screens.name = name

-- Its name and its value lie on it.
local function isSlider(element: any): boolean
	return Obj.instanceOf(element, Slider)
end
screens.isSlider = isSlider

local function touches(element: any): boolean
	return element.isChecked ~= nil or Obj.instanceOf(element, TextField) or isSlider(element)
end
screens.touches = touches

export type Box = { left: number, bottom: number, right: number, top: number }

local function boxOf(element: any): Box
	local low = element:localToStageCoordinates(Vec2.new(0, 0))
	local x, y = low.x, low.y
	local high = element:localToStageCoordinates(Vec2.new(element:getWidth(), element:getHeight()))
	return { left = x, bottom = y, right = high.x, top = high.y }
end
screens.boxOf = boxOf

local function cut(box: Box, by: Box): Box
	return {
		left = math.max(box.left, by.left),
		bottom = math.max(box.bottom, by.bottom),
		right = math.min(box.right, by.right),
		top = math.min(box.top, by.top),
	}
end

local function area(box: Box): number
	return math.max(0, box.right - box.left) * math.max(0, box.top - box.bottom)
end

local function written(box: Box): string
	return `{math.round(box.left)},{math.round(box.bottom)} to {math.round(box.right)},{math.round(box.top)}`
end

local function invisible(element: any): boolean
	return element.visibleField == false or element.color.a < 0.05
end

-- What the player has before them: the dialog that lies on top, or all of the screen.
function screens.top(): any
	local top = Core.scene.root
	-- What is loading lies over all of it.
	local loading = Vars.ui.loadfrag.table
	if not invisible(loading) then
		return loading
	end
	for _, child in Core.scene.root:getChildren() do
		if Obj.instanceOf(child, Dialog) and not invisible(child) then
			top = child
		end
	end
	return top
end

-- How far over an edge something may be: upstream's own layouts go a little over.
local NEAR = 4
-- The least of a list that is of use, if there is more in it.
local ROOM = 40

local function look(root: any, size: Size): { string }
	local out: { string } = {}
	local scene = Core.scene
	local screen: Box = {
		left = scene.marginLeft,
		bottom = scene.marginBottom,
		right = scene:getWidth() - scene.marginRight,
		top = scene:getHeight() - scene.marginTop,
	}
	local function tell(kind: string, element: any, more: string?)
		table.insert(
			out,
			`{kind}: {name(element)} at {written(boxOf(element))}{if more ~= nil then ", " .. more else ""}`
		)
	end
	local leaves: { { element: any, box: Box, pane: any } } = {}
	-- What lies over a list's end is no fault if the list moves on.
	local function moves(pane: any): boolean
		return pane ~= nil and (pane == Vars.ui.research.view or pane:isScrollY() or pane:isScrollX())
	end
	local function outside(box: Box, of: Box): boolean
		return box.left < of.left - NEAR
			or box.bottom < of.bottom - NEAR
			or box.right > of.right + NEAR
			or box.top > of.top + NEAR
	end
	-- What a list that doesn't move that way hides for good.
	local function hides(element: any, box: Box, pane: any)
		if pane == nil or pane == Vars.ui.research.view then
			return
		end
		local of = boxOf(pane)
		if
			(pane:isScrollingDisabledX() and (box.left < of.left - NEAR or box.right > of.right + NEAR))
			or (pane:isScrollingDisabledY() and (box.bottom < of.bottom - NEAR or box.top > of.top + NEAR))
		then
			tell("cut by its list", element, `of {written(of)}`)
		end
	end
	local function walk(element: any, clip: Box, pane: any, button: any)
		if invisible(element) then
			return
		end
		-- The tech tree is dragged about, as what is in a list is.
		if element == Vars.ui.research.view then
			pane = element
		end
		local box = boxOf(element)
		local seen = cut(box, clip)
		local hidden = seen.right - seen.left < 1 or seen.top - seen.bottom < 1
		if Obj.instanceOf(element, Label) and not Obj.instanceOf(element, TextField) then
			local text = element:getText()
			if text ~= "" then
				if string.find(text, "^[@$]%a") ~= nil or string.find(text, "%?%?%?[%w%.%-_]+%?%?%?") ~= nil then
					tell("a key", element)
				end
				local layout = element:getGlyphLayout()
				local wide, tall = box.right - box.left, box.top - box.bottom
				if element.ellipsis ~= nil then
					local was = element.ellipsis
					element.ellipsis = nil
					element.prefSizeInvalid = true
					if element:getPrefWidth() > wide + 1 then
						tell("cut off", element, `{math.round(element:getPrefWidth())} wide`)
					end
					element.ellipsis = was
					element.prefSizeInvalid = true
				elseif layout.width > wide + NEAR and not hidden then
					tell("too wide", element, `{math.round(layout.width)} wide`)
				end
				if layout.height > tall + NEAR and not hidden then
					tell("too tall", element, `{math.round(layout.height)} high`)
				end
				if not hidden and button == nil then
					-- What is seen of a text is its letters, not its box.
					table.insert(leaves, { element = element, box = seen, pane = pane })
				end
				if pane == nil and outside(box, screen) then
					tell("off the screen", element)
				end
				hides(element, box, pane)
			end
		end
		local off = element.touchableField == Touchable.disabled or (element.isDisabled ~= nil and element:isDisabled())
		if touches(element) and not hidden and not off then
			table.insert(leaves, { element = element, box = seen, pane = pane })
			if pane == nil and outside(box, screen) then
				tell("off the screen", element)
			end
			hides(element, box, pane)
			local x, y = (seen.left + seen.right) / 2, (seen.bottom + seen.top) / 2
			local hit = scene:hit(x, y, true)
			if
				(hit == nil or not (hit == element or hit:isDescendantOf(element)))
				and not (moves(pane) and hit ~= nil and not hit:isDescendantOf(pane))
			then
				tell("covered", element, `by {name(hit)}`)
			end
			if size.fingers and math.min(box.right - box.left, box.top - box.bottom) < 24 then
				tell("small", element)
			end
		end
		if Obj.instanceOf(element, ScrollPane) then
			local widget = element:getWidget()
			if widget ~= nil then
				local whole = boxOf(element)
				local within = cut(whole, clip)
				-- What a list around it can scroll to is all there.
				local shown = if moves(pane) then whole else within
				if
					shown.right - shown.left < math.min(ROOM, widget:getPrefWidth()) - NEAR
					or shown.top - shown.bottom < math.min(ROOM, widget:getPrefHeight()) - NEAR
				then
					tell("a list without room", element, `for {widget:getPrefWidth()}, {widget:getPrefHeight()}`)
				end
				walk(widget, within, element, button)
			end
			return
		end
		if Obj.instanceOf(element, Collapser) then
			if element:isCollapsed() then
				return
			end
			clip = seen
		end
		if element.getChildren ~= nil then
			for _, child in element:getChildren() do
				walk(child, clip, pane, if touches(element) then element else button)
			end
		end
	end
	walk(root, { left = -1e9, bottom = -1e9, right = 1e9, top = 1e9 }, nil, nil)
	-- Of two that lie on each other neither is in the other.
	for i, one in leaves do
		for n = i + 1, #leaves do
			local other = leaves[n]
			local both = cut(one.box, other.box)
			if
				not (isSlider(one.element) or isSlider(other.element))
				and not (one.pane ~= other.pane and (moves(one.pane) or moves(other.pane)))
				and area(both) > 0.3 * math.min(area(one.box), area(other.box))
				and not other.element:isDescendantOf(one.element)
				and not one.element:isDescendantOf(other.element)
			then
				tell("on top", other.element, `of {name(one.element)} at {written(one.box)}`)
			end
		end
	end
	return out
end

screens.look = look

-- What can be clicked in an element, as it is drawn.
function screens.buttons(root: any): { any }
	local out: { any } = {}
	local function walk(element: any)
		if
			invisible(element)
			or element.touchableField == Touchable.disabled
			or (Obj.instanceOf(element, Collapser) and element:isCollapsed())
		then
			return
		end
		local click = touches(element)
		if not click then
			for _, listener in element:getListeners() do
				click = click or (Obj.instanceOf(listener, ClickListener) and rawget(listener, "clicked") ~= nil)
			end
		end
		if click and not (element.isDisabled ~= nil and element:isDisabled()) then
			table.insert(out, element)
		end
		if element.getChildren ~= nil then
			for _, child in element:getChildren() do
				walk(child)
			end
		end
	end
	walk(root)
	return out
end

-- The last button of what lies on top with this text, or nil.
function screens.find(text: string): any
	local found = nil
	for _, button in screens.buttons(screens.top()) do
		if string.find(name(button), `"{text}"`, 1, true) ~= nil then
			found = button
		end
	end
	return found
end

-- All that a player sees of an element, to know whether something changed.
function screens.sight(root: any): string
	local out: { string } = {}
	local function walk(element: any)
		if invisible(element) then
			return
		end
		table.insert(
			out,
			`{math.round(element.x)} {math.round(element.y)} {math.round(element:getWidth())} {math.round(
				element:getHeight()
			)}`
		)
		if element.getText ~= nil then
			table.insert(out, element:getText())
		end
		if element.isChecked ~= nil then
			table.insert(out, tostring(element:isChecked()))
		end
		if element.getDrawable ~= nil then
			table.insert(out, tostring(element:getDrawable()))
		end
		if element.getChildren ~= nil then
			for _, child in element:getChildren() do
				walk(child)
			end
		end
	end
	walk(root)
	return table.concat(out, "\n")
end

-- Gives a player's client letters about as wide as Roblox's.
function screens.letters(player: players.Player)
	player.world.services.TextService.GetTextSize = function(_self: any, text: string, high: number): any
		local width = 0
		for _, code in utf8.codes(text) do
			width += WIDTHS[code - 31] or 600
		end
		return roblox.Vector2.new(width * high / 1200, high)
	end
end

function screens.playing(which: string | Size, test: (it: Screens) -> (), fingers: boolean?): () -> ()
	local size: Size = table.clone(if type(which) == "string" then screens.SIZES[which] else which) :: any
	if fingers ~= nil then
		size.fingers = fingers
	end
	return clients.playing(size.fingers, function(shown: clients.Shown)
		local player = shown.player
		local it: any = { shown = shown, size = size }
		function it.resize(to: Size)
			local edges = to.edges
			player.camera.ViewportSize =
				roblox.Vector2.new(to.width - edges[1] - edges[3], to.height - edges[2] - edges[4])
			player.edges, player.bars = edges, { 0, BAR, 0, 0 }
		end
		it.resize(size)
		shown.frame(1)
		repeat
			shown.frame(1)
		until Vars.maps ~= nil or Vars.clientLoaded
		-- Reading all the maps for their pictures takes half a minute.
		Vars.maps.createAllPreviews = function() end
		shown.load()
		shown.frame(30)
		function it.settle()
			shown.frame(10, 1 / 15)
		end
		-- What a list has further down is moved into view first.
		local function reveal(element: any)
			local pane = element.parent
			while pane ~= nil do
				if Obj.instanceOf(pane, ScrollPane) then
					local at = element:localToAscendantCoordinates(pane:getWidget(), Vec2.new(0, 0))
					pane:scrollTo(at.x, at.y, element:getWidth(), element:getHeight())
					pane:updateVisualScroll()
				end
				pane = pane.parent
			end
			shown.frame(1)
		end
		function it.press(element: any)
			reveal(element)
			local box = boxOf(element)
			local x, y = (box.left + box.right) / 2, Core.scene:getHeight() - (box.bottom + box.top) / 2
			local scene = Core.scene
			local event = players.event(
				if size.fingers then "Touch" else "MouseButton1",
				nil,
				-- Roblox tells a finger's place from the corner of what nothing covers.
				x - scene.marginLeft,
				y - scene.marginTop
			)
			player.mouse = roblox.Vector2.new(x, y)
			shown.frame(1)
			player.uis.InputBegan:fire(event, false)
			shown.frame(3)
			player.uis.InputEnded:fire(event, false)
			it.settle()
		end
		function it.key(key: string)
			local event = players.event("Keyboard", key)
			player.uis.InputBegan:fire(event, false)
			shown.frame(1)
			player.uis.InputEnded:fire(event, false)
			it.settle()
		end
		function it.faults(): { string }
			return look(screens.top(), size)
		end
		function it.look(root: any): { string }
			return look(root, size)
		end
		test(it)
	end, function(player: players.Player)
		player.files = gameFiles()
		screens.letters(player)
		if screens.dress ~= nil then
			screens.dress(player)
		end
	end)
end

return screens
