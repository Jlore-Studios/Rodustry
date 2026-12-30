--!strict
-- Rodustry: original file (GPL-3.0).
-- The band at the top of the screen (roblox/client/Band): what stands in it, that nothing of it lies under Roblox's own buttons or
-- on something else, and what is there when Roblox doesn't say what is free.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameState = require("../../src/core/core/GameState") :: any
local keep = require("../keep")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local screens = require("./screens")
local Vars = require("../../src/core/Vars") :: any

type Shown = clients.Shown

local tests = {}

-- Roblox's top bar, and how far its own buttons go (the example in its docs).
local BAR, BUTTONS = 58, 164

local function apart(a: any, b: any): boolean
	return a.left >= b.right - 0.5 or a.right <= b.left + 0.5 or a.bottom >= b.top - 0.5 or a.top <= b.bottom + 0.5
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1
end

local function box(name: string): any
	-- The placing of blocks has a "menu" too.
	local hud = Vars.ui.hudGroup
	local band = hud:find("band")
	local element = band:find(name) or hud:find("overlaymarker"):find(name) or hud:find(name)
	assert.truthy(element ~= nil, name)
	return screens.boxOf(element)
end

-- A game in a window of that size, with what Roblox's buttons take at the left and at the right of its bar.
local function game(phone: boolean, width: number, height: number, test: (shown: Shown) -> ()): () -> ()
	return clients.playing(phone, function(shown: Shown)
		local player = shown.player
		player.camera.ViewportSize = roblox.Vector2.new(width, height)
		player.edges, player.bars, player.free = { 0, 0, 0, 0 }, { 0, BAR, 0, 0 }, { BUTTONS, 0 }
		shown.load()
		-- There is no core in it.
		Vars.state.rules.canGameOver = false
		Vars.ui.hudfrag.shownField = true
		Vars.state:set(GameState.State.playing)
		shown.frame(60)
		test(shown)
	end, function(player: players.Player)
		screens.letters(player)
		player.uis.GetStringForKeyCode = function(_self: any, key: any): string
			return if key.Name == "Backquote" then "`" else key.Name
		end
	end)
end

-- The core has had so many kinds of item.
local function items(shown: Shown, count: number)
	local display = Vars.ui.hudfrag.coreItems
	display.usedItems:clear()
	for i = 0, count - 1 do
		display.usedItems:add(Vars.content:item(i))
	end
	display:rebuild()
	shown.frame(5)
end

-- What is so in every window: the band is as high as Roblox's bar or higher, the box hangs from it, and nothing lies on anything.
local function whole(name: string)
	local scene = Core.scene
	local band = screens.boxOf(Vars.ui.hudGroup:find("band"):getChildren():first())
	local menu, status, map = box("menu"), box("statustable"), box("minimap")
	assert.truthy(near(band.left, 0) and near(band.top, scene:getHeight()), `{name}: the band is in the corner`)
	assert.truthy(band.top - band.bottom >= BAR - 0.5, `{name}: as high as Roblox's bar`)
	assert.truthy(menu.left >= BUTTONS, `{name}: the menu's button is beside Roblox's`)
	assert.truthy(menu.right <= band.right and menu.bottom >= band.bottom and menu.top <= band.top, `{name}: in it`)
	assert.truthy(near(status.left, 0) and near(status.top, band.bottom), `{name}: the box hangs from it`)
	assert.truthy(status.right <= band.right + 0.5, `{name}: no wider than it`)
	if not Vars.mobile then
		assert.truthy(near(map.top, scene:getHeight()) and near(map.right, scene:getWidth()), `{name}: the map's place`)
		assert.truthy(apart(map, band), `{name}: the map is free`)
		local display = Vars.ui.hudfrag.coreItems
		if display.usedItems.size > 0 then
			local its = screens.boxOf(display)
			assert.truthy(its.left >= menu.right and its.right <= band.right, `{name}: the items are in it`)
			assert.truthy(its.bottom >= band.bottom and its.top <= band.top, `{name}: all of their rows`)
		end
	end
end

for name, size in { wide = { 1920, 1080 }, window = { 1280, 720 }, low = { 1100, 500 } } do
	tests[`a computer's band has the menu and the core's items: {name}`] = game(
		false,
		size[1],
		size[2],
		function(shown: Shown)
			whole("empty")
			-- Without an item it ends with the box under it, or after the button if that is wider.
			local bare = screens.boxOf(Vars.ui.hudGroup:find("band"):getChildren():first())
			assert.truthy(bare.right <= math.max(box("statustable").right, box("menu").right) + 20)
			for _, count in { 1, 4, 5, 10, 16 } do
				items(shown, count)
				whole(`{count} items`)
			end
			-- Those that a player doesn't want to see leave no room behind.
			Core.settings:put("coreitems", false)
			shown.frame(30)
			whole("none shown")
			local none = screens.boxOf(Vars.ui.hudGroup:find("band"):getChildren():first())
			assert.truthy(none.right <= bare.right + 2 and near(none.bottom, bare.bottom))
			Core.settings:remove("coreitems")
		end
	)
end

for name, size in { phone = { 844, 390 }, upright = { 390, 844 } } do
	tests[`a phone's band has upstream's five buttons: {name}`] = game(true, size[1], size[2], function(shown: Shown)
		whole("playing")
		-- What counts the frames is in the box's row, seen or not, and may be higher than it.
		local counter = Vars.ui.hudGroup:find("fps/ping")
		counter:marginTop(200)
		counter:invalidateHierarchy()
		shown.frame(10)
		whole("beside what is higher")
		for _, button in { "menu", "flip", "schematics", "pause", "chat" } do
			local its = box(button)
			assert.truthy(its.left >= BUTTONS and its.right <= size[1] + 0.5 and its.top <= size[2] + 0.5, button)
		end
		-- They stay when the rest goes: the second brings it back.
		Vars.ui.hudfrag:toggleMenus()
		shown.frame(10)
		assert.truthy(Vars.ui.hudGroup:find("band").visibleField)
		assert.equal(Vars.ui.paused:isShown(), false)
	end)
end

tests["the band goes when Roblox has its bar for itself, and comes back"] = game(
	false,
	1280,
	720,
	function(shown: Shown)
		local player, hud = shown.player, Vars.ui.hudGroup
		items(shown, 10)
		whole("before")
		local function lowered(name: string)
			local under = Core.scene:getHeight() - BAR
			assert.equal(hud:find("band").visibleField, false)
			for _, one in { box("menu"), box("statustable"), box("minimap"), screens.boxOf(Vars.ui.hudfrag.coreItems) } do
				assert.truthy(one.top <= under + 0.5, name)
			end
			assert.truthy(near(box("menu").left, 0) and near(box("minimap").top, under), name)
			assert.truthy(apart(screens.boxOf(Vars.ui.hudfrag.coreItems), box("statustable")), name)
		end
		-- Roblox shows more there, or no longer says what is free.
		player.free = { 1200, 0 }
		shown.frame(60)
		lowered("no room")
		player.free = { BUTTONS, 0 }
		shown.frame(60)
		whole("again")
		player.free = nil
		shown.frame(60)
		lowered("not told")
		player.free = { BUTTONS, 0 }
		shown.frame(60)
		whole("told")
		-- Something of Roblox's at the right: the map stays under that, and the band ends before it.
		player.free = { BUTTONS, 200 }
		shown.frame(60)
		local band = screens.boxOf(hud:find("band"):getChildren():first())
		assert.truthy(band.right <= 1280 - 200)
		assert.truthy(near(box("minimap").top, Core.scene:getHeight() - BAR))
	end
)

tests["the band's button names the key under Escape, and that opens and closes the menu"] = game(
	false,
	1280,
	720,
	function(shown: Shown)
		local uis, paused = shown.player.uis, Vars.ui.paused
		local function key(name: string)
			uis.InputBegan:fire(players.event("Keyboard", name), false)
			shown.frame(2)
			uis.InputEnded:fire(players.event("Keyboard", name), false)
			shown.frame(60)
		end
		assert.truthy(shown.reads("Menu") and shown.reads("`"))
		assert.equal(shown.reads("MenuBackspace"), false)
		for _, name in { "Backquote", "Backspace" } do
			key(name)
			assert.equal(paused:isShown(), true, name)
			key(name)
			assert.equal(paused:isShown(), false, name)
		end
		-- Up there it can be clicked as anywhere else.
		shown.click("Menu")
		assert.equal(paused:isShown(), true)
		paused:hide()
		shown.frame(60)
		-- It goes with the rest of what is on the screen.
		Vars.ui.hudfrag:toggleMenus()
		shown.frame(60)
		assert.equal(shown.reads("Menu") or shown.reads("`"), false)
	end
)

return keep({ Core, Vars, FileSystem }, tests)
