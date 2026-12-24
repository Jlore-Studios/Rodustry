--!strict
-- Rodustry: original file (GPL-3.0).
-- A phone's player can leave every screen, though Roblox's phones have no back key (roblox/client/WayOut), in the whole
-- client (screens.luau).
local assert = require("../assert")
local Call = require("../../src/core/gen/Call") :: any
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local MapObjectivesDialog = require("../../src/core/editor/MapObjectivesDialog") :: any
local Menus = require("../../src/core/ui/Menus") :: any
local Rules = require("../../src/core/game/Rules") :: any
local screens = require("./screens")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

-- What the client answers to a server's menus.
local function answers(run: (all: { number }) -> ())
	local choose, all = Call.menuChoose, {}
	Call.menuChoose = function(_player: any, _id: number, option: number)
		table.insert(all, option)
	end
	local ok, thrown = xpcall(run, debug.traceback, all)
	Call.menuChoose = choose
	if not ok then
		error(thrown, 0)
	end
end

local function nothing() end

tests["what a phone's back key closes has a Back button if it has no other"] = screens.playing("small", function(it)
	local root = Core.scene.root
	-- Opens something, and leaves it by its Back button.
	local function leave(open: () -> ())
		open()
		it.settle()
		assert.truthy(screens.top() ~= root)
		local back = screens.find("Back")
		assert.truthy(back ~= nil, "no way out")
		assert.equal(it.faults(), {})
		it.press(back)
		assert.truthy(screens.top() == root)
	end
	answers(function(all)
		leave(function()
			Menus.menu(3, "Shop", "Buy something?", { { "Copper", "Lead" }, { "Titanium" } })
		end)
		assert.equal(all, { -1 })
		leave(function()
			Menus.menu(3, "Shop", "Closed.", {})
		end)
		assert.equal(all, { -1, -1 })
		leave(function()
			Menus.followUpMenu(4, "Shop", "Buy something?", { { "Copper", "Lead" } })
		end)
		assert.equal(all, { -1, -1, -1 })
	end)
	leave(function()
		MapObjectivesDialog.showContentSelect(nil, nothing, function(): boolean
			return false
		end)
	end)
	leave(function()
		MapObjectivesDialog.showTeamSelect(nothing)
	end)

	-- One that has a button to close it gets no other.
	local function buttons(open: () -> ()): number
		open()
		it.settle()
		local top = screens.top()
		assert.truthy(top ~= root)
		local count = #screens.buttons(top)
		top:hide()
		it.settle()
		return count
	end
	assert.equal(
		buttons(function()
			Vars.ui:showInfo("Something to know.")
		end),
		1
	)
	assert.equal(
		buttons(function()
			Vars.ui:showErrorMessage("Something went wrong.")
		end),
		1
	)
end)

tests["a phone's menu button stays where a map hides the interface"] = screens.playing("phone", function(it)
	Vars.control:playMap(Vars.maps:all():first(), Rules.new())
	it.settle()
	assert.equal(Vars.state:isGame(), true)
	-- What `cutscene setHud 0` does in a world processor.
	Vars.control.input.logicHideHud = true
	it.settle()
	assert.equal(Vars.ui.hudfrag:shown(), false)
	it.press(Core.scene:find("mobile buttons"):find("menu"))
	assert.equal(Vars.ui.paused:isShown(), true)
	it.press(screens.find("Save & Quit"))
	it.press(screens.find("OK"))
	assert.equal(Vars.state:isMenu(), true)
end)

tests["at a computer nothing changes"] = screens.playing("window", function(it)
	Menus.menu(3, "Shop", "Buy something?", { { "Copper", "Lead" } })
	it.settle()
	assert.equal(#screens.buttons(screens.top()), 2)
end)

return keep({ Core, Vars, FileSystem }, tests)
