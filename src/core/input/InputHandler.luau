--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/InputHandler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the remote methods on items, liquids and payloads that take no player.

-- What the game does with items, liquids and payloads when a unit, a processor or the server asks: the static methods
-- that upstream's @Remote annotation makes callable as Call.x(...) (src/core/gen/Call.luau).
--
-- Partial (port/status.json): these methods only. What a player asks for (requests, commands, rotating, configuring and
-- controlling a unit) and the handler itself (the input, the schematic and line placing) are not yet ported, and the
-- names are missing.
--
-- Sounds are nil (LICENSES.md) and play nothing. The random pitch Java draws for one is still drawn, so that Mathf.rand
-- stays in step with Java's.
local BuildVisibility = require("../world/meta/BuildVisibility")
local EntityProcess = require("../entities/EntityProcess")
local Fx = require("../content/Fx")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Sounds = require("../gen/Sounds")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local InputHandler = {}

-- Java's `unit instanceof Payloadc`.
local function carriesPayloads(unit: any): boolean
	return unit ~= nil and EntityProcess.is(unit, "PayloadComp")
end

-- How many item sprites fly for an amount.
local function transfers(amount: number): number
	return Mathf.clampInt(Num.idiv(amount, 3), 1, 8)
end

local function pickupSound(unit: any)
	Sounds.payloadPickup:at(unit, Mathf.random(Num.f32(0.9), Num.f32(1.1)))
end

function InputHandler.transferItemEffect(item: any, x: number, y: number, to: any?)
	if to == nil then
		return
	end
	InputHandler.createItemTransfer(item, 1, x, y, to, nil)
end

function InputHandler.takeItems(build: any?, item: any, amount: number, to: any?)
	if to == nil or build == nil then
		return
	end

	local removed = build:removeStack(item, math.min(to:maxAccepted(item), amount))
	if removed == 0 then
		return
	end

	to:addItem(item, removed)
	for j = 0, transfers(removed) - 1 do
		Time.run(j * 3, function()
			InputHandler.transferItemEffect(item, build.x, build.y, to)
		end)
	end
end

function InputHandler.transferItemToUnit(item: any, x: number, y: number, to: any?)
	if to == nil then
		return
	end
	InputHandler.createItemTransfer(item, 1, x, y, to, function()
		to:addItem(item)
	end)
end

function InputHandler.setItem(build: any?, item: any, amount: number)
	if build == nil or build.items == nil then
		return
	end
	build.items:set(item, amount)
end

function InputHandler.setItems(build: any?, items: { any })
	if build == nil or build.items == nil then
		return
	end

	for _, stack in items do
		build.items:set(stack.item, stack.amount)
	end
end

function InputHandler.setTileItems(item: any, amount: number, positions: { number })
	for _, pos in positions do
		local build = Vars.world:build(pos)
		if build ~= nil and build.items ~= nil then
			build.items:set(item, amount)
		end
	end
end

function InputHandler.clearItems(build: any?)
	if build == nil or build.items == nil then
		return
	end
	build.items:clear()
end

function InputHandler.setLiquid(build: any?, liquid: any, amount: number)
	if build == nil or build.liquids == nil then
		return
	end
	build.liquids:set(liquid, amount)
end

function InputHandler.setLiquids(build: any?, liquids: { any })
	if build == nil or build.liquids == nil then
		return
	end

	for _, stack in liquids do
		build.liquids:set(stack.liquid, stack.amount)
	end
end

function InputHandler.setTileLiquids(liquid: any, amount: number, positions: { number })
	for _, pos in positions do
		local build = Vars.world:build(pos)
		if build ~= nil and build.liquids ~= nil then
			build.liquids:set(liquid, amount)
		end
	end
end

function InputHandler.clearLiquids(build: any?)
	if build == nil or build.liquids == nil then
		return
	end
	build.liquids:clear()
end

function InputHandler.transferItemTo(unit: any?, item: any, amount: number, x: number, y: number, build: any?)
	if build == nil or build.items == nil or item == nil then
		return
	end

	if unit ~= nil and unit:item() == item then
		unit.stack.amount = math.max(unit.stack.amount - amount, 0)
	end

	for i = 0, transfers(amount) - 1 do
		Time.run(i * 3, function()
			InputHandler.createItemTransfer(item, amount, x, y, build, function() end)
		end)
	end
	if amount > 0 then
		build:handleStack(item, amount, unit)
	end
end

function InputHandler.createItemTransfer(item: any, amount: number, x: number, y: number, to: any, done: (() -> ())?)
	Fx.itemTransfer:at(x, y, amount, item.color, to)
	if done ~= nil then
		Time.run(Fx.itemTransfer.lifetime, done)
	end
end

function InputHandler.pickedUnitPayload(unit: any, target: any?)
	if target ~= nil and carriesPayloads(unit) then
		unit:pickup(target)
	elseif target ~= nil then
		target:remove()
	end
end

function InputHandler.pickedBuildPayload(unit: any, build: any?, onGround: boolean)
	if build ~= nil and carriesPayloads(unit) then
		if onGround then
			if
				build.block.buildVisibility ~= BuildVisibility.hidden
				and build:canPickup()
				and unit:canPickup(build)
			then
				unit:pickup(build)
			else
				pickupSound(unit)
				Fx.unitPickup:at(build)
				build.tile:remove()
			end
		else
			local current = build:getPayload()
			if current ~= nil and unit:canPickupPayload(current) then
				local taken = build:takePayload()
				if taken ~= nil then
					pickupSound(unit)
					unit:addPayload(taken)
					Fx.unitPickup:at(build)
				end
			end
		end
	elseif build ~= nil and onGround then
		pickupSound(unit)
		Fx.unitPickup:at(build)
		build.tile:remove()
	end
end

function InputHandler.payloadDropped(unit: any, x: number, y: number)
	if carriesPayloads(unit) then
		local prevx, prevy = unit.x, unit.y
		unit:set(x, y)
		unit:dropLastPayload()
		unit:set(prevx, prevy)
	end
end

function InputHandler.unitEnteredPayload(unit: any?, build: any?)
	if unit == nil or build == nil or unit.team ~= build.team then
		return
	end

	unit:remove()

	-- reset the enter command
	local CommandAI = (require :: any)("../ai/types/CommandAI")
	local UnitCommand = (require :: any)("../ai/UnitCommand")
	local ai = unit.controller
	if CommandAI.instanceOf(ai) and ai.command == UnitCommand.enterPayloadCommand then
		ai:clearCommands()
		ai.command = UnitCommand.moveCommand
	end

	-- clear removed state of unit so it can be synced
	if Vars.net:client() then
		error("InputHandler: not yet ported (netClient)", 2)
	end

	local unitPay = (require :: any)("../world/blocks/payloads/UnitPayload").new(unit)

	if build:acceptPayload(build, unitPay) then
		Fx.unitDrop:at(build)
		build:handlePayload(build, unitPay)
	end
end

function InputHandler.unitBuildingControlSelect(unit: any?, build: any)
	if unit == nil or unit.dead then
		return
	end

	-- client skips checks to prevent ghost units
	if unit.team == build.team and (Vars.net:client() or build:canControlSelect(unit)) then
		build:onControlSelect(unit)
	end
end

return InputHandler
