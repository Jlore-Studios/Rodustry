--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/frame/input.luau measures: a real DesktopInput and MobileInput in tools/frame's busy world, whose own is a
-- stand-in, in the states that a player can be in. The interface around them is a stand-in. It prints as it loads.
local busyworld = require("../../tests/roblox/busyworld")
local BuildPlan: any = require("../../src/core/entities/units/BuildPlan")
local Core: any = require("../../src/core/arc/Core")
local DesktopInput: any = require("../../src/core/input/DesktopInput")
local MobileInput: any = require("../../src/core/input/MobileInput")
local MockInput: any = require("../../src/core/arc/mock/MockInput")
local PlaceMode: any = require("../../src/core/input/PlaceMode")
local Player: any = require("../../src/core/entities/Player")
local Settings = require("../../src/core/arc/Settings")
local Team = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")

local FRAMES = 120
local WIDTH, HEIGHT, SCALE = 1920, 1080, 4
-- Where the player is, and the camera's middle.
local X, Y = 45 * 8, 38 * 8
local busy = busyworld.new(60, WIDTH, HEIGHT)

local function no(): boolean
	return false
end
local hidden = { shown = no, isShown = no }
Core.settings = Settings.new()
Core.scene = {
	hasMouse = no,
	hasField = no,
	hasDialog = no,
	hasKeyboard = no,
	hasScroll = no,
	getKeyboardFocus = function() end,
}
Core.graphics.cursor = function() end
Core.graphics.restoreCursor = function() end
for _, name in { "chatfrag", "consolefrag", "minimapfrag", "listfrag", "hudfrag" } do
	Vars.ui[name] = hidden
end

local pointer = MockInput.new()
local mouseX, mouseY = 0, 0
function pointer.mouseX(): number
	return mouseX
end
function pointer.mouseY(): number
	return mouseY
end
Core.input = pointer

local player = Player.create()
player.team = Team.sharded
player:add()
Vars.player = player
local own = Vars.content:unit("alpha"):spawn(Team.sharded, X, Y)
player:setUnit(own)
player:set(X, Y)

local states: { { name: string, set: (on: any) -> () } } = {
	{ name = "looks around", set = function() end },
	{
		name = "a line of belts",
		set = function(on)
			on.block = Vars.content:block("conveyor")
			on.mode = PlaceMode.placing
			on.lineMode = true
			on.lineStartX, on.lineStartY, on.selectX, on.selectY = 15, 47, 15, 47
			on:updateLine(15, 47, 74, 47)
		end,
	},
	{
		name = "400 plans in hand",
		set = function(on)
			-- useSchematic's: where the mouse had it
			on.schematicX, on.schematicY = X // 8, Y // 8
			for i = 0, 399 do
				on.selectPlans:add(BuildPlan.new(35 + i % 20, 27 + i // 20, i % 4, Vars.content:block("conveyor")))
			end
		end,
	},
	{
		name = "400 plans to build",
		set = function()
			for i = 0, 399 do
				own.plans:addLast(BuildPlan.new(35 + i % 20, 27 + i // 20, i % 4, Vars.content:block("conveyor")))
			end
			own.updateBuilding = false
		end,
	},
	{
		name = "60 units commanded",
		set = function(on)
			on.commandMode = true
			for _, unit in require("../../src/core/gen/Groups").unit do
				if (unit :: any).team == Team.sharded and unit ~= own and on.selectedUnits.size < 60 then
					on.selectedUnits:add(unit)
				end
			end
		end,
	},
	{
		name = "an area to break",
		set = function(on)
			on.mode = PlaceMode.breaking
			on.lineStartX, on.lineStartY = 20, 30
			on.selectX, on.selectY = 20, 30
		end,
	},
}

for _, kind in { { "desktop", DesktopInput }, { "phone", MobileInput } } :: { any } do
	Vars.mobile = kind[1] == "phone"
	for _, state in states do
		local on = kind[2].new()
		Vars.control.input = on
		own.plans:clear()
		busyworld.look(X, Y, SCALE)
		state.set(on)
		local update, draw, commands = 0, 0, 0
		for i = 1, FRAMES do
			-- Here and there around the middle: a schematic follows it.
			mouseX, mouseY = 960 + i % 8 * 8, 540 + i % 5 * 8
			busyworld.look(X, Y, SCALE)
			local start = os.clock()
			on:update()
			update += os.clock() - start
			busy.list:begin()
			start = os.clock()
			on:drawOtherBuildPlans()
			on:drawBuildPlans()
			on:drawBottom()
			on:drawTop()
			on:drawUnitSelection()
			on:drawOverSelect()
			on:drawCommanded()
			draw += os.clock() - start
			commands += busy.list.count
			busy.list:finish()
		end
		print(
			string.format(
				"%-8s %-20s update %6.3f ms  draw %6.3f ms  %5d commands",
				kind[1],
				state.name,
				update / FRAMES * 1000,
				draw / FRAMES * 1000,
				commands // FRAMES
			)
		)
	end
end
busy.close()

return nil
