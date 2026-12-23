--!strict
-- Rodustry: original file (GPL-3.0).
-- What InputHandler's remote methods refuse in a hosted game. What they do otherwise is held to Java's in
-- tests/core/ai/ControllerVectors.spec.luau. The texts are upstream's ValidateExceptions. Where the server's admins
-- would decide (Administration, which isn't ported), a method must say so and change nothing.

local assert = require("../../assert")
local InputHandler = require("../../../src/core/input/InputHandler")
local ItemStack = require("../../../src/core/type/ItemStack")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local ADMINS = "netServer.admins"

local function never()
	error("a refused call went on")
end

-- A player, their unit and a building of theirs, as far as the methods look before they are refused.
local function people(amount: number): (any, any)
	local stack = ItemStack.new()
	stack.amount = amount
	local unit: any = {
		team = Team.sharded,
		stack = stack,
		payloads = {
			isEmpty = function()
				return false
			end,
		},
		components = { UnitComp = true, PayloadComp = true },
		x = 0,
		y = 0,
		within = function()
			return true
		end,
		isAI = function()
			return true
		end,
		isGrounded = function()
			return true
		end,
		canPickup = never,
		clearItem = never,
		remove = never,
	}
	local player: any = {
		team = Team.sharded,
		unit = function()
			return unit
		end,
		dead = function()
			return false
		end,
		within = function()
			return true
		end,
		bestCore = function()
			return nil
		end,
		clearUnit = never,
		setUnit = never,
		coloredName = never,
	}
	return player, unit
end

local function building(interactable: boolean): any
	return {
		team = Team.sharded,
		block = { size = 1, unitMoveBreakable = false },
		items = {},
		x = 0,
		y = 0,
		rotation = 0,
		interactable = function()
			return interactable
		end,
		isInteractable = function()
			return interactable
		end,
		allowDeposit = function()
			return true
		end,
		within = function()
			return true
		end,
		canControlSelect = never,
		updateLastAccess = never,
		configured = never,
		getPayload = never,
		acceptStack = never,
	}
end

-- Runs a test as the server of a hosted game.
local function hosted(test: () -> ())
	return function()
		Vars.init()
		local net, possession = Vars.net, Vars.state.rules.possessionAllowed
		Vars.net = setmetatable({ serverField = true, activeField = true }, getmetatable(net :: any)) :: any
		local ok, err = pcall(test)
		Vars.net, Vars.state.rules.possessionAllowed = net, possession
		if not ok then
			error(err, 0)
		end
	end
end

local function refuses(text: string, call: () -> ())
	assert.errors(call, text, text)
end

return {
	["a server refuses what a player can't reach, in upstream's words"] = hosted(function()
		local player, unit = people(5)
		local far = building(false)
		-- which asks whether it may touch the building before anything else, and only returns
		InputHandler.requestItem(player, far, nil, 1)
		refuses("ValidateException: Player cannot transfer an item.", function()
			InputHandler.transferInventory(player, far)
		end)
		refuses("ValidateException: Player cannot rotate a block.", function()
			InputHandler.rotateBlock(player, far, true)
		end)
		refuses("ValidateException: building is null", function()
			InputHandler.tileConfig(player, nil, 1)
		end)
		Vars.state.rules.possessionAllowed = false
		refuses("ValidateException: Player cannot control a building.", function()
			InputHandler.buildingControlSelect(player, building(true))
		end)
		refuses("ValidateException: Player cannot control a unit.", function()
			InputHandler.unitControl(player, unit)
		end)
	end),

	["a server refuses to move items a unit doesn't have"] = hosted(function()
		local player = people(0)
		refuses("ValidateException: Player cannot transfer an item.", function()
			InputHandler.transferInventory(player, building(true))
		end)
		refuses("ValidateException: Player cannot drop an item.", function()
			InputHandler.dropItem(player, 0)
		end)
	end),

	["what a server's admins decide is not yet ported, and nothing happens"] = hosted(function()
		local player, unit = people(5)
		local near = building(true)
		Vars.state.rules.possessionAllowed = true
		local calls: { [string]: () -> () } = {
			deletePlans = function()
				InputHandler.deletePlans(player, {})
			end,
			pingLocation = function()
				InputHandler.pingLocation(player, 1, 2, "here")
			end,
			commandUnits = function()
				InputHandler.commandUnits(player, { 1 }, nil, nil, nil, false, true)
			end,
			setUnitCommand = function()
				InputHandler.setUnitCommand(player, { 1 }, {} :: any)
			end,
			setUnitStance = function()
				InputHandler.setUnitStance(player, { 1 }, {} :: any, true)
			end,
			commandBuilding = function()
				InputHandler.commandBuilding(player, { 1 }, { x = 0, y = 0 } :: any)
			end,
			requestItem = function()
				InputHandler.requestItem(player, near, nil, 1)
			end,
			transferInventory = function()
				InputHandler.transferInventory(player, near)
			end,
			requestBuildPayload = function()
				InputHandler.requestBuildPayload(player, near)
			end,
			requestDropPayload = function()
				InputHandler.requestDropPayload(player, 1, 2)
			end,
			rotateBlock = function()
				InputHandler.rotateBlock(player, near, true)
			end,
			buildingControlSelect = function()
				InputHandler.buildingControlSelect(player, near)
			end,
			unitControl = function()
				InputHandler.unitControl(player, unit)
			end,
			unitClear = function()
				InputHandler.unitClear(player)
			end,
		}
		for name, call in calls do
			local ok, err = pcall(call)
			assert.equal(ok, false, name)
			assert.truthy(string.find(tostring(err), "not yet ported", 1, true) ~= nil, `{name}: {err}`)
			assert.truthy(string.find(tostring(err), ADMINS, 1, true) ~= nil, `{name}: {err}`)
		end
		assert.errors(function()
			InputHandler.tileConfig(player, near, 1)
		end, "not yet ported")
		assert.equal(player.pingText, nil)
		assert.equal(near.rotation, 0)
	end),
}
