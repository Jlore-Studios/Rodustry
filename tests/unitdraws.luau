--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what units draw: reading what tools/extract/VectorsUnitsDraw.java wrote, and the view it drew in.
local Camera = require("../src/core/arc/graphics/Camera")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawn = require("./drawn")
local DrawList = require("../src/view/DrawList")
local latest = require("./latest")
local Lines = require("../src/core/arc/graphics/g2d/Lines")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Time = require("../src/core/arc/util/Time")
local Tmp = require("../src/core/arc/util/Tmp")
local Vars = require("../src/core/Vars")

local fromBits = Num.intBitsToFloat

-- list is what is being drawn into, renderer the one Vars has.
local unitdraws = { list = nil :: any, renderer = nil :: any }

local content: any = nil

function unitdraws.fresh()
	unitdraws.list = DrawList.new()
	Core.batch = unitdraws.list
end

-- The Java's ProbeLights: a light drawn at once.
local function light(region: any, x: number, y: number, w: number, h: number, rotation: number, color: any, a: number)
	local was = Draw.getColorPacked()
	Draw.color(color, a)
	Draw.rect(region, x, y, w, h, rotation)
	Draw.color(was)
end

local lights = {}
function lights.add(_self: any, x: number, y: number, a: any, b: any, c: any, d: any)
	if type(a) == "number" then
		light(Core.atlas:find("light"), x, y, a, a, 0, b, c)
	else
		light(a, x, y, 7, 9, b, c, d)
	end
end
function lights.line(_self: any, x: number, y: number, x2: number, y2: number, stroke: number, tint: any, a: number)
	light(Core.atlas:find("light"), x, y, x2, y2, stroke, tint, a)
end

local function view(regions: { any })
	unitdraws.fresh()
	Core.camera = Camera.new()
	local atlas = TextureAtlas.new()
	for _, r in regions do
		atlas:addRegion(r[1], Texture.new(r[1], r[2], r[3]), 0, 0, r[2], r[3])
	end
	atlas:setErrorRegion("error")
	Core.atlas = atlas
	local renderer = { lights = lights, animateShields = false }
	unitdraws.renderer = renderer
	Vars.renderer = renderer
	Vars.headless = true
	Draw.reset()
	Draw.scl()
end

-- What a value of the file is: VectorsUnitsDraw.value.
function unitdraws.value(v: any): any
	if type(v) ~= "table" then
		return nil
	elseif v.f ~= nil then
		return fromBits(v.f)
	elseif v.i ~= nil then
		return v.i
	elseif v.b ~= nil then
		return v.b
	elseif v.s ~= nil then
		return v.s
	elseif v.c ~= nil then
		return Color.new(fromBits(v.c[1]), fromBits(v.c[2]), fromBits(v.c[3]), fromBits(v.c[4]))
	end
	error("a value of no known kind")
end

-- Sets a Note's fields. special has those that aren't a field's plain value.
function unitdraws.put(on: any, note: any, special: { [string]: boolean }?)
	for name, v in note do
		if special == nil or not special[name] then
			on[name] = unitdraws.value(v)
		end
	end
end

function unitdraws.start(case: any)
	Time.time = fromBits(case.time)
	Mathf.rand:setSeed(case.seed)
	unitdraws.renderer.animateShields = case.animate
	Tmp.c1:set(0.25, 0.5, 0.75, 1)
	Draw.z(fromBits(case.z))
end

-- What was drawn since the last check, with the probe that shows what the drawing left, against Java's.
function unitdraws.check(want: { any }, name: string)
	Draw.rect("probe", 1, 2)
	Lines.line(3, 4, 5, 6)
	local why = drawn.difference(unitdraws.list, want)
	if why ~= nil then
		error(`{name}: {why}`, 0)
	end
	unitdraws.fresh()
	Draw.reset()
	Draw.z(0)
	Draw.scl()
end

-- Runs body with the content, and an atlas of the regions. A spec that calls it keeps Core and Vars (tests/keep.luau).
function unitdraws.view(regions: { any }, body: () -> ())
	Vars.init()
	if content == nil or not latest(content) then
		Vars.content:createBaseContent()
		Vars.content:init()
		content = Vars.content
	end
	Vars.content = content
	local time = Time.time
	view(regions)
	local ok, why = pcall(body)
	Draw.reset()
	Draw.scl()
	Time.time = time
	if not ok then
		error(why, 0)
	end
end

return unitdraws
