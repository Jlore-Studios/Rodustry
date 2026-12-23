--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/MinerComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; validMine and canMine take optional arguments.

-- An entity that mines ore into its stack, and sends it to a core in range.
--
-- canMine(item) and canMine() are one method: a call without arguments is the second. A caller whose item may be nil
-- (Java's false) checks that itself, as getMineResult does.
local Fx = require("../../content/Fx")
local Call = require("../../gen/Call")
local DrawComp = require("./DrawComp")
local ItemsComp = require("./ItemsComp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local Rules = require("../../game/Rules")
local TeamComp = require("./TeamComp")
local Time = require("../../arc/util/Time")
local lazy = require("../../java/lazy")

local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)
local inputHandler = lazy(function(): any
	return (require :: any)("../../input/InputHandler")
end)

local f32 = Num.f32

local MinerComp = {}

export type Fields = {
	mineTimer: number,
	mineTile: any,
}

MinerComp.fields = {
	mineTimer = 0,
}

MinerComp.component = {
	name = "MinerComp",
	syncLocal = { mineTile = true },
	depends = { ItemsComp, PosComp, TeamComp, RotComp, DrawComp } :: { any },
	nulls = { "mineTile" },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

function MinerComp.canMine(entity: any, item: any?): boolean
	local type = entity.type
	if item ~= nil then
		return type.mineTier >= item.hardness
	end
	return f32(type.mineSpeed * Rules.unitMineSpeed(vars().state.rules, entity.team)) > 0 and type.mineTier >= 0
end

function MinerComp.offloadImmediately(entity: any): boolean
	return entity:isPlayer()
end

function MinerComp.mining(entity: any): boolean
	return entity.mineTile ~= nil and not entity:activelyBuilding()
end

function MinerComp.getMineResult(entity: any, tile: any?): any?
	if tile == nil then
		return nil
	end
	local type = entity.type
	local result
	if type.mineFloor and tile:block() == blocks().air then
		result = tile:drop()
	elseif type.mineWalls then
		result = tile:wallDrop()
	else
		return nil
	end

	return if result ~= nil and entity:canMine(result) then result else nil
end

function MinerComp.validMine(entity: any, tile: any, checkDst: boolean?): boolean
	if tile == nil then
		return false
	end

	if checkDst ~= false and not entity:within(tile:worldx(), tile:worldy(), entity.type.mineRange) then
		return false
	end

	return entity:getMineResult(tile) ~= nil
end

-- Where on the mined tile an item starts from: a random point of it. Java evaluates x first.
local function randomX(tile: any): number
	return f32(tile:worldx() + Mathf.range(4))
end

local function randomY(tile: any): number
	return f32(tile:worldy() + Mathf.range(4))
end

function MinerComp.update(entity: any)
	if entity.mineTile == nil then
		return
	end

	local Vars = vars()
	local net, rules, type = Vars.net, Vars.state.rules, entity.type
	local core = entity:closestCore()
	local item = entity:getMineResult(entity.mineTile)

	if
		core ~= nil
		and item ~= nil
		and not entity:acceptsItem(item)
		and entity:within(core, Vars.mineTransferRange)
		and not entity:offloadImmediately()
	then
		local accepted = core:acceptStack(entity:item(), entity.stack.amount, entity)
		if accepted > 0 then
			local x = randomX(entity.mineTile)
			Call.transferItemTo(entity, entity:item(), accepted, x, randomY(entity.mineTile), core)
			entity:clearItem()
		end
	end

	if (not net:client() or entity:isLocal()) and not entity:validMine(entity.mineTile) then
		entity.mineTile = nil
		entity.mineTimer = 0
	elseif entity:mining() and item ~= nil then
		local rate = f32(f32(Time.delta * type.mineSpeed) * Rules.unitMineSpeed(rules, entity.team))
		entity.mineTimer = f32(entity.mineTimer + rate)

		if Mathf.chance(f32(f32(0.035) * rate)) then
			local x = f32(entity.mineTile:worldx() + Mathf.range(2))
			local y = f32(entity.mineTile:worldy() + Mathf.range(2))
			Fx.unitMine:at(x, y, 0, item.color)
		end

		if entity.mineTimer >= f32(50 + (if type.mineHardnessScaling then f32(item.hardness * 15) else 15)) then
			entity.mineTimer = 0

			if rules.sector ~= nil and entity.team == rules.defaultTeam then
				rules.sector.info:handleProduction(item, 1)
			end

			if
				core ~= nil
				and entity:within(core, Vars.mineTransferRange)
				and core:acceptStack(item, 1, entity) == 1
				and entity:offloadImmediately()
			then
				--add item to inventory before it is transferred
				if entity:item() == item and not net:client() then
					entity:addItem(item)
				end
				local x = randomX(entity.mineTile)
				Call.transferItemTo(entity, item, 1, x, randomY(entity.mineTile), core)
			elseif entity:acceptsItem(item) then
				--this is clientside, since items are synced anyway
				local x = randomX(entity.mineTile)
				local InputHandler = inputHandler()
				InputHandler.transferItemToUnit(item, x, randomY(entity.mineTile), entity)
			else
				entity.mineTile = nil
				entity.mineTimer = 0
			end
		end

		if not Vars.headless and Vars.control ~= nil then
			Vars.control.sound:loop(type.mineSound, entity, type.mineSoundVolume)
		end
	end
end

return MinerComp
