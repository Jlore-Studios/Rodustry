--!strict
-- Rodustry: original file (GPL-3.0).
-- What the whole client has of Roblox's social side, and the lines that a place shows (roblox/client/Invites and Toasts).

local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local Effect = require("../../src/core/entities/Effect") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local PlayerListFragment = require("../../src/core/ui/fragments/PlayerListFragment") :: any
local players = require("./players")
local roblox: any = require("@lune/roblox")
local screens = require("./screens")
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local visiting = require("./visiting")

type Shown = visiting.Shown

-- The texts of an element's buttons.
local function texts(root: any): { string }
	local out = {}
	for _, button in screens.buttons(root) do
		if button.getText ~= nil then
			table.insert(out, button:getText())
		end
	end
	return out
end

local function has(root: any, text: string): boolean
	return table.find(texts(root), text) ~= nil
end

local HOST, INVITE = "Host Multiplayer Game", "Invite Friends"

local function menu(shown: Shown): any
	Vars.ui.paused:show()
	shown.frame(30)
	return Vars.ui.paused
end

local function list(shown: Shown): any
	Vars.ui.listfrag:toggle()
	shown.frame(5)
	return Vars.ui.hudGroup:find("playerlist") or Core.scene:find("playerlist")
end

local function press(shown: Shown, root: any)
	local button = root:find("invite")
	assert.equal(button:getText(), INVITE)
	button:fireClick()
	shown.frame(2)
end

local function invites(phone: boolean): (shown: Shown) -> ()
	return function(shown: Shown)
		local player = shown.player
		local paused = menu(shown)
		assert.equal(has(paused, INVITE), true)
		assert.equal(has(paused, HOST), false)
		for _, element in { paused:find("invite"), paused:find("back") } do
			local box = screens.boxOf(element)
			assert.truthy(box.bottom >= 0 and box.top <= Core.scene:getHeight() - 58)
		end
		press(shown, paused)
		assert.equal({ player.inviteAsked, player.prompted } :: any, { { "open" }, { {} } } :: any)

		-- With the place's text.
		player.launchData = "party:5"
		press(shown, paused)
		assert.equal(player.prompted[2], { LaunchData = "party:5" })
		paused:hide()
		shown.frame(30)

		-- Only their own window is theirs to tell of.
		table.clear(player.inviteAsked)
		local closed = player.world.services.SocialService.GameInvitePromptClosed
		closed:fire({}, {})
		assert.equal(player.inviteAsked, {})
		closed:fire(player.world.services.Players.LocalPlayer, {})
		assert.equal(player.inviteAsked, { "closed" })

		local all = list(shown)
		assert.equal(has(all, INVITE), true)
		press(shown, all)
		assert.equal(#player.prompted, 3)
		local size: screens.Size = {
			width = if phone then 667 else 911,
			height = if phone then 375 else 416,
			edges = { 0, 0, 0, 0 },
			fingers = phone,
		}
		assert.equal(screens.look(all, size), {})
		Vars.ui.listfrag:toggle()

		-- A server that has no answer: the window opens all the same. One that Roblox doesn't open is no fault of the game's.
		player.world.replicated.RodustryInvite.InvokeServer = function()
			error("gone", 0)
		end
		paused = menu(shown)
		press(shown, paused)
		assert.equal(player.prompted[4], {})
		player.world.services.SocialService.PromptGameInvite = function()
			error("not now", 0)
		end
		press(shown, paused)
		local warnings = player.world.warnings
		assert.truthy(string.find(warnings[#warnings], "not now", 1, true))
	end
end

local function none(shown: Shown)
	local paused = menu(shown)
	assert.equal(paused:find("invite"), nil)
	paused:hide()
	shown.frame(30)
	local all = list(shown)
	assert.equal(all:find("invite"), nil)
	Vars.ui.listfrag:toggle()
	assert.equal(shown.player.inviteAsked, {})
end

-- Where a line is, and what of the interface it could lie over.
local function lines(): { any }
	local out = {}
	for _, element in Core.scene.root:getChildren() do
		if element.name == "toasts" then
			for _, one in element:getChildren() do
				table.insert(out, one)
			end
		end
	end
	return out
end

local function told(phone: boolean): (shown: Shown) -> ()
	return function(shown: Shown)
		local events = shown.player.remotes.Events
		local function read(): { string }
			local out = {}
			for i, one in lines() do
				out[i] = one:getChildren():first():getText()
			end
			return out
		end
		assert.equal(read(), {})
		events:fire("told", "Clan points: [accent]+5[]")
		shown.frame(5)
		assert.equal(read(), { "Clan points: [accent]+5[]" })
		events:fire("told", "@ok")
		events:fire("told", "Three")
		events:fire("told", string.rep("many words ", 60))
		shown.frame(5)
		-- Three at once: the first is gone.
		local now = read()
		assert.equal({ #now, now[1], now[2] }, { 3, " @ok", "Three" })
		assert.equal({ #now[3], string.sub(now[3], -3) }, { 163, "..." })

		local scene = Core.scene
		for i, one in lines() do
			local box = screens.boxOf(one)
			assert.truthy(box.left >= 0 and box.right <= scene:getWidth())
			assert.truthy(box.top <= scene:getHeight() - scene.marginTop)
			assert.truthy(box.bottom > scene.marginBottom)
			for _, name in { "statustable", "minimap", "inputTable" } do
				local other = Vars.ui.hudGroup:find(name)
				if other ~= nil and other.visibleField and not (phone and name ~= "statustable") then
					local its = screens.boxOf(other)
					local apart = box.left >= its.right
						or box.right <= its.left
						or box.bottom >= its.top
						or box.top <= its.bottom
					assert.truthy(apart or its.right - its.left < 1, `{i} over {name}`)
				end
			end
			local items = Vars.ui.hudfrag.coreItems
			if items:getHeight() > 0 then
				assert.truthy(box.top <= screens.boxOf(items).bottom)
			end
			-- What is under it can be touched.
			local x, y = (box.left + box.right) / 2, (box.bottom + box.top) / 2
			local hit = scene:hit(x, y, true)
			assert.truthy(hit == nil or not (hit == one or hit:isDescendantOf(one)))
		end

		-- The short ones go, and then the long one.
		shown.frame(6 * 60)
		assert.equal(#read(), 1)
		shown.frame(7 * 60)
		assert.equal(#lines(), 0)
		assert.equal(scene:find("toasts"), nil)

		-- And with the world they came in.
		events:fire("told", "Bye.")
		shown.frame(5)
		assert.equal(#read(), 1)
		Vars.net.provider:lost("timeout")
		shown.frame(30)
		assert.equal(scene:find("toasts"), nil)
	end
end

-- Roblox's own menu.
local function ownMenu(shown: Shown)
	local player = shown.player
	-- Asked again until Roblox's scripts were there.
	assert.equal(player.coreAsked, 4)
	local reset = player.core.ResetButtonCallback.Event
	shown.frame(5)
	local function clears(): number
		local count = 0
		for _, intent in player.sent do
			count += if intent.type == "unitClear" or intent.call == "unitClear" then 1 else 0
		end
		return count
	end
	assert.equal({ Vars.player:dead(), clears() } :: { any }, { false, 0 } :: { any })
	reset:fire()
	assert.equal(clears(), 0)
	shown.frame(5)
	assert.equal(clears(), 1)

	local renderer = Vars.renderer
	player.world.services.GuiService.ReducedMotionEnabled = true
	Effect.shake(5, 60, Vars.player)
	assert.equal(renderer.shakeTime, 0)
	player.world.services.GuiService.ReducedMotionEnabled = false
	Effect.shake(5, 60, Vars.player)
	assert.equal(renderer.shakeTime, 60)
end

-- A console's player in a world.
local function gamepad(shown: Shown)
	local uis = shown.player.uis
	local function push(name: string)
		uis.InputBegan:fire(players.event("Gamepad1", name), false)
		shown.frame(3)
		uis.InputEnded:fire(players.event("Gamepad1", name), false)
		shown.frame(30)
	end
	shown.frame(5)
	assert.equal(Core.scene:hasDialog(), false)
	push("DPadLeft")
	-- What the buttons do, once, and all of it on the screen.
	local dialog = Core.scene:getDialog()
	assert.truthy(string.find(screens.sight(dialog), "Left stick: move", 1, true))
	assert.equal(screens.look(dialog, { width = 911, height = 416, edges = { 0, 0, 0, 0 }, fingers = false }), {})
	push("ButtonB")
	assert.equal(Core.scene:hasDialog(), false)
	push("ButtonX")
	assert.equal(Core.scene:hasDialog(), false)

	local unit = Vars.player.unit
	local x = unit.x
	uis.InputChanged:fire(players.event("Gamepad1", "Thumbstick1", 1, 0), false)
	shown.frame(30)
	assert.truthy(unit.x > x + 8)
	uis.InputChanged:fire(players.event("Gamepad1", "Thumbstick1", 0, 0), false)

	push("ButtonSelect")
	assert.equal(Vars.ui.paused:isShown(), true)
	push("ButtonB")
	assert.equal(Vars.ui.paused:isShown(), false)
end

-- What makes building with a gamepad quick: the D-pad, and a pointer that is drawn to what it is for.
local function quick(shown: Shown)
	local uis = shown.player.uis
	local function push(name: string, frames: number?)
		uis.InputBegan:fire(players.event("Gamepad1", name), false)
		shown.frame(3)
		uis.InputEnded:fire(players.event("Gamepad1", name), false)
		shown.frame(frames or 30)
	end
	local function stick(name: string, x: number, y: number, frames: number)
		uis.InputChanged:fire(players.event("Gamepad1", name, x, y), false)
		shown.frame(frames)
		uis.InputChanged:fire(players.event("Gamepad1", name, 0, 0), false)
		shown.frame(30)
	end
	local function middle(element: any): (number, number)
		local place = element:localToStageCoordinates(Vec2.new(element:getWidth() / 2, element:getHeight() / 2))
		return place.x, place.y
	end
	local function on(element: any): boolean
		local hit = Core.scene:hit(Core.input:mouseX(), Core.input:mouseY(), true)
		return hit ~= nil and (hit == element or hit:isDescendantOf(element))
	end
	shown.frame(5)
	push("ButtonX")
	push("ButtonB")
	assert.equal(Core.scene:hasDialog(), false)

	-- To the right is a block first, and then the one after it. Down is the next kind, with a block of it.
	local control, frag = Vars.control.input, Vars.ui.hudfrag.blockfrag
	assert.equal(control.block, nil)
	local blocks = frag:getUnlockedByCategory(frag.currentCategory)
	push("DPadRight")
	assert.equal(control.block, blocks:get(0))
	push("DPadRight")
	assert.equal(control.block, blocks:get(1))
	push("DPadLeft")
	assert.equal(control.block, blocks:get(0))
	local kind = frag.currentCategory
	push("DPadDown")
	assert.truthy(frag.currentCategory ~= kind and control.block.category == frag.currentCategory)
	push("DPadUp")
	assert.equal(frag.currentCategory, kind)
	-- With Y it is the map, and there without.
	assert.equal(Vars.ui.minimapfrag:shown(), false)
	uis.InputBegan:fire(players.event("Gamepad1", "ButtonY"), false)
	push("DPadUp")
	uis.InputEnded:fire(players.event("Gamepad1", "ButtonY"), false)
	assert.equal(Vars.ui.minimapfrag:shown(), true)
	push("DPadUp")
	assert.equal(Vars.ui.minimapfrag:shown(), false)

	-- With a block in hand the pointer comes to rest in the middle of a tile.
	control.block = Vars.content:block("conveyor")
	stick("Thumbstick2", 0.7, 0.45, 9)
	local x, y = Core.input:mouseX(), Core.input:mouseY()
	local tile = Core.camera:project(control:tileX(x) * Vars.tilesize, control:tileY(y) * Vars.tilesize)
	assert.truthy(math.abs(tile.x - x) <= 1.5 and math.abs(tile.y - y) <= 1.5, `{x}, {y} isn't {tile.x}, {tile.y}`)
	control.block = nil

	-- In a menu the D-pad goes from button to button, and the first press of A is of the one it goes to.
	push("ButtonSelect")
	assert.equal(Vars.ui.paused:isShown(), true)
	local dialog = Core.scene:getDialog()
	local all = {}
	for _, element in screens.buttons(dialog) do
		if element.isChecked ~= nil then
			table.insert(all, element)
		end
	end
	assert.truthy(#all >= 2)
	push("DPadUp")
	push("DPadUp")
	push("DPadUp")
	push("DPadUp")
	push("DPadUp")
	local function which(): number
		for i, element in all do
			if on(element) then
				return i
			end
		end
		return 0
	end
	local top = which()
	assert.truthy(top > 0)
	local topX, topY = middle(all[top])
	assert.truthy(math.abs(topX - Core.input:mouseX()) <= 2 and math.abs(topY - Core.input:mouseY()) <= 2)
	push("DPadDown")
	local below = which()
	assert.truthy(below > 0 and below ~= top)
	local _, belowY = middle(all[below])
	assert.truthy(belowY < topY)

	-- A little beside a button, and slowly: the pointer is drawn into it.
	push("DPadUp")
	local mouse = shown.player
	local left = topX - all[top]:getWidth() / 2 - 14
	mouse.mouse = roblox.Vector2.new(left, Core.graphics:getHeight() - topY)
	uis.InputChanged:fire(players.event("MouseMovement"), false)
	shown.frame(30)
	-- Not that of a mouse.
	assert.equal({ Core.input:mouseX(), which() }, { math.round(left), 0 })
	stick("Thumbstick2", 0.35, 0, 12)
	assert.equal(which(), top)
	push("ButtonB")
	assert.equal(Core.scene:hasDialog(), false)

	-- The left stick moves the view over the tree of the research, and no pointer.
	Vars.ui.research:show()
	shown.frame(30)
	local tree = Vars.ui.research.view
	local panX = tree.panX
	x = Core.input:mouseX()
	stick("Thumbstick1", 0.7, 0, 5)
	assert.truthy(tree.panX < panX)
	assert.equal(Core.input:mouseX(), x)
	push("ButtonB")
	assert.equal(Core.scene:hasDialog(), false)
end

return keep({ Core, Vars, FileSystem, PlayerListFragment }, {
	["who has only a gamepad reads what its buttons do, moves, and gets into the menu and back"] = visiting.playing(
		false,
		false,
		gamepad,
		nil,
		nil,
		function(player: any)
			player.uis.PreferredInput = roblox.Enum.PreferredInput.Gamepad
			player.uis.MouseEnabled, player.uis.KeyboardEnabled = false, false
		end
	),
	["a gamepad's D-pad chooses the block and goes through the menus, and its pointer rests on what it is for"] = visiting.playing(
		false,
		false,
		quick,
		nil,
		nil,
		function(player: any)
			player.uis.PreferredInput = roblox.Enum.PreferredInput.Gamepad
		end
	),
	["Roblox's own menu gives a new unit, and calms the view"] = visiting.playing(
		false,
		false,
		ownMenu,
		nil,
		nil,
		function(player: any)
			player.coreLate = 3
		end
	),
	["who can invite friends has a button for it, at a computer"] = visiting.playing(false, true, invites(false)),
	["who can invite friends has a button for it, on a phone"] = visiting.playing(true, true, invites(true)),
	["who can't invite has no button"] = visiting.playing(false, false, none),
	["a place that leaves it out has no button"] = visiting.playing(true, true, none, { "settings", "quit" }),
	["a line that the place tells goes away by itself, at a computer"] = visiting.playing(false, true, told(false)),
	["a line that the place tells goes away by itself, on a phone"] = visiting.playing(true, true, told(true)),
})
