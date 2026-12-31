--!strict
-- Rodustry: original file (GPL-3.0).
-- How soon the game answers a press, in frames of the screen: a button looks pressed in the very next one, a dialog that opens or closes begins to do
-- so in the same one and is done within a tenth of a second, and so is the loading screen (docs/lanes/snappy.md).
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local players = require("./players")
local Renderer = require("../../src/core/core/Renderer") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

-- In frames, 60 a second: what is seen of a dialog begins, and is whole or gone.
local SEEN, DONE = 1, 6
-- And for how many more a dialog that isn't seen any more is still there.
local GONE = 2
local DIALOGS = { "settings", "database", "about", "join", "custom", "load", "schematics", "research", "language" }

-- What each object on the screen looks like.
local function look(shown: clients.Shown): { [any]: string }
	local out = {}
	for _, object in clients.interface(shown.player) do
		local how = `{object.Position} {object.Size} {object.BackgroundTransparency} {object.BackgroundColor3}`
		if object.ClassName == "TextLabel" then
			how ..= ` {object.Text} {object.TextTransparency} {object.TextColor3}`
		elseif object.ClassName == "ImageLabel" then
			how ..= ` {object.ImageRectOffset} {object.ImageTransparency} {object.ImageColor3}`
		end
		out[object] = how
	end
	return out
end

-- Whether something on the screen changed.
local function differs(a: { [any]: string }, b: { [any]: string }): boolean
	for object, how in a do
		if b[object] ~= how then
			return true
		end
	end
	for object in b do
		if a[object] == nil then
			return true
		end
	end
	return false
end

-- Runs frames until done, and says how many that took.
local function frames(shown: clients.Shown, done: () -> boolean): number
	for i = 1, 60 do
		shown.frame(1)
		if done() then
			return i
		end
	end
	return math.huge
end

return keep({ Core, FileSystem, Renderer, Time, UI, Vars }, {
	["a dialog begins to show in the frame that opens it, and is whole in a tenth of a second, and so it goes"] = clients.playing(
		false,
		function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			for _, name in DIALOGS do
				local dialog = Vars.ui[name]
				local before = look(shown)
				dialog:show()
				shown.frame(SEEN)
				assert.truthy(dialog.color.a > 0.1, `{name} is clear in its first frame`)
				assert.truthy(differs(before, look(shown)), `nothing of {name} is on the screen`)
				local opened = SEEN
					+ frames(shown, function(): boolean
						return dialog.color.a >= 1 and dialog.actionsField.size == 0
					end)
				assert.truthy(opened <= DONE, `{name} takes {opened} frames to open`)
				shown.frame(10)
				before = look(shown)
				-- As a button does it, in the frame that hears the press. One that goes though nobody pressed anything leaves its first frame to what
				-- comes back behind it (Panes).
				shown.player.uis.InputBegan:fire(players.event("Keyboard", "LeftAlt"), false)
				dialog:hide()
				shown.frame(SEEN)
				shown.player.uis.InputEnded:fire(players.event("Keyboard", "LeftAlt"), false)
				assert.truthy(dialog.color.a < 0.9, `{name} doesn't begin to go`)
				assert.truthy(differs(before, look(shown)), `{name} looks as before`)
				local closed = SEEN + frames(shown, function(): boolean
					return dialog.color.a <= 0
				end)
				assert.truthy(closed <= DONE, `{name} takes {closed} frames to close`)
				-- What lies under it hears presses again.
				shown.frame(GONE)
				assert.equal(dialog:isShown(), false, name)
				shown.frame(10)
			end
		end
	),

	["a button looks pressed in the next frame, and what it opens begins to show as it is let go"] = clients.playing(
		false,
		function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			local settings, uis = Vars.ui.settings, shown.player.uis
			-- The pointer lies on it, which it shows already.
			shown.click("Settings")
			settings:hide()
			shown.frame(30)
			local before = look(shown)
			uis.InputBegan:fire(players.event("MouseButton1"), false)
			shown.frame(1)
			assert.truthy(differs(before, look(shown)), "it doesn't look pressed")
			assert.equal(settings:isShown(), false)
			uis.InputEnded:fire(players.event("MouseButton1"), false)
			shown.frame(1)
			assert.equal(settings:isShown(), true)
			assert.truthy(settings.color.a > 0.1, `{settings.color.a}`)
			settings:hide()
			shown.frame(30)
		end
	),

	["the interface hears a press before the rest of its frame, and has one turn in each"] = clients.playing(
		false,
		function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			local said: { string } = {}
			for _, name in { "logic", "control", "ui" } do
				local module = Vars[name]
				local update = module.update
				module.update = function(self: any)
					table.insert(said, name)
					update(self)
				end
			end
			local uis = shown.player.uis
			local function order(): string
				table.clear(said)
				shown.frame(1)
				return table.concat(said, " ")
			end
			assert.equal(order(), "logic control ui")
			uis.InputBegan:fire(players.event("MouseButton1"), false)
			assert.equal(order(), "ui logic control")
			assert.equal(order(), "logic control ui")
			uis.InputEnded:fire(players.event("MouseButton1"), false)
			assert.equal(order(), "ui logic control")
			-- What a key does is the game's as often as the interface's, so it changes nothing.
			uis.InputBegan:fire(players.event("Keyboard", "Semicolon"), false)
			assert.equal(order(), "logic control ui")
			uis.InputEnded:fire(players.event("Keyboard", "Semicolon"), false)
			assert.equal(order(), "logic control ui")
		end
	),

	["the loading screen is on in one frame, and gone soon after what it waits for"] = clients.playing(
		false,
		function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			local loading, before = Vars.ui.loadfrag, look(shown)
			loading:show()
			shown.frame(1)
			assert.truthy(differs(before, look(shown)), "it isn't there")
			loading:hide()
			local gone = frames(shown, function(): boolean
				return not loading:shown()
			end)
			assert.truthy(gone <= 10, `it takes {gone} frames`)
		end
	),
})
