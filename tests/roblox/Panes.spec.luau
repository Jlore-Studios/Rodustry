--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole client's interface in panes (src/view/Panes) beside the same with nothing kept: whatever a player opens, points at or
-- presses, what is on the screen once it rests is what upstream draws in every frame.
local assert = require("../assert")
local clients = require("./clients")
local collected = require("../collected")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Panes = require("../../src/view/Panes") :: any
local players = require("./players")
local roblox = require("@lune/roblox") :: any
local rounds = require("../../roblox/server/Rounds")
local serving = require("./serving")
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

-- Lune has no value for a property that wasn't set.
local function read(object: any, name: string): any
	local ok, value = pcall(function(): any
		return object[name]
	end)
	return if ok then value else nil
end

-- What is on the screen, one line for each sprite: its kind, its place, its size and what it shows. What is all clear isn't seen.
local function picture(player: players.Player): { string }
	local out = {}
	for _, object in clients.interface(player) do
		local text, image = read(object, "Text"), read(object, "Image")
		local clear = if text ~= nil
			then read(object, "TextTransparency")
			elseif image ~= nil then read(object, "ImageTransparency")
			else read(object, "BackgroundTransparency")
		if clear == nil or clear < 0.99 then
			table.insert(out, `{object.ClassName} {object.Position} {object.Size} {text or image or ""}`)
		end
	end
	table.sort(out)
	return out
end

-- What only one of them has.
local function differs(a: { string }, b: { string }): { string }
	local counts: { [string]: number } = {}
	for _, line in a do
		counts[line] = (counts[line] or 0) + 1
	end
	for _, line in b do
		counts[line] = (counts[line] or 0) - 1
	end
	local out = {}
	for line, count in counts do
		if count ~= 0 then
			table.insert(out, `{if count > 0 then "kept" else "whole"}: {line}`)
		end
	end
	table.sort(out)
	return out
end

-- How many layers are on the screen that show no pane of the scene. Nothing takes such a one off, kept or not.
local function strays(player: players.Player): number
	local shows: { [any]: boolean } = {}
	for _, pane in Core.scene.panes.panes do
		if pane.view ~= nil and pane.seen then
			shows[pane.view.backend.gui] = true
		end
	end
	local count = 0
	for _, object in (player.parent :: any):FindFirstChild("Rodustry"):GetChildren() do
		if object.Name == "Layer" and object.Visible and not shows[object] then
			count += 1
		end
	end
	return count
end

local function compare(shown: clients.Shown, label: string)
	-- No line of the chat goes between the two.
	local chat = Vars.ui.chatfrag
	if chat.fadetime > 0 then
		chat.fadetime = math.floor(chat.fadetime) + 0.9
	end
	-- A list that is made anew three times a second has its width the second time.
	shown.frame(30)
	local kept = picture(shown.player)
	assert.truthy(#kept > 0, label)
	assert.equal(strays(shown.player), 0, `layers of no pane: {label}`)
	Panes.KEEPS = false
	-- A field's cursor comes and goes.
	local without: { string }
	for _ = 1, 15 do
		shown.frame(3)
		without = differs(kept, picture(shown.player))
		if #without == 0 then
			break
		end
	end
	Panes.KEEPS = true
	assert.equal(without, {}, label)
	assert.equal(strays(shown.player), 0, `layers of no pane, with nothing kept: {label}`)
end

local function key(shown: clients.Shown, name: string)
	shown.player.uis.InputBegan:fire(players.event("Keyboard", name), false)
	shown.frame(2)
	shown.player.uis.InputEnded:fire(players.event("Keyboard", name), false)
end

local function point(shown: clients.Shown, x: number, y: number)
	shown.player.mouse = roblox.Vector2.new(x, y)
	shown.player.uis.InputChanged:fire(players.event("MouseMovement"), false)
	shown.frame(1)
end

return keep({ Core, FileSystem, Panes, Time, UI, Vars }, {
	["the menu and its dialogs"] = clients.playing(false, function(shown: clients.Shown)
		shown.load()
		-- Units that fly by are elsewhere in each frame.
		Vars.ui.menufrag.renderer.flyers = 0
		-- Until it has faded in.
		shown.frame(90)
		compare(shown, "the menu")
		for _, name in { "settings", "database", "schematics", "language" } do
			Vars.ui[name]:show()
			compare(shown, name)
			Vars.ui[name]:hide()
			compare(shown, `after {name}`)
		end
	end),

	["a game's interface"] = function()
		local by = table.unpack(serving.play(rounds, function(served: serving.Served): any
			served.ana.link:send({ type = "connectConfirm" })
			local fired = { served.take() }
			for i = 1, 60 do
				fired[i + 1] = served.tick()
			end
			return { fired }
		end))
		clients.playing(false, function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			Vars.ui.join:connect("roblox", Vars.port)
			shown.frame(5)
			for i, fired in by do
				serving.fire(shown.player, fired)
				shown.frame(if i == 1 then 5 else 1)
			end
			assert.equal(Vars.state:isGame(), true)
			compare(shown, "the game")
			local width, height = Core.graphics:getWidth(), Core.graphics:getHeight()
			point(shown, width - 200, height - 150)
			compare(shown, "over the block menu")
			for i = 1, 4 do
				key(shown, ({ "One", "Two", "Three", "Four" })[i])
				compare(shown, `key {i}`)
			end
			point(shown, width / 2, height / 2)
			compare(shown, "the block menu")
			-- As when something was unlocked: it is made anew, and the scene acted before the next frame. Nothing is left of the old one.
			local menu = picture(shown.player)
			Vars.ui.hudfrag.blockfrag:rebuild()
			Core.scene:act()
			shown.frame(30)
			assert.equal(differs(picture(shown.player), menu), {}, "a menu made anew")
			compare(shown, "a menu made anew")
			Vars.control.input.block = Vars.content:block("conveyor")
			compare(shown, "a block to build")
			Vars.control.input.block = nil
			compare(shown, "none")
			for _, name in { "settings", "database", "research", "planet", "schematics" } do
				Vars.ui[name]:show()
				compare(shown, name)
				Vars.ui[name]:hide()
				compare(shown, `after {name}`)
			end
			Vars.ui.chatfrag:addMessage("hello there")
			compare(shown, "a line of chat")
			Vars.ui.chatfrag:toggle()
			compare(shown, "chat")
			Vars.ui.chatfrag:toggle()
			Vars.ui.listfrag:toggle()
			compare(shown, "the list of players")
			Vars.ui.listfrag:toggle()
			Vars.ui.minimapfrag:toggle()
			compare(shown, "the map")
			Vars.ui.minimapfrag:toggle()
			compare(shown, "after the map")
			Vars.ui.hudfrag:toggleMenus()
			compare(shown, "no menus")
			Vars.ui.hudfrag:toggleMenus()
			compare(shown, "with menus")
			Vars.disableUI = true
			shown.frame(3)
			assert.equal(picture(shown.player), {})
			Vars.disableUI = false
			compare(shown, "after none at all")
			shown.player.camera.ViewportSize = roblox.Vector2.new(900, 500)
			compare(shown, "another window")
			Vars.ui.paused:show()
			compare(shown, "paused")
			Vars.ui.paused:hide()
			-- Once a world is left, nothing that was drawn of it is kept: what the lists had, and the images of the layers.
			point(shown, 450, 250)
			local held: any = setmetatable({}, { __mode = "k" })
			local function hold()
				for _, pane in Core.scene.panes.panes do
					if pane.view ~= nil and pane.holder.group == Vars.ui.hudGroup then
						held[pane.list], held[pane.spare], held[pane.view] = "a list", "a list", "a layer"
					end
				end
			end
			hold()
			Vars.logic:reset()
			compare(shown, "the menu again")
			collected()
			assert.equal(#Core.scene.panes.gone, 0)
			local left = {}
			for _, what in held do
				table.insert(left, what)
			end
			assert.equal(left, {})
		end)()
	end,
})
