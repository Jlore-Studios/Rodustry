--!strict
-- Rodustry: original file (GPL-3.0).
-- The effect classes (src/core/entities/effect) with random fields, against what upstream's drew and the clip size
-- their init found, by effectclasses.json (tools/extract/VectorsView.java). MultiEffect, WrapEffect and RadialEffect,
-- which make other effects, are Fx.spec's.
local assert = require("../../../assert")
local ContentData = require("../../../../src/core/content/ContentData")
local drawcases = require("../../../drawcases")
local drawn = require("../../../drawn")
local effects = require("../../../effects")
local Interp = require("../../../../src/core/arc/math/Interp")
local json = require("../../../../tools/json")
local Num = require("../../../../src/core/java/Num")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")

local classes: { [string]: any } = {
	ExplosionEffect = require("../../../../src/core/entities/effect/ExplosionEffect"),
	NoiseEffect = require("../../../../src/core/entities/effect/NoiseEffect"),
	ParticleEffect = require("../../../../src/core/entities/effect/ParticleEffect"),
	SeqEffect = require("../../../../src/core/entities/effect/SeqEffect"),
	TriangleEffect = require("../../../../src/core/entities/effect/TriangleEffect"),
	WaveEffect = require("../../../../src/core/entities/effect/WaveEffect"),
}

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/effectclasses.json"))

return {
	["each class draws what Java's does, by its fields"] = function()
		local time, delta = Time.time, Time.delta
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local list = drawn.setupRenderer()
		Time.time = 37.5
		Time.delta = 1.25
		local failures = {}
		for i, entry in vectors do
			local class = classes[entry.class]
			local effect: any
			if entry.class == "SeqEffect" then
				local field: any = ContentData.field
				effect = class.new({ field("Fx.explosion"), field("Fx.pointHit"), field("Fx.smeltsmoke") })
			else
				effect = class.new()
			end
			for name, value in entry.fields do
				if type(value) == "table" then
					value = drawcases.color(value)
				elseif type(value) == "number" then
					value = Num.f32(value)
				elseif type(value) == "string" and name ~= "region" then
					value = (Interp :: any)[value]
				end
				effect[name] = value
			end
			if entry.class == "NoiseEffect" then
				effect.tex = Texture.new("noise", 256, 256)
			end
			effect:init()
			if not drawn.near(effect.clip, entry.clip) then
				table.insert(failures, `{i}, {entry.class}: clip {effect.clip}, Java {entry.clip}`)
			end
			for n, case in entry.cases do
				local ok, difference = pcall(effects.difference, list, effect, case, nil)
				if not ok or difference ~= nil then
					table.insert(failures, `{i}, {entry.class}, case {n}: {difference}`)
					break
				end
			end
		end
		drawn.teardownRenderer()
		Time.time = time
		Time.delta = delta
		assert.none(failures, "differ from Java")
	end,
}
