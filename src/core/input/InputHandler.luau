--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/InputHandler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the item transfers and payload calls of units; none of the input.

-- What players' input does, and the remote calls it makes. Here are the calls that units make on their own: mining,
-- carrying items to a building and carrying payloads. gen/Call runs them under the same names.
--
-- Partial (port/status.json): everything a player starts is missing. Sounds are nil (LICENSES.md) and play nothing, but
-- the random pitch Java draws for each is still drawn, so that Mathf.rand stays in step with Java's.
local EntityProcess = require("../entities/EntityProcess")
local Fx = require("../content/Fx")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local lazy = require("../java/lazy")

local InputHandler = {}

local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

local function isPayloadUnit(unit: any): boolean
	return EntityProcess.is(unit, "PayloadComp")
end

-- Sounds.payloadPickup's pitch.
local function drawPitch()
	Mathf.random(Num.f32(0.9), Num.f32(1.1))
end

-- Java's Mathf.clamp(amount / 3, 1, 8), in ints: how many items are seen to move.
local function shown(amount: number): number
	return Mathf.clampInt(Num.idiv(amount, 3), 1, 8)
end

function InputHandler.createItemTransfer(item: any, amount: number, x: number, y: number, to: any, done: (() -> ())?)
	Fx.itemTransfer:at(x, y, amount, item.color, to)
	if done ~= nil then
		Time.run(Fx.itemTransfer.lifetime, done)
	end
end

function InputHandler.transferItemEffect(item: any, x: number, y: number, to: any)
	if to == nil then
		return
	end
	InputHandler.createItemTransfer(item, 1, x, y, to, nil)
end

function InputHandler.takeItems(build: any, item: any, amount: number, to: any)
	if to == nil or build == nil then
		return
	end

	local removed = build:removeStack(item, math.min(to:maxAccepted(item), amount))
	if removed == 0 then
		return
	end

	to:addItem(item, removed)
	for j = 0, shown(removed) - 1 do
		Time.run(j * 3, function()
			InputHandler.transferItemEffect(item, build.x, build.y, to)
		end)
	end
end

function InputHandler.transferItemToUnit(item: any, x: number, y: number, to: any)
	if to == nil then
		return
	end
	InputHandler.createItemTransfer(item, 1, x, y, to, function()
		to:addItem(item)
	end)
end

function InputHandler.transferItemTo(unit: any, item: any, amount: number, x: number, y: number, build: any)
	if build == nil or build.items == nil or item == nil then
		return
	end

	if unit ~= nil and unit:item() == item then
		unit.stack.amount = math.max(unit.stack.amount - amount, 0)
	end

	for i = 0, shown(amount) - 1 do
		Time.run(i * 3, function()
			InputHandler.createItemTransfer(item, amount, x, y, build, function() end)
		end)
	end
	if amount > 0 then
		build:handleStack(item, amount, unit)
	end
end

function InputHandler.pickedUnitPayload(unit: any, target: any)
	if target ~= nil and isPayloadUnit(unit) then
		unit:pickup(target)
	elseif target ~= nil then
		target:remove()
	end
end

function InputHandler.pickedBuildPayload(unit: any, build: any, onGround: boolean)
	if build ~= nil and isPayloadUnit(unit) then
		if onGround then
			local BuildVisibility = (require :: any)("../world/meta/BuildVisibility")
			if
				build.block.buildVisibility ~= BuildVisibility.hidden
				and build:canPickup()
				and unit:canPickup(build)
			then
				unit:pickup(build)
			else
				drawPitch()
				Fx.unitPickup:at(build)
				build.tile:remove()
			end
		else
			local current = build:getPayload()
			if current ~= nil and unit:canPickupPayload(current) then
				local taken = build:takePayload()
				if taken ~= nil then
					drawPitch()
					unit:addPayload(taken)
					Fx.unitPickup:at(build)
				end
			end
		end
	elseif build ~= nil and onGround then
		drawPitch()
		Fx.unitPickup:at(build)
		build.tile:remove()
	end
end

function InputHandler.payloadDropped(unit: any, x: number, y: number)
	if isPayloadUnit(unit) then
		local prevx, prevy = unit.x, unit.y
		unit:set(x, y)
		unit:dropLastPayload()
		unit:set(prevx, prevy)
	end
end

function InputHandler.unitEnteredPayload(unit: any, build: any)
	if unit == nil or build == nil or unit.team ~= build.team then
		return
	end

	unit:remove()

	--reset the enter command
	local ai = unit.controller
	local CommandAI = (require :: any)("../ai/types/CommandAI")
	local UnitCommand = (require :: any)("../ai/UnitCommand")
	if CommandAI.instanceOf(ai) and ai.commandField == UnitCommand.enterPayloadCommand then
		ai:clearCommands()
		ai.commandField = UnitCommand.moveCommand
	end

	--clear removed state of unit so it can be synced
	if vars().net:client() then
		error("InputHandler: not yet ported (Vars.netClient)", 2)
	end

	local unitPay = (require :: any)("../world/blocks/payloads/UnitPayload").new(unit)

	if build:acceptPayload(build, unitPay) then
		Fx.unitDrop:at(build)
		build:handlePayload(build, unitPay)
	end
end

return InputHandler
