--!strict
-- Rodustry: original file (GPL-3.0).
-- What a unit's update asks once (src/core/entities/comp/UnitComp.luau), and the mounts its controller passes over
-- (src/core/entities/units/AIController.luau): the cases in which it has to ask again, or to look after all.
local assert = require("../../assert")
local keep = require("../../keep")
local AIController: any = require("../../../src/core/entities/units/AIController")
local Blocks: any = require("../../../src/core/content/Blocks")
local Core: any = require("../../../src/core/arc/Core")
local Groups = require("../../../src/core/gen/Groups")
local Num = require("../../../src/core/java/Num")
local Rules = require("../../../src/core/game/Rules")
local Team: any = require("../../../src/core/game/Team")
local Time: any = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local f32 = Num.f32

-- Stone, and ice from the thirtieth column on.
local function begin()
	Vars.headless = true
	Core.app = { post = function() end }
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Groups.clear()
	Vars.initWorld()
	Vars.state.rules = Rules.new()
	Vars.state.rules.unitCap = 100
	Time.clear()
	Time.delta = 1
	Vars.world:loadGenerator(60, 60, function(tiles: any)
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor((if tile.x >= 30 then Blocks.ice else Blocks.stone):asFloor())
		end
	end)
end

return keep({ Core, Vars, Time }, {
	["a unit has the drag of the floor its ability put it on"] = function()
		begin()
		local ice, stone = Blocks.ice:asFloor().dragMultiplier, Blocks.stone:asFloor().dragMultiplier
		assert.truthy(ice ~= stone)
		local function drag(ability: ((unit: any) -> ())?): number
			local unit = UnitTypes.dagger:spawn(Team.sharded, 160, 240)
			if ability ~= nil then
				unit.abilities = {
					{
						update = function(_self: any, of: any)
							ability(of)
						end,
					},
				}
			end
			unit:update()
			return unit.drag
		end
		local own = UnitTypes.dagger.drag
		assert.equal(drag(), f32(own * stone))
		-- somewhere else
		assert.equal(
			drag(function(unit: any)
				unit.x = 320
			end),
			f32(own * ice)
		)
		-- the ground changes below it
		assert.equal(
			drag(function(unit: any)
				unit:tileOn():setFloor(Blocks.ice:asFloor())
			end),
			f32(own * ice)
		)
		-- off the ground
		assert.equal(
			drag(function(unit: any)
				unit.elevation = 1
			end),
			own
		)
	end,

	["a mount that was shooting stops though there is nobody"] = function()
		begin()
		for _, name in { "dagger", "fortress", "zenith" } do
			local unit = UnitTypes[name]:spawn(Team.sharded, 160, 240)
			local ai = AIController.new()
			ai.unit = unit
			ai.retarget = function(): boolean
				return false
			end
			for _, mount in unit.mounts do
				mount.shoot, mount.rotate = true, false
			end
			ai:updateWeapons()
			for _, mount in unit.mounts do
				assert.truthy(not mount.shoot, name)
			end
		end
	end,
})
