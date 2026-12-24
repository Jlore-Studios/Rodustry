--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/ItemsComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- An entity that carries a stack of one item. itemCapacity() is another component's. addItem(item) and
-- addItem(item, amount) are one method.
local ItemStack = require("../../type/ItemStack")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")

local f32 = Num.f32

local ItemsComp = {}

export type Fields = {
	stack: any,
	itemTime: number,
}

ItemsComp.fields = {
	itemTime = 0,
}

ItemsComp.component = {
	name = "ItemsComp",
	depends = { PosComp } :: { any },
	fresh = {
		{
			name = "stack",
			make = function()
				return ItemStack.new()
			end,
		},
	},
	abstract = { itemCapacity = true },
}

function ItemsComp.itemCapacity(_entity: any): number
	error("ItemsComp.itemCapacity is abstract", 2)
end

function ItemsComp.update(entity: any)
	local stack = entity.stack
	if stack.amount == 0 and entity.itemTime == 0 then
		-- both stay
		return
	end
	stack.amount = Mathf.clampInt(stack.amount, 0, entity:itemCapacity())
	entity.itemTime = Mathf.lerpDelta(entity.itemTime, Mathf.num(entity:hasItem()), f32(0.05))
end

function ItemsComp.item(entity: any): any
	return entity.stack.item
end

function ItemsComp.clearItem(entity: any)
	entity.stack.amount = 0
end

function ItemsComp.acceptsItem(entity: any, item: any): boolean
	local stack = entity.stack
	return not entity:hasItem() or (item == stack.item and stack.amount + 1 <= entity:itemCapacity())
end

function ItemsComp.hasItem(entity: any): boolean
	return entity.stack.amount > 0
end

function ItemsComp.addItem(entity: any, item: any, amount: number?)
	local count = if amount == nil then 1 else amount
	local stack = entity.stack
	stack.amount = if stack.item == item then Num.int32(stack.amount + count) else count
	stack.item = item
	stack.amount = Mathf.clampInt(stack.amount, 0, entity:itemCapacity())
end

function ItemsComp.maxAccepted(entity: any, item: any): number
	local stack = entity.stack
	return if stack.item ~= item and stack.amount > 0 then 0 else entity:itemCapacity() - stack.amount
end

return ItemsComp
