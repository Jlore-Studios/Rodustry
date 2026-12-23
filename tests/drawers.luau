--!strict
-- Rodustry: original file (GPL-3.0).
-- For the drawer specs: a drawer or a part with the fields tools/extract/VectorsView.java gave it, a stand-in for the
-- building it draws, and one case of drawerdraws.json or blockdraws.json held to Java's.
local Blending = require("../src/core/arc/graphics/Blending")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local DrawPart = require("../src/core/entities/part/DrawPart")
local drawcases = require("./drawcases")
local drawn = require("./drawn")
local Fx = require("../src/core/content/Fx")
local HeatBlock = require("../src/core/world/blocks/heat/HeatBlock")
local HeatConsumer = require("../src/core/world/blocks/heat/HeatConsumer")
local HeatCrafter = require("../src/core/world/blocks/production/HeatCrafter")
local Interp: any = require("../src/core/arc/math/Interp")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Pump: any = require("../src/core/world/blocks/production/Pump")
local Seq = require("../src/core/arc/struct/Seq")
local Time = require("../src/core/arc/util/Time")
local Turret: any = require("../src/core/world/blocks/defense/turrets/Turret")
local Vars = require("../src/core/Vars")
local Vec2 = require("../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

local drawers = {}

local function returns(value: any): (any) -> any
	return function(_self: any): any
		return value
	end
end

local function liquid(name: string): any
	return Vars.content:liquid(name)
end

local function floats(values: { number }): { number }
	local out = {}
	for i, value in values do
		out[i] = f32(value)
	end
	return out
end

-- Sets the fields that VectorsView.fields wrote.
function drawers.setFields(object: any, fields: any)
	for name, value: any in fields do
		if type(value) == "number" then
			object[name] = f32(value)
		elseif type(value) == "boolean" then
			object[name] = value
		elseif #value == 4 then
			object[name] = drawcases.color(value)
		elseif value.interp then
			object[name] = Interp[value.interp]
		elseif value.progress then
			object[name] = DrawPart.PartProgress[value.progress]
		elseif value.blending then
			object[name] = (Blending :: any)[value.blending]
		elseif value.region then
			object[name] = Core.atlas:find(value.region)
		elseif value.regions then
			object[name] = {}
			for i, region in value.regions do
				object[name][i] = Core.atlas:find(region)
			end
		elseif value.liquid then
			object[name] = liquid(value.liquid)
		elseif value.effect then
			object[name] = (Fx :: any)[value.effect]
		elseif value.moves or value.parts then
			object[name] = Seq.new()
			for _, held in value.moves or value.parts do
				local class = if value.moves then DrawPart.PartMove else drawers.class(held.class)
				local made = class.new()
				drawers.setFields(made, held.fields)
				object[name]:add(made)
			end
		else
			error(`drawers: unknown field {name}`)
		end
	end
end

-- A drawer's or a part's class, by its name.
function drawers.class(name: string): any
	local folder = if string.match(name, "Part$") then "entities/part" else "world/draw"
	return (require :: any)(`../src/core/{folder}/{name}`)
end

-- What drawing reads of a building, as VectorsView.building wrote it.
function drawers.building(block: any, case: any): any
	local class: any = {}
	if case.HeatCrafterBuild then
		class = HeatCrafter.HeatCrafterBuild
	elseif case.liquidDrop then
		class = Pump.PumpBuild
	end
	local b: any = setmetatable({
		block = block,
		x = f32(case.x),
		y = f32(case.y),
		id = case.id,
		rotation = f32(case.rotation),
	}, class)
	if Turret.instanceOf(block) then
		-- Java's case has the turret's own rotation, which hides Building's. Here that is rotationField. The other is a
		-- direction, and nothing that is drawn goes by it.
		b.rotation, b.rotationField = 2, f32(case.rotation)
	end
	for _, name in { "warmup", "progress", "totalProgress", "drawrot", "rotdeg", "pos", "heatFrac", "heatRequirement" } do
		b[name] = if case[name] ~= nil then returns(f32(case[name])) else nil
	end
	b.pos = returns(case.pos)
	if case.status then
		b.power = { status = f32(case.status) }
	end
	if case.liquids then
		b.liquids = {
			current = returns(liquid(case.current)),
			get = function(_self: any, held: any): number
				return f32(case.liquids[held.name] or 0)
			end,
		}
	end
	if case.HeatBlock then
		b[HeatBlock] = true
		b.heat = returns(f32(case.heat))
	end
	if case.HeatConsumer then
		b[HeatConsumer] = true
		b.sideHeat = returns(floats(case.sideHeat))
	end
	if case.heatField then
		b.heat = f32(case.heatField)
	end
	b.liquidDrop = if case.liquidDrop then liquid(case.liquidDrop) else nil
	if case.recoilOffset then
		b.recoilOffset = Vec2.new(case.recoilOffset[1], case.recoilOffset[2])
		b.curRecoil = f32(case.curRecoil)
		b.charge = f32(case.charge)
		b.curRecoils = if case.curRecoils then floats(case.curRecoils) else nil
		local ammo = if type(case.ammo) == "string"
			then Vars.content:item(case.ammo) or Vars.content:liquid(case.ammo) or Vars.content:unit(case.ammo)
			else nil
		b.getAmmoContent = returns(ammo)
	end
	return b
end

-- A case of VectorsView.drawerCase: how what the drawer draws of a building, its light and its plan differ from
-- Java's, or nil.
function drawers.difference(list: any, drawer: any, block: any, case: any): string?
	local b = drawers.building(block, case)
	Time.time = f32(case.time)
	Mathf.rand:setSeed(case.seed)

	list:begin()
	Draw.z(30)
	drawer:draw(b)
	list:finish()
	local difference = drawn.difference(list, case.drawn)
	if difference == nil and Draw.z() ~= f32(case.z) then
		difference = `it leaves the layer {Draw.z()}, Java {case.z}`
	end
	Draw.reset()

	list:begin()
	drawer:drawLight(b)
	drawn.lights()
	list:finish()
	local lights = drawn.difference(list, case.lights)

	local plan = BuildPlan.new(case.plan[1], case.plan[2], case.plan[3], block)
	list:begin()
	drawer:drawPlanBlock(block, plan, nil)
	list:finish()
	local planned = drawn.difference(list, case.plan[4])
	Draw.reset()

	if difference ~= nil then
		return difference
	elseif lights ~= nil then
		return `lights: {lights}`
	end
	return if planned ~= nil then `plan: {planned}` else nil
end

return drawers
