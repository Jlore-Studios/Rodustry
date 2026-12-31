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

-- The gui that a dialog is in, with how many objects it has.
local function own(element: any): (any, number)
	local pane = Core.scene.panes:find(element)
	local gui = pane.view.backend.gui
	local objects = 0
	for _, object in gui:GetDescendants() do
		objects += if object:IsA("GuiObject") then 1 else 0
	end
	return gui, objects
end

tests["a dialog has nothing of the ones before it, and what it shows no more goes by and by"] = ingame(function(shown)
	local ui = Vars.ui
	local player = shown.player
	local ScreenBackend = player.world.load("roblox/client/render/ScreenBackend")
	local create, destroy = ScreenBackend.create, ScreenBackend.destroy
	local made, gone = 0, 0
	ScreenBackend.create = function(self: any, look: any): any
		made += 1
		return create(self, look)
	end
	ScreenBackend.destroy = function(self: any, sprite: any)
		gone += 1
		destroy(self, sprite)
	end
	local first, alone = {}, {}
	for _, name in { "database", "settings", "about", "schematics" } do
		ui[name]:show()
		shown.frame(100)
		first[name], alone[name] = own(ui[name])
		ui[name]:hide()
		shown.frame(30)
	end
	-- Each has its own, so none has the letters and the pictures of another.
	assert.truthy(alone.schematics < 250, `{alone.schematics} objects`)
	assert.truthy(alone.settings < 300, `{alone.settings} objects`)
	made = 0
	for name, gui in first do
		ui[name]:show()
		shown.frame(20)
		assert.truthy(own(ui[name]) == gui, `{name} is where it was`)
		ui[name]:hide()
		shown.frame(30)
	end
	assert.equal(made, 0, "one that opens again makes nothing")

	-- A question is another dialog each time, and has what the last one did.
	local function ask(): any
		ui:showConfirm("@confirm", "@quit.confirm", function() end)
		shown.frame(20)
		local asked = Core.scene:getDialog()
		local gui = own(asked)
		asked:hide()
		shown.frame(30)
		return gui
	end
	local asked = ask()
	made = 0
	assert.truthy(ask() == asked)
	assert.equal(made, 0, "a question that is asked again makes nothing")

	-- A list that was scrolled to its end and back.
	ui.about:hide()
	ui.database:show()
	shown.frame(100)
	local pane: any = nil
	local function find(element: any)
		if element.scrollYField ~= nil and element.setScrollYForce ~= nil then
			pane = element
		end
		for _, child in element.children or {} do
			find(child)
		end
	end
	find(ui.database)
	local _, before = own(ui.database)
	for i = 1, 40 do
		pane:setScrollYForce(i * 40)
		shown.frame(1)
	end
	local _, scrolled = own(ui.database)
	assert.truthy(scrolled > before + 60, `{before} objects, {scrolled} once it was scrolled`)
	-- Its bar fades away first, and then it has shown the same for a second.
	for _ = 1, 200 do
		gone = 0
		shown.frame(1)
		assert.truthy(gone <= GOES, `{gone} went in a frame`)
	end
	-- Those that wait for the next frame that needs them.
	local waiting = 0
	local view = Core.scene.panes:find(ui.database).view
	local frames = { view.sprites }
	for _, slide in view.slides do
		table.insert(frames, slide.own)
	end
	for _, one in frames do
		for _, pool in one.order do
			waiting += #pool.slots - pool.used
		end
	end
	assert.truthy(waiting <= 60, `{waiting} sprites that aren't seen`)
	local _, after = own(ui.database)
	assert.truthy(after < scrolled, `{after} objects of {scrolled}`)
end)

return keep({ Core, Vars }, tests)
