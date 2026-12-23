--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the unit types' values are data.

-- The base game's unit types. Upstream's load() constructs each with its values in code. Here load() has
-- ContentData build them from the content dump (./data/unit.luau), which sets these fields, upstream's
-- names (UnitTypes.dagger), as it goes; each is nil until load() runs, and a block's constructor that
-- reads one made before it (TargetDummy's unitType, UnitTypes.dummy) finds it, as in Java.
-- ContentData.finish sets their values once every type is loaded.
local Angles = require("../arc/math/Angles")
local Color = require("../arc/graphics/Color")
local ContentData = require("./ContentData")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("../graphics/Drawf")
local Fill = require("../arc/graphics/g2d/Fill")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local lazy = require("../java/lazy")
local Pal = require("../graphics/Pal")
local Time = require("../arc/util/Time")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32

-- Fx loads the content data, so it loads when a renderer first needs it (CLAUDE.md, rule 3).
local Fx = lazy(function(): any
	return (require :: any)("./Fx")
end)

local UnitTypes: { [string]: any } = {}

function UnitTypes.load()
	ContentData.load("unit", "UnitTypes", UnitTypes)

	-- The controllers upstream's load() gives; the dump keeps only that each is a lambda. The rest have their class's.
	UnitTypes.crawler.aiController = function(): any
		return (require :: any)("../ai/types/SuicideAI").new()
	end
	UnitTypes.oct.aiController = function(): any
		return (require :: any)("../ai/types/DefenderAI").new()
	end
	for _, name in { "quell", "disrupt" } do
		UnitTypes[name].aiController = function(): any
			return (require :: any)("../ai/types/FlyingFollowAI").new()
		end
	end
	for _, name in { "renale", "latum" } do
		UnitTypes[name].aiController = function(): any
			return (require :: any)("../ai/types/HugAI").new()
		end
	end
	for _, name in { "alpha", "beta", "gamma" } do
		UnitTypes[name].controller = function(u: any): any
			return if u.team:isAI()
				then (require :: any)("../ai/types/BuilderAI").new(true, 400)
				else (require :: any)("../ai/types/CommandAI").new()
		end
	end
	local coreFleeRange = 500
	for _, name in { "evoke", "incite", "emanate" } do
		UnitTypes[name].controller = function(_u: any): any
			return (require :: any)("../ai/types/BuilderAI").new(true, coreFleeRange)
		end
	end
	UnitTypes.manifold.controller = function(_u: any): any
		return (require :: any)("../ai/types/CargoAI").new()
	end
	UnitTypes.assemblyDrone.controller = function(_u: any): any
		return (require :: any)("../ai/types/AssemblerAI").new()
	end
	UnitTypes.dummy.controller = function(_u: any): any
		return (require :: any)("../ai/types/NoAI").new()
	end
	-- And the one method it overrides, drawBody.
	UnitTypes.dummy.drawUnitBody = function(self: any, unit: any)
		self:applyColor(unit)
		Drawf.spinSprite(self.region, unit.x, unit.y, f32(unit.rotation - 90))
		Draw.reset()
	end
end

-- The functions upstream's load() writes in place for what a unit draws, by the lambda's class in the dump
-- (ContentData.ownLambda): each makes one from the numbers it captured.
UnitTypes.lambdas = {
	-- The heat of the anthicus' three blades.
	["mindustry.content.UnitTypes$46$1"] = function(i: number): any
		return function(_p: any): number
			return Mathf.absin(f32(Time.time + i * 14), 7, 1)
		end
	end,
}

-- The renderers of the effects upstream's load() makes in place, by the lambda's class in the dump and then in order
-- (ContentData.loadEffects gives each effect its own).
local function square(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(0.7 + e:fout())
	Lines.square(e.x, e.y, e:fin() * 5, e.rotation + 45)
	Drawf.light(e.x, e.y, 23, e.color, e:fout() * 0.7)
end

UnitTypes.renderers = {
	["mindustry.content.UnitTypes$32$1$1"] = {
		function(e: any)
			Draw.color(Color.white, Pal.heal, Color.gray, e:fin())
			Angles.randLenVectors(e.id, 8, e:finpow() * 60, e.rotation, 10, function(x: number, y: number)
				Fill.circle(e.x + x, e.y + y, 0.65 + e:fout() * 1.5)
				Drawf.light(e.x + x, e.y + y, 16 * e:fout(), Pal.heal, 0.6)
			end)
		end,
	},
	["mindustry.content.UnitTypes$35$1$1"] = {
		function(e: any)
			Draw.color(Pal.heal)
			for _, s in Mathf.signs do
				Drawf.tri(e.x, e.y, 4, 30 * e:fslope(), e.rotation + 90 * s)
			end
		end,
		function(e: any)
			local rad = 100
			e:scaled(7, function(b: any)
				Draw.color(Pal.heal, b:fout())
				Fill.circle(e.x, e.y, rad)
			end)
			Draw.color(Pal.heal)
			Lines.stroke(e:fout() * 3)
			Lines.circle(e.x, e.y, rad)
			local points = 10
			local offset = Mathf.randomSeed(e.id, 360)
			for i = 0, points - 1 do
				local angle = i * 360 / points + offset
				Drawf.tri(e.x + Angles.trnsx(angle, rad), e.y + Angles.trnsy(angle, rad), 6, 50 * e:fout(), angle)
			end
			Fill.circle(e.x, e.y, 12 * e:fout())
			Draw.color()
			Fill.circle(e.x, e.y, 6 * e:fout())
			Drawf.light(e.x, e.y, rad * 1.6, Pal.heal, e:fout())
		end,
	},
	["mindustry.content.UnitTypes$40$1$1"] = {
		function(e: any)
			Draw.color(e.color)
			Drawf.tri(e.x, e.y, e:fout() * 1.5, 5, e.rotation)
		end,
		function(e: any)
			Draw.color(e.color)
			local w = 1.2 + 7 * e:fout()
			Drawf.tri(e.x, e.y, w, 30 * e:fout(), e.rotation)
			Draw.color(e.color)
			for _, i in Mathf.signs do
				Drawf.tri(e.x, e.y, w * 0.9, 18 * e:fout(), e.rotation + i * 90)
			end
			Drawf.tri(e.x, e.y, w, 4 * e:fout(), e.rotation + 180)
		end,
		function(e: any)
			local v = e.data
			if not (type(v) == "table" and getmetatable(v) == Vec2) then
				return
			end
			Draw.color(e.color)
			Lines.stroke(e:fout() * 0.9 + 0.6)
			Fx().rand:setSeed(e.id)
			for _ = 0, 6 do
				Fx().v:trns(e.rotation, Fx().rand:random(8, v:dst(e.x, e.y) - 8))
				Lines.lineAngleCenter(
					e.x + Fx().v.x,
					e.y + Fx().v.y,
					e.rotation + e:finpow(),
					e:foutpowdown() * 20 * Fx().rand:random(0.5, 1) + 0.3
				)
			end
			e:scaled(14, function(b: any)
				Lines.stroke(b:fout() * 1.5)
				Draw.color(e.color)
				Lines.line(e.x, e.y, v.x, v.y)
			end)
		end,
	},
	["mindustry.content.UnitTypes$44$1$1"] = {
		square,
	},
	["mindustry.content.UnitTypes$45$2$1"] = {
		square,
	},
	["mindustry.content.UnitTypes$46$2$4"] = {
		square,
	},
} :: { [string]: { (any) -> () } }

return UnitTypes
