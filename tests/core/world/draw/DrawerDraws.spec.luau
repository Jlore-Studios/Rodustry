--!strict
-- Rodustry: original file (GPL-3.0).
-- What the block drawers (src/core/world/draw) and the parts (src/core/entities/part) draw, against what upstream's
-- drew: each class with random fields, by drawerdraws.json, then every block of the game that has a drawer, with the
-- regions its load finds in the sprite manifest, by blockdraws.json (tools/extract/VectorsView.java).
local assert = require("../../../assert")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local DrawPart = require("../../../../src/core/entities/part/DrawPart")
local drawers = require("../../../drawers")
local drawn = require("../../../drawn")
local EffectSpawnerPart = require("../../../../src/core/entities/part/EffectSpawnerPart")
local fs = require("@lune/fs")
local Groups = require("../../../../src/core/gen/Groups")
local json = require("../../../../tools/json")
local Liquid = require("../../../../src/core/type/Liquid")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Pump: any = require("../../../../src/core/world/blocks/production/Pump")
local Sprites = require("../../../../src/view/Sprites")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")

local f32 = Num.f32

local function read(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/{name}.json`))
end

-- Runs body with the content made and a renderer, and then puts the clock and the view back.
local function withRenderer(body: (any) -> ())
	local time, delta = Time.time, Time.delta
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local list = drawn.setupRenderer()
	local ok, why = pcall(body, list)
	Time.time, Time.delta = time, delta
	Draw.z(0)
	drawn.teardownRenderer()
	Groups.clear()
	if not ok then
		error(why, 0)
	end
end

-- The fluid frames, by what each is called.
local function setFluidFrames(name: (number, number) -> string)
	local frames: { { any } } = { {}, {} }
	for i = 1, 2 do
		for j = 1, Liquid.animationFrames do
			frames[i][j] = Core.atlas:find(name(i, j - 1))
		end
	end
	Vars.renderer.fluidFrames = frames
end

local function report(failures: { string }, count: number)
	assert.equal(
		#failures,
		0,
		`{#failures} of {count} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 12))}`
	)
end

return {
	["each drawer draws what Java's does, by its fields"] = function()
		withRenderer(function(list)
			setFluidFrames(function(i)
				return if i == 1 then "plain" else "wide"
			end)
			local vectors = read("drawerdraws").drawers
			local failures = {}
			for i, entry in vectors do
				local block: any = Vars.content:block(entry.block)
				block.fullIcon = Core.atlas:find("wide")
				local drawer = drawers.class(entry.class).new()
				drawers.setFields(drawer, entry.fields)
				local why = drawers.difference(list, drawer, block, entry.case)
				if why ~= nil then
					table.insert(failures, `{i} {entry.class}: {why}`)
				end
			end
			report(failures, #vectors)
		end)
	end,

	["each part draws what Java's does, by its fields, and the spawner makes the effects Java's does"] = function()
		withRenderer(function(list)
			Core.camera.position:set(0, 0)
			Core.camera.width, Core.camera.height = 1000, 1000
			local vectors = read("drawerdraws").parts
			local failures = {}
			for i, entry in vectors do
				local part = drawers.class(entry.class).new()
				part.turretShading = entry.turretShading
				drawers.setFields(part, entry.fields)
				local p = DrawPart.PartParams.new()
				local values = {}
				for k, value in entry.params do
					values[k] = f32(value)
				end
				p:set(table.unpack(values))
				p.life = f32(entry.life)
				p.sideOverride, p.sideMultiplier = entry.side[1], entry.side[2]
				Time.time, Time.delta = f32(entry.time), f32(entry.delta)
				Mathf.rand:setSeed(entry.seed)
				Groups.clear()

				list:begin()
				Draw.z(30)
				part:draw(p)
				if EffectSpawnerPart.instanceOf(part) then
					for _ = 1, 12 do
						part:draw(p)
					end
				end
				drawn.lights()
				list:finish()
				local why = drawn.difference(list, entry.drawn)
				if why == nil and Draw.z() ~= f32(entry.z) then
					why = `it leaves the layer {Draw.z()}, Java {entry.z}`
				end
				if why == nil then
					local made = {}
					for _, state in Groups.effect :: any do
						table.insert(made, state)
					end
					if #made ~= #entry.made then
						why = `it made {#made} effects, Java {#entry.made}`
					end
					for k, want in if why == nil then entry.made else {} do
						local s: any = made[k]
						if
							s.effect.id ~= want[1]
							or not drawn.near(s.x, want[2])
							or not drawn.near(s.y, want[3])
							or not drawn.near(s.rotation, want[4])
						then
							why = `effect {k}: {s.effect.id} {s.x} {s.y} {s.rotation}, Java {table.concat(
								want,
								" ",
								1,
								4
							)}`
						end
					end
				end
				if why ~= nil then
					table.insert(failures, `{i} {entry.class}: {why}`)
				end
				Draw.reset()
				Draw.blend()
				Draw.scl()
			end
			report(failures, #vectors)
		end)
	end,

	["every block's drawer draws what Java's does"] = function()
		withRenderer(function(list)
			Core.atlas = Sprites.atlas()
			setFluidFrames(function(i, j)
				return `fluid-{if i == 1 then "liquid" else "gas"}-{j}`
			end)
			local vectors = read("blockdraws")
			local failures, skipped = {}, {}
			for _, entry in vectors do
				local block: any = Vars.content:block(entry.name)
				block:loadIcon()
				block:load()
				for i, case in entry.cases do
					if case.liquidDrop and Pump.PumpBuild == nil then
						-- DrawPumpLiquid draws a PumpBuild's, which isn't ported yet.
						table.insert(skipped, entry.name)
						continue
					end
					local why = drawers.difference(list, block.drawer, block, case)
					if why ~= nil then
						table.insert(failures, `{entry.name} {i}: {why}`)
					end
				end
			end
			report(failures, #vectors * 3)
			assert.equal(#skipped, if Pump.PumpBuild == nil then 18 else 0, "only the pumps wait for their building")
		end)
	end,
}
