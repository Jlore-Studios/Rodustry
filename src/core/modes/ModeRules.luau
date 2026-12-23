--!strict
-- Rodustry: original file (GPL-3.0).
-- What the rules of Rodustry's modes have in common: one planet's content, a loadout, and that the mode, not Logic, says
-- when the round is over.
local ItemStack = require("../type/ItemStack")
local Seq = require("../arc/struct/Seq")

local ModeRules = {}

function ModeRules.apply(rules: any, planetName: string, loadout: { { item: string, amount: number } })
	local content = (require :: any)("../Vars").content
	local planet = content:planet(planetName)
	planet:applyRules(rules, true)
	rules.canGameOver = false
	rules.pvpAutoPause = false

	rules.loadout = Seq.new()
	for _, stack in loadout do
		rules.loadout:add(ItemStack.new(content:item(stack.item), stack.amount))
	end
	for _, block in content:blocks() do
		if not block:isOnPlanet(planet) then
			rules.bannedBlocks:add(block)
		end
	end
	for _, unit in content:units() do
		if not unit:isOnPlanet(planet) then
			rules.bannedUnits:add(unit)
		end
	end
	rules.hideBannedBlocks = true
end

return table.freeze(ModeRules)
