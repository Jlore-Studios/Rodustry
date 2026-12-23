--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemsComp (src/core/entities/comp/ItemsComp.luau) against a Java unit's stack
-- (data/upstream/vectors/entity-base.json): random steps, each followed by an update.

local assert = require("../../../assert")
local entities = require("../../../entities")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local Items = require("../../../../src/core/content/Items")
local ItemsComp = require("../../../../src/core/entities/comp/ItemsComp")
local PosComp = require("../../../../src/core/entities/comp/PosComp")

-- Gives the capacity that ItemsComp leaves abstract, as UnitComp does.
local CapacityComp = {
	component = { name = "CapacityComp", depends = { ItemsComp, PosComp } :: { any } },
	fields = {},
	itemCapacity = function(_entity: any): number
		return 30
	end,
}

return {
	["a stack changes as Java's does"] = function()
		entities.content()
		local carrier = EntityProcess.define({ name = "Carrier", value = { CapacityComp } }).create()
		-- Java's first items, by id
		local byId = { Items.copper, Items.lead, Items.metaglass }
		for i, row in entities.vectors("base").stacks do
			local op, item, amount = row[1], byId[row[2] + 1], row[3]
			assert.equal(item.id, row[2])
			local result: any = 0
			if op == 0 then
				carrier:addItem(item, amount)
			elseif op == 1 then
				carrier:addItem(item)
			elseif op == 2 then
				result = if carrier:acceptsItem(item) then 1 else 0
			elseif op == 3 then
				result = carrier:maxAccepted(item)
			elseif op == 4 then
				if amount < 5 then
					carrier:clearItem()
				else
					carrier.stack.amount = amount
				end
			end
			entities.withDelta(entities.float(row[4]), function()
				carrier:update()
			end)
			local held = if carrier:hasItem() then 1 else 0
			assert.equal(
				{ result, carrier:item().id, carrier.stack.amount, held },
				{ table.unpack(row, 5, 8) },
				`step {i}`
			)
			entities.same({ carrier.itemTime }, { row[9] }, `step {i}: itemTime`)
		end
	end,

	["a class without an itemCapacity is a porting error"] = function()
		local ok, err = pcall(EntityProcess.define, { name = "Bad", value = { ItemsComp } })
		assert.truthy(not ok and string.find(tostring(err), "itemCapacity is abstract", 1, true) ~= nil, tostring(err))
	end,
}
