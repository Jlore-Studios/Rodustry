--!strict
-- Rodustry: original file (GPL-3.0).
-- How many objects the interface has in its ScreenGui. Roblox lays out all of it again when any one of them moves, comes, goes or hides, and those that
-- are hidden count as much as the others: the loading screen once left 19,500 of them, which took 26 ms at a time.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local LoadRenderer = require("../../src/core/graphics/LoadRenderer") :: any
local players = require("./players")
local roblox = require("@lune/roblox")
local Vars = require("../../src/core/Vars") :: any

-- How many there may be that Roblox lays out, and of those in one gui: in the menu, whose floor and walls nothing bakes here, some 3,200, and in a game.
local MENU, GAME = { 4000, 4000 }, { 600, 300 }
-- How many guis there may be, those that are off among them.
local GUIS = 45
-- And how many the loading screen has: some 1,500 where triangles are seen, too.
local LOADING = 1500
-- How many go in a frame at most (Screen's GOES).
local GOES = 45

local tests = {}

local function guiOf(player: players.Player): any
	return (player.parent :: any):FindFirstChild("Rodustry")
end

-- What Roblox lays out: all that is in the guis that are on, the most in one of them, and how many of all lie in no layer.
local function count(player: players.Player): (number, number, number)
	local all, most = 0, 0
	for _, gui in (player.parent :: any):GetChildren() do
		if gui.Name == "Rodustry" or gui.Name == "RodustryLayer" then
			local own = 0
			for _, object in gui:GetDescendants() do
				own += if object:IsA("GuiObject") then 1 else 0
			end
			if gui.Enabled then
				all += own
				most = math.max(most, own)
			end
		end
	end
	return all, most, #guiOf(player):GetChildren()
end

local function check(player: players.Player, when: string, limits: { number })
	local all, most, loose = count(player)
	assert.equal(loose, 0, `in no layer, {when}`)
	assert.truthy(all <= limits[1], `{all} objects {when}`)
	assert.truthy(most <= limits[2], `{most} in one gui {when}`)
	assert.truthy(#(player.parent :: any):GetChildren() <= GUIS, `{#(player.parent :: any):GetChildren()} guis {when}`)
end

-- A large window, whose loading screen has the most.
local function wide(player: players.Player)
	player.camera.ViewportSize = roblox.Vector2.new(1920, 1080)
end

tests["the loading screen has a gui of its own, which is off once it is over and goes by and by"] = clients.playing(
	false,
	function(shown)
		local player = shown.player
		-- With the lattice drawn as upstream does, there are thousands to clear.
		LoadRenderer.stripes = false
		local ScreenBackend = player.world.load("roblox/client/render/ScreenBackend")
		local passing: any = nil
		local function apart(): any
			return if passing ~= nil and passing.Parent ~= nil then passing else nil
		end
		local destroy, destroyLayer = ScreenBackend.destroy, ScreenBackend.destroyLayer
		local gone, early, rest = 0, 0, nil :: number?
		ScreenBackend.destroy = function(self: any, sprite: any)
			local gui = apart()
			if gui ~= nil and self.gui == gui then
				gone += 1
				-- It is laid out again as long as it is on.
				early += if gui.Enabled then 1 else 0
			end
			destroy(self, sprite)
		end
		ScreenBackend.destroyLayer = function(self: any)
			if self.gui == apart() then
				rest = #self.gui:GetDescendants()
			end
			destroyLayer(self)
		end
		local frames = 0
		repeat
			shown.frame(1)
			frames += 1
		until Vars.clientLoaded or frames > 1000
		for _, one in (player.parent :: any):GetChildren() do
			passing = if one.Name == ScreenBackend.LAYER then one else passing
		end
		local gui, own = apart(), guiOf(player)
		assert.truthy(#gui:GetChildren() > 5000, "it has thousands")
		assert.equal(
			{ gui.Enabled, gui.ScreenInsets, gui.ZIndexBehavior, gui.DisplayOrder, gui.ResetOnSpawn },
			{ true, own.ScreenInsets, own.ZIndexBehavior, own.DisplayOrder + 1, own.ResetOnSpawn } :: { any }
		)
		assert.equal(#own:GetChildren(), 0, "the interface's own has none of it")

		gone, early = 0, 0
		shown.frame(1)
		-- To take it out of the game by its parent took Roblox 3.7 seconds.
		assert.equal({ gui.Enabled, gui.Parent == own.Parent }, { false, true })
		check(player, "in the first frame after it", MENU)
		local had = #gui:GetChildren()
		for _ = 1, had // GOES + 5 do
			assert.equal(rest, nil, "not before it is empty")
			gone = 0
			shown.frame(1)
			assert.truthy(gone <= GOES, `{gone} went in a frame`)
			if apart() == nil then
				break
			end
		end
		assert.equal({ apart() == nil, early, rest or -1 }, { true, 0, 0 } :: { any })
		check(player, "in the menu", MENU)
	end,
	wide
)

tests["the loading screen itself has no thousands"] = clients.playing(false, function(shown)
	assert.truthy(LoadRenderer.stripes, "a host asks for it")
	local most, frames = 0, 0
	repeat
		shown.frame(1)
		frames += 1
		most = math.max(most, (count(shown.player)))
	until Vars.clientLoaded or frames > 1000
	assert.truthy(most > 100 and most <= LOADING, `{most} objects`)
end, wide)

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
	check(shown.player, "after some dialogs", MENU)
end, wide)

tests["nor a game"] = ingame(function(shown)
	shown.frame(60)
	check(shown.player, "in a game", GAME)
	Vars.ui.settings:show()
	shown.frame(40)
	Vars.ui.settings:hide()
	shown.frame(40)
	check(shown.player, "after a dialog in a game", GAME)
end)

return keep({ Core, Vars }, tests)
