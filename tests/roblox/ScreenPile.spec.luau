--!strict
-- Rodustry: original file (GPL-3.0).
-- How many objects the interface has in its ScreenGui. Roblox lays out all of it again when any one of them moves, comes, goes or hides, and those that
-- are hidden count as much as the others: the loading screen once left 19,500 of them, which took 26 ms at a time.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local players = require("./players")
local roblox = require("@lune/roblox")
local Vars = require("../../src/core/Vars") :: any

-- How many there may be at all, and of those hidden. Nothing bakes the menu's background here, so its floor and walls are some 3,000 of them, which are
-- hidden in a game.
local MOST, HIDDEN = 6000, 4000
-- How many go in a frame at most (Screen's GOES).
local GOES = 200

local tests = {}

local function guiOf(player: players.Player): any
	return (player.parent :: any):FindFirstChild("Rodustry")
end

-- All that is in the gui, how much of that isn't seen, and how many lie in no layer.
local function count(player: players.Player): (number, number, number)
	local all, hidden, loose = 0, 0, 0
	local function gather(parent: any, seen: boolean)
		for _, object in parent:GetChildren() do
			if object:IsA("GuiObject") then
				local shows = seen and object.Visible
				all += 1
				hidden += if shows then 0 else 1
				gather(object, shows)
			end
		end
	end
	local gui = guiOf(player)
	gather(gui, true)
	for _, object in gui:GetChildren() do
		loose += if object.Name == "Layer" then 0 else 1
	end
	return all, hidden, loose
end

local function check(player: players.Player, when: string)
	local all, hidden, loose = count(player)
	assert.equal(loose, 0, `in no layer, {when}`)
	assert.truthy(all <= MOST, `{all} objects {when}`)
	assert.truthy(hidden <= HIDDEN, `{hidden} hidden ones {when}`)
end

-- A large window, whose loading screen has the most.
local function wide(player: players.Player)
	player.camera.ViewportSize = roblox.Vector2.new(1920, 1080)
end

tests["the loading screen leaves nothing in the gui, and what it had goes by and by"] = clients.playing(
	false,
	function(shown)
		local player = shown.player
		local ScreenBackend = player.world.load("roblox/client/render/ScreenBackend")
		local destroy, leave = ScreenBackend.destroy, ScreenBackend.leave
		local gone, inside, left = 0, 0, 0
		ScreenBackend.destroy = function(self: any, sprite: any)
			gone += 1
			-- Each that goes while it is in the gui has all of that laid out.
			inside += if sprite.object:IsDescendantOf(guiOf(player)) then 1 else 0
			destroy(self, sprite)
		end
		ScreenBackend.leave = function(self: any)
			left += 1
			leave(self)
		end
		local most, frames = 0, 0
		repeat
			shown.frame(1)
			frames += 1
			most = math.max(most, (count(player)))
		until Vars.clientLoaded or frames > 1000
		assert.truthy(most > 5000, `the loading screen has {most}`)
		assert.equal({ left, inside }, { 0, 0 })

		gone = 0
		shown.frame(1)
		assert.equal(left, 1, "it leaves at once, as a whole")
		check(player, "in the first frame after it")
		local total, longest = gone, gone
		for _ = 1, most // GOES + 5 do
			gone = 0
			shown.frame(1)
			total += gone
			longest = math.max(longest, gone)
		end
		assert.truthy(longest <= GOES + 100, `{longest} went in a frame`)
		assert.truthy(total > 5000, `{total} of {most} went`)
		gone = 0
		shown.frame(30)
		assert.truthy(gone < 100, `{gone} more`)
		assert.truthy(inside < 100, `{inside} went in the gui`)
		check(player, "in the menu")
	end,
	wide
)

tests["neither does a dialog of the menu"] = clients.playing(false, function(shown)
	shown.load()
	shown.frame(60)
	for _, name in { "settings", "database", "about", "settings" } do
		Vars.ui[name]:show()
		shown.frame(40)
		Vars.ui[name]:hide()
		shown.frame(40)
	end
	assert.equal(Core.scene:getDialog(), nil)
	check(shown.player, "after some dialogs")
end, wide)

tests["nor a game"] = ingame(function(shown)
	shown.frame(60)
	check(shown.player, "in a game")
	Vars.ui.settings:show()
	shown.frame(40)
	Vars.ui.settings:hide()
	shown.frame(40)
	check(shown.player, "after a dialog in a game")
end)

return keep({ Core, Vars }, tests)
