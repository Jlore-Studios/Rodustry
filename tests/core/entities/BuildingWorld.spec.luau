--!strict
-- Rodustry: original file (GPL-3.0).
-- Building's behavior and Tile's writes against Java: tools/extract/VectorsWorld.java's 4,000 random operations on a
-- small world (placing, removing, damage, teams, power links, items, liquids, configs, sensing), replayed by
-- tests/worldreplay.luau. Every result, event and changed building matches, floats to the bit.

local Block = require("../../../src/core/world/Block")
local Building: any = require("../../../src/core/entities/Building")
local Events = require("../../../src/core/arc/Events")
local EventType: any = require("../../../src/core/game/EventType")
local Items = require("../../../src/core/content/Items")
local Liquids = require("../../../src/core/content/Liquids")
local Num = require("../../../src/core/java/Num")
local Team = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local assert = require("../../assert")
local keep = require("../../keep")
local worldreplay = require("../../worldreplay")

-- The buildings of blocks with these fields, side by side in a small world.
local function place(...: { [string]: any }): ...any
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	local world = World.new()
	Vars.world = world
	world:loadGenerator(8, 8, function(tiles: any)
		tiles:fill()
	end)
	local builds = {}
	for i, fields in { ... } do
		local block: any = Block.new(`building-world-{i}`)
		block.health = 40
		for key, value in fields do
			block[key] = value
		end
		if fields.setup ~= nil then
			fields.setup(block)
		end
		block:init()
		world:tile(i, 1):setBlock(block, Team.sharded, 0)
		builds[i] = world:build(i, 1)
	end
	return table.unpack(builds)
end

local function leave()
	Vars.world = nil
	Vars.headless = false
	Vars.init()
end

return keep({}, {
	["setProp leaves the items alone for a negative amount"] = function()
		local box = place({ update = true, hasItems = true })
		box.items:add(Items.copper, 4)
		box:setPropContent(Items.copper, -1)
		assert.equal(box.items:get(Items.copper), 4)
		box:setPropContent(Items.copper, 0)
		assert.equal(box.items:get(Items.copper), 0)
		leave()
	end,

	["setProp raises a second liquid only when the block consumes it"] = function()
		local Tank: any = setmetatable({}, Building)
		Tank.__index = Tank
		function Tank.acceptLiquid(): boolean
			return true
		end
		local fields = { update = true, hasLiquids = true, liquidCapacity = 30, buildClass = Tank }
		local eats = table.clone(fields) :: any
		function eats.setup(block: any)
			block:consumeLiquid(Liquids.water, 1)
		end
		local plain, consumer = place(fields, eats)
		for _, tank in { plain, consumer } do
			tank.liquids:add(Liquids.oil, 5)
			tank:setPropContent(Liquids.water, 3)
		end
		assert.equal(plain.liquids:get(Liquids.water), 0)
		assert.equal(consumer.liquids:get(Liquids.water), 3)
		leave()
	end,

	["configuring from a building without a config changes nothing"] = function()
		local got = {}
		local from, to = place({ update = true }, {
			update = true,
			setup = function(block: any)
				block:configClear(function()
					table.insert(got, "cleared")
				end)
			end,
		})
		to:configured(nil, from)
		assert.equal(got, {})
		to:configured(nil, nil)
		assert.equal(got, { "cleared" })
		leave()
	end,

	["only the shot that kills a building fires BuildingBulletDestroyEvent"] = function()
		local Quiet: any = setmetatable({}, Building)
		Quiet.__index = Quiet
		function Quiet.onDestroyed() end
		local target = place({ update = true, buildClass = Quiet })
		local shots = 0
		Events.on(EventType.BuildingBulletDestroyEvent, function(e: any)
			if e.build == target then
				shots += 1
			end
		end)
		local bullet = {
			team = Team.crux,
			type = {
				pierceArmor = true,
				buildingDamage = function(): number
					return 30
				end,
			},
		}
		for _, expected in { 0, 1, 1 } do
			target:collision(bullet)
			assert.equal(shots, expected)
		end
		leave()
	end,

	["a tile's liquids burn more in a block of more than 30"] = function()
		local f32 = Num.f32
		local tank = place({ update = true, hasLiquids = true, liquidCapacity = 47 })
		tank.liquids:add(Liquids.oil, 40)
		-- sum(flammability * amount / 1.6) / capacity * clamp(capacity / 30, 1, 2)
		local sum = f32(f32((Liquids.oil :: any).flammability * 40) / f32(1.6))
		assert.equal(tank.tile:getFlammability(), f32(f32(sum / 47) * f32(47 / 30)))
		leave()
	end,

	["4,000 operations on a world of buildings do what Java's do"] = function()
		worldreplay.run("world-buildings")
	end,
})
