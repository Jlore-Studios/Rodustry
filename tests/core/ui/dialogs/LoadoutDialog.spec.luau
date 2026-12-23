--!strict
-- Rodustry: original file (GPL-3.0).
-- LoadoutDialog against upstream's: the "loadout" case of tools/extract/VectorsArcMapDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local ItemSeq = require("../../../../src/core/type/ItemSeq")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items") :: any
local LoadoutDialog = require("../../../../src/core/ui/dialogs/LoadoutDialog")
local Seq = require("../../../../src/core/arc/struct/Seq")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local Vars = require("../../../../src/core/Vars") :: any

local tell = dialogs.tell

return keep({}, {
	["its amounts, by a step and by hand, within what there is"] = function()
		local stacks: any, total: any
		local function valid(item: any): boolean
			return item.id < 5
		end
		local function reset()
			tell("resets")
			stacks:clear():add(ItemStack.new(Items.graphite, 70))
		end
		local function update()
			tell("updates")
		end
		local function clicks(button: number): (number) -> ()
			return function(v)
				for _ = 1, v do
					dialogs.nth(TextButton, button):fireClick()
				end
			end
		end

		dialogs.playMaps("loadout", function()
			Vars.ui = dialogs.asking()
			dialogs.items()
			stacks =
				Seq.with(ItemStack.new(Items.lead, 950), ItemStack.new(Items.copper, 30), ItemStack.new(Items.sand, 0))
			total = ItemSeq.new()
			total:add(Items.copper, 500)
			total:add(Items.lead, 9000)
			total:add(Items.sand, -5)
			dialogs.all = { LoadoutDialog.new() }
		end, {
			stacks = function(v)
				dialogs.all[1]:showStacks(v, stacks, valid, reset, update, function()
					tell("hides")
				end)
			end,
			total = function(v)
				dialogs.all[1]:showStacks(v, total, stacks, valid, reset, update, nil)
			end,
			told = function()
				tell(stacks:toString())
			end,
			plus = clicks(3),
			minus = clicks(2),
		})
	end,
})
