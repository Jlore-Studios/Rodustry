--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/LightRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the light buffer is a step for the host; LightRenderer.least.

-- Renders overlay lights. Client only.
--
-- The translation:
--   - add(Runnable), add(x, y, radius, color, opacity) and the two with a region are one add, by its arguments.
--   - The light buffer is Gl's. draw() asks the host for it with two steps of the draw list, each a table: what comes
--     between { name = "lightBegin", scaling } and { name = "lightEnd", ambient } is the lights, unsorted, to blend with
--     (add, max) over a clear buffer of the screen's size / scaling, and then to lay over the screen with
--     Shaders.light and that ambient color.
--   - LightRenderer.least, which upstream lacks: the least light there is, from 0, as dark as the rules say, to 1, no darkness at all. A host sets
--     it (Server.start's leastLight). Only what is seen changes: the rules stay, and with them what a solar panel makes.
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Mathf = require("../arc/math/Mathf")
local Seq = require("../arc/struct/Seq")
local Tmp = require("../arc/util/Tmp")
local f32 = require("../java/Num").f32

local scaling = 4

-- A pooled light: a circle at x, y in a packed color.
type CircleLight = { x: number, y: number, color: number, radius: number }

local LightRenderer = {}
LightRenderer.__index = LightRenderer

LightRenderer.least = 0

export type LightRenderer = typeof(setmetatable(
	{} :: {
		vertices: { number },
		lights: any,
		circles: { CircleLight },
		circleIndex: number,
		circleRegion: any,
	},
	LightRenderer
))

-- Vars holds the renderer, and requires modules that draw: so it is required on first use (CLAUDE.md, rule 3).
local vars: any

local function Vars(): any
	if vars == nil then
		vars = (require :: any)("../Vars")
	end
	return vars
end

function LightRenderer.new(): LightRenderer
	return setmetatable({
		vertices = table.create(24, 0),
		lights = Seq.new(),
		circles = {} :: { CircleLight },
		circleIndex = 0,
		circleRegion = nil :: any,
	}, LightRenderer)
end

-- add(run), add(x, y, radius, color, opacity), add(x, y, region, color, opacity) and
-- add(x, y, region, rotation, color, opacity).
function LightRenderer.add(self: LightRenderer, a: any, b: any?, c: any?, d: any?, e: any?, f: any?)
	if not self:enabled() then
		return
	end
	if b == nil then
		self.lights:add(a)
		return
	end
	local x: number, y: number = a, b
	if type(c) == "number" then
		local radius, color, opacity = c, d :: any, e :: number
		if radius <= 0 then
			return
		end
		-- TODO: clipping.

		local res = Color.toFloatBits(color.r, color.g, color.b, f32(opacity))

		-- pool circles to prevent runaway GC usage from lambda capturing
		local light = self.circles[self.circleIndex + 1]
		if light == nil then
			light = { x = 0, y = 0, color = 0, radius = 0 }
			self.circles[self.circleIndex + 1] = light
		end
		light.x = x
		light.y = y
		light.color = res
		light.radius = radius

		self.circleIndex += 1
		return
	end
	local region, rotation: number, color: any, opacity: number = c, 0, d, e :: any
	if f ~= nil then
		rotation, color, opacity = d :: any, e, f
	end
	local res = color:toFloatBits()
	local xscl, yscl = Draw.xscl, Draw.yscl
	self.lights:add(function()
		Draw.color(res)
		Draw.alpha(opacity)
		Draw.scl(xscl, yscl)
		Draw.rect(region, x, y, rotation)
		Draw.scl()
	end)
end

function LightRenderer.line(
	self: LightRenderer,
	x: number,
	y: number,
	x2: number,
	y2: number,
	stroke: number,
	tint: any,
	alpha: number
)
	if not self:enabled() then
		return
	end

	self:add(function()
		Draw.color(tint, alpha)

		local rot = Mathf.angleExact(x2 - x, y2 - y)
		local ledge, lmid = Core.atlas:find("circle-end"), Core.atlas:find("circle-mid")

		local color = Draw.getColorPacked()
		local vertices = self.vertices

		-- One quad with a region's u to u2 along it, upside down: Java writes each of the three out.
		local function quad(
			region: any,
			ax: number,
			ay: number,
			bx: number,
			by: number,
			cx: number,
			cy: number,
			dx: number,
			dy: number
		)
			local u, v, u2, v2 = region.u, region.v2, region.u2, region.v
			vertices[1], vertices[2], vertices[3], vertices[4], vertices[5], vertices[6] = ax, ay, color, u, v, 0
			vertices[7], vertices[8], vertices[9], vertices[10], vertices[11], vertices[12] = bx, by, color, u, v2, 0
			vertices[13], vertices[14], vertices[15], vertices[16], vertices[17], vertices[18] =
				cx, cy, color, u2, v2, 0
			vertices[19], vertices[20], vertices[21], vertices[22], vertices[23], vertices[24] = dx, dy, color, u2, v, 0
			Draw.vert(ledge.texture, vertices, 0, #vertices)
		end

		local v1 = Tmp.v1:trnsExact(rot + 90, stroke)
		local lx1, ly1 = x - v1.x, y - v1.y
		local lx2, ly2 = x + v1.x, y + v1.y
		local lx3, ly3 = x2 + v1.x, y2 + v1.y
		local lx4, ly4 = x2 - v1.x, y2 - v1.y

		quad(lmid, lx1, ly1, lx2, ly2, lx3, ly3, lx4, ly4)

		local v3 = Tmp.v2:trnsExact(rot, stroke)

		quad(ledge, lx4, ly4, lx3, ly3, lx3 + v3.x, ly3 + v3.y, lx4 + v3.x, ly4 + v3.y)
		quad(ledge, lx2, ly2, lx1, ly1, lx1 - v3.x, ly1 - v3.y, lx2 - v3.x, ly2 - v3.y)
	end)
end

-- How dark it is where no light is.
local function darkness(): number
	return math.min(Vars().state.rules.ambientLight.a, 1 - LightRenderer.least)
end

function LightRenderer.enabled(_self: LightRenderer): boolean
	local v = Vars()
	return v.state.rules.lighting and darkness() > 0.0001 and v.renderer.drawLight
end

function LightRenderer.draw(self: LightRenderer)
	if not Vars().enableLight then
		self.lights:clear()
		self.circleIndex = 0
		return
	end

	if self.circleRegion == nil then
		self.circleRegion = Core.atlas:find("circle-shadow")
	end

	Draw.color()
	Core.batch:call({ name = "lightBegin", scaling = scaling })
	Draw.sort(false)

	for _, run in self.lights do
		run()
	end
	for i = 1, self.circleIndex do
		local cir = self.circles[i]
		Draw.color(cir.color)
		Draw.rect(self.circleRegion, cir.x, cir.y, cir.radius * 2, cir.radius * 2)
	end
	Draw.reset()
	Draw.sort(true)

	Draw.color()
	local ambient = Color.new(Vars().state.rules.ambientLight)
	ambient.a = darkness()
	Core.batch:call({ name = "lightEnd", ambient = ambient })

	self.lights:clear()
	self.circleIndex = 0
end

return LightRenderer
