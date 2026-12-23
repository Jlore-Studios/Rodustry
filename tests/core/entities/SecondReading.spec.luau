--!strict
-- Rodustry: original file (GPL-3.0).
-- What the second reading of entities and its bullets, effects and parts found or suspected, against Java's by
-- entityreading.json (tools/extract/VectorsPowerEntities.java): an entity group's IDs, filtered update and scheduled runs,
-- where the rays of an area's damage end, the light of three effect classes, and where a part spawns its effects.
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local drawcases = require("../../drawcases")
local DrawPart = require("../../../src/core/entities/part/DrawPart")
local drawn = require("../../drawn")
local Effect: any = require("../../../src/core/entities/Effect")
local EffectSpawnerPart = require("../../../src/core/entities/part/EffectSpawnerPart")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local Groups = require("../../../src/core/gen/Groups")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")

local f32 = Num.f32

local classes: { [string]: any } = {
	ParticleEffect = require("../../../src/core/entities/effect/ParticleEffect"),
	TriangleEffect = require("../../../src/core/entities/effect/TriangleEffect"),
	WaveEffect = require("../../../src/core/entities/effect/WaveEffect"),
}

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/entityreading.json"))

-- Runs body(list) with the content and a renderer with lighting on.
local function withRenderer(body: (any) -> ())
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local list = drawn.setupRenderer()
	local ok, why = pcall(body, list)
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	Groups.clear()
	if not ok then
		error(why, 0)
	end
end

local function setFields(object: any, fields: any)
	for name, value in fields do
		object[name] = if type(value) == "number"
			then f32(value)
			elseif type(value) == "table" then drawcases.color(value)
			else value
	end
end

return keep({ Core, Vars, Time, EntityGroup }, {
	["checkNextId keeps the last ID past an ID, and wraps as an int does"] = function()
		for _, case in vectors.ids do
			EntityGroup.lastId = case[1]
			EntityGroup.checkNextId(case[2])
			assert.equal(EntityGroup.lastId, case[3], `{case[1]}, then {case[2]}`)
		end
	end,

	["update(filter) updates what is at the index once the filter has run"] = function()
		for _, case in vectors.filters do
			local group = EntityGroup.new(false, false)
			local updated, all = {}, {}
			for id = 0, 5 do
				all[id] = {
					id = id,
					update = function()
						table.insert(updated, id)
					end,
				}
				group:add(all[id])
			end
			local done = false
			group:update(function(e: any): boolean
				if e == all[case[1]] and not done then
					done = true
					group:remove(all[case[2]])
				end
				return true
			end)
			assert.equal(table.concat(updated, " "), table.concat(case[3], " "), `at {case[1]}, without {case[2]}`)
		end
	end,

	["clear drops the runs scheduled inside fixedUpdate"] = function()
		Core.graphics = {
			getFrameId = function()
				return 0
			end,
			getDeltaTime = function()
				return f32(f32(1 / 60) + f32(0.0001))
			end,
		} :: any
		for _, case in vectors.runs do
			local group = EntityGroup.new(false, false)
			local count = 0
			for id = 0, 2 do
				group:add({
					id = id,
					update = function()
						Time.run(4, function()
							count += 1
						end)
					end,
					remove = function() end,
				})
			end
			group:fixedUpdate(60)
			group:fixedUpdate(60)
			if case[1] then
				group:clear()
			else
				for _, e in group:copy() :: any do
					group:remove(e)
				end
			end
			for _ = 1, 10 do
				group:fixedUpdate(60)
			end
			assert.equal(count, case[2], `cleared: {case[1]}`)
		end
	end,

	-- The rays as Damage.tileDamage casts them. A cosine one place off in its last digit could end one a tile away.
	["the rays of an area's damage end where Java's do"] = function()
		local failures = {}
		for _, case in vectors.rays do
			local radius = f32(case[1])
			local rays = Mathf.ceil(f32(f32(radius * 2) * Mathf.pi))
			local spacing = math.pi * 2 / rays
			local hash = 0
			for i = 0, rays do
				hash = Num.int32(hash * 31 + Num.toInt(math.cos(spacing * i) * radius))
				hash = Num.int32(hash * 31 + Num.toInt(math.sin(spacing * i) * radius))
			end
			if rays ~= case[2] or hash ~= case[3] then
				table.insert(failures, `{case[1]}: {rays} rays, {hash}; Java {case[2]}, {case[3]}`)
			end
		end
		assert.none(failures, "differ from Java")
	end,

	["an effect's light has Java's opacity"] = function()
		withRenderer(function(list)
			local failures = {}
			for i, case in vectors.lights do
				local effect = classes[case[1]].new()
				setFields(effect, case[2])
				effect:init()
				local e = Effect.EffectContainer.new()
				e:set(i - 1, Color.white, f32(case[3]), 25, 0, 0, 0, nil)
				Draw.z(110)
				list:begin()
				effect:renderContainer(e)
				list:finish()
				Draw.reset()
				list:begin()
				drawn.lights()
				list:finish()
				local why = drawn.difference(list, case[4])
				if why ~= nil then
					table.insert(failures, `{i}, {case[1]}: {why}`)
				end
			end
			assert.none(failures, "differ from Java")
		end)
	end,

	["a part spawns its effects where Java's does, to the bit"] = function()
		withRenderer(function()
			Vars.headless = false
			Core.camera.position:set(0, 0)
			Core.camera:resize(1000, 1000)
			Time.delta = 1
			local failures = {}
			for i, case in vectors.spawners do
				local part = EffectSpawnerPart.new()
				part.useProgress = false
				part.effectChance = 1
				setFields(part, case[1])
				local at = case[2]
				local p = DrawPart.PartParams.new()
				p:set(1, 0, 0, 0, 0, 0, at[1], at[2], at[3])
				Groups.clear()
				Mathf.rand:setSeed(case[3])
				part:draw(p)
				local made, want = {}, {}
				for _, s in Groups.effect :: any do
					table.insert(made, `{s.x} {s.y} {s.rotation}`)
				end
				for _, s in case[4] do
					table.insert(want, `{f32(s[1])} {f32(s[2])} {f32(s[3])}`)
				end
				local got, java = table.concat(made, ", "), table.concat(want, ", ")
				if got ~= java then
					table.insert(failures, `{i}: {got}; Java {java}`)
				end
			end
			assert.none(failures, "differ from Java")
		end)
	end,
})
