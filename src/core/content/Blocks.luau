--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Blocks.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the blocks' values are data; the lambdas that draw and the turrets' choice of target are here.

-- The base game's blocks. Upstream's load() constructs each with its values in code. Here load() has ContentData build
-- them from the content dump (./data/block.luau), which sets these fields, upstream's names (Blocks.air), as it goes;
-- each is nil until load() runs, and a block's constructor that reads one made before it (Floor's wall, Blocks.air)
-- finds it, as in Java. ContentData.finish sets their values once every type is loaded. A block whose class isn't
-- ported yet is a stand-in (ContentData).
local ContentData = require("./ContentData")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")

local f32 = Num.f32

local Blocks: { [string]: any } = {}

-- The functions upstream's load() writes in place for what a turret draws, by the lambda's class in the dump
-- (ContentData.ownLambda): each a function that makes one from the numbers it captured, none here.
local lambdas: { [string]: () -> any } = {}
-- Which unit a turret shoots first, where that isn't the closest: functions, which the dump can't tell apart. Upstream
-- sets each as it makes its block or its bullet. ContentLoader calls this once the values are set.
local function sorts()
	local Items = (require :: any)("./Items")
	local UnitSorts = (require :: any)("../entities/UnitSorts")

	Blocks.ripple.unitSort = UnitSorts.groupedField
	Blocks.foreshadow.unitSort = UnitSorts.strongest
	Blocks.lustre.unitSort = UnitSorts.strongest
	Blocks.scathe.unitSort = UnitSorts.strongest
	Blocks.malign.unitSort = UnitSorts.strongest

	local titan = Blocks.titan.ammoTypes
	titan:get(Items.thorium).unitSort = UnitSorts.groupedField
	titan:get(Items.carbide).unitSort = UnitSorts.strongest
	titan:get(Items.oxide).unitSort = UnitSorts.groupedField
end

-- Through a metatable, so that the fields of Blocks are the blocks alone, as in Java.
setmetatable(Blocks :: any, { __index = { lambdas = lambdas, sorts = sorts } })

-- The missile turrets' trails.
for _, name in { "$315$1", "$315$2", "$315$3" } do
	lambdas["mindustry.content.Blocks" .. name] = function()
		return function(v: number): number
			return math.max(Mathf.slope(v), f32(0.8))
		end
	end
end

-- Parts' heat, which flickers with the warmup.
lambdas["mindustry.content.Blocks$318$2"] = function()
	return function(p: any): number
		return f32(Mathf.absin(2, 1) * p.warmup)
	end
end
lambdas["mindustry.content.Blocks$319$4$2"] = function()
	return function(p: any): number
		return f32(Mathf.sin(9, f32(0.2)) * p.warmup)
	end
end
lambdas["mindustry.content.Blocks$321$2$18"] = function()
	return function(p: any): number
		return f32(f32(Mathf.absin(3, f32(0.2)) - f32(0.2)) * p.warmup)
	end
end

function Blocks.load()
	ContentData.load("block", "Blocks", Blocks)
end

return Blocks
