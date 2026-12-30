--!strict
-- Rodustry: original file (GPL-3.0).
-- What lies on a planet and over it in the planet dialog (PlanetRenderer), by name and not by its triangles: which sectors are filled,
-- outlined and have sides, the arcs from one to another and the orbits. It is there only if a host set PlanetRenderer.marks, one that keeps
-- the shapes from frame to frame (roblox/client/render/Surface). Then nothing is worked out for a shape that was there before, and a map that
-- is turned has the same marks in each frame.
--
-- A frame's marks are a step of the draw list, among the scene's meshes:
--   { name = "mesh", shader = { name = "marks", uniforms = { u_proj, u_trans } }, marks = marks }
--   marks.list, marks.count     a mark is STRIDE values: its kind, its sector, its offset or stroke, its length and its color as a float
--   marks.arcs, marks.orbits    a table for each
--   marks.alpha                 the interface's alpha, which all the marks' colors have in theirs
--   marks.kept, marks.keptCount what the first of them were taken from (take), if anything
--   marks.planet, marks.time    whose sectors they are, and Time.globalTime, by which an arc's colors go
--
--   PlanetMarks.shape(renderer, kind, sector, a, b)      the corners of its triangles by the planet's axes: { x, y, z, ... }, as upstream's
--                                                        own method for it draws them
--   PlanetMarks.ribbon(arc, stroke)                      an arc's points, on one edge and on the other in turns
--   PlanetMarks.meshes(renderer, step)                   the steps that upstream has in place of this one, for who can't keep any
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Gl = require("../../arc/graphics/Gl")
local Time = require("../../arc/util/Time")

local PlanetMarks = {}
PlanetMarks.__index = PlanetMarks

export type PlanetMarks = any

-- The kinds of a sector's marks.
PlanetMarks.FILL, PlanetMarks.SELECTION, PlanetMarks.SPECIAL, PlanetMarks.BORDERS = 1, 2, 3, 4
PlanetMarks.STRIDE = 5

local FILL, SELECTION, SPECIAL, STRIDE =
	PlanetMarks.FILL, PlanetMarks.SELECTION, PlanetMarks.SPECIAL, PlanetMarks.STRIDE

function PlanetMarks.new(): PlanetMarks
	return setmetatable({
		list = {} :: { any },
		count = 0,
		arcs = {} :: { any },
		orbits = {} :: { any },
		planet = nil :: any,
		alpha = 1,
		kept = nil :: any,
		keptCount = 0,
		time = 0,
	}, PlanetMarks)
end

function PlanetMarks.add(self: PlanetMarks, kind: number, sector: any, a: number, b: number, color: any)
	local list, at = self.list, self.count * STRIDE
	list[at + 1], list[at + 2], list[at + 3], list[at + 4] = kind, sector, a, b
	list[at + 5] = color:toFloatBits()
	self.count += 1
end

-- What was added so far, for take.
function PlanetMarks.keep(self: PlanetMarks): { any }
	return table.move(self.list, 1, self.count * STRIDE, 1, table.create(self.count * STRIDE))
end

-- Has what was kept in place of adding it again, before anything else is.
function PlanetMarks.take(self: PlanetMarks, kept: { any })
	table.move(kept, 1, #kept, 1, self.list)
	self.kept, self.count, self.keptCount = kept, #kept // STRIDE, #kept // STRIDE
end

-- stroke is nil for a line as wide as a pixel.
function PlanetMarks.arc(
	self: PlanetMarks,
	planet: any,
	a: any,
	b: any,
	from: any,
	to: any,
	length: number,
	timeScale: number,
	pointCount: number,
	stroke: number?
)
	table.insert(self.arcs, {
		planet = planet,
		a = a,
		b = b,
		from = from:cpy(),
		to = to:cpy(),
		length = length,
		timeScale = timeScale,
		pointCount = pointCount,
		stroke = stroke,
	})
end

function PlanetMarks.orbit(self: PlanetMarks, planet: any, points: number, color: any)
	local center = planet.parent.position
	table.insert(self.orbits, {
		planet = planet,
		x = center.x,
		y = center.y,
		z = center.z,
		radius = planet.orbitRadius,
		points = points,
		color = color:toFloatBits(),
	})
end

-- The step, for a camera's matrix and the planet's own.
function PlanetMarks.flush(self: PlanetMarks, projection: { number }, transform: { number })
	self.time = Time.globalTime
	Core.batch:call({
		name = "mesh",
		shader = {
			name = "marks",
			uniforms = { u_proj = table.clone(projection), u_trans = table.clone(transform) },
		},
		marks = self,
	})
end

-- In place of a VertexBatch3D: the places it was given, and nothing else.
local Tracer = {}
Tracer.__index = Tracer

function Tracer.vertex(self: any, a: any, b: any?, c: number?)
	local places = self.places
	if type(a) == "number" then
		table.insert(places, a)
		table.insert(places, b :: number)
		table.insert(places, c :: number)
	else
		self:vertex(a.x, a.y, a.z)
	end
end
function Tracer.vertexAll(self: any, floats: { number })
	for i = 1, #floats, 4 do
		self:vertex(floats[i], floats[i + 1], floats[i + 2])
	end
end
function Tracer.tri(self: any, a: any, b: any, c: any)
	self:vertex(a)
	self:vertex(b)
	self:vertex(c)
end
function Tracer.tri2(self: any, a: any, b: any, c: any)
	self:tri(a, b, c)
	self:tri(a, c, b)
end
function Tracer.quad(self: any, a: any, b: any, c: any, d: any)
	self:tri(a, b, c)
	self:tri(a, c, d)
end
function Tracer.color() end
function Tracer.flush() end

local function tracer(): any
	return setmetatable({ places = {} :: { number } }, Tracer)
end

-- Draws a sector's mark into a batch, as upstream does.
local function draw(renderer: any, batch: any, kind: number, sector: any, a: number, b: number, color: any)
	if kind == FILL then
		sector.planet:fill(batch, sector, color, a)
	elseif kind == SELECTION then
		sector.planet:drawSelection(batch, sector, color, a, b)
	elseif kind == SPECIAL then
		local own, marks = renderer.batch, renderer.marked
		renderer.batch, renderer.marked = batch, nil
		renderer:drawSpecialSelection(sector, color, a, b)
		renderer.batch, renderer.marked = own, marks
	else
		sector.planet:drawSides(batch, sector, color)
	end
end

function PlanetMarks.shape(renderer: any, kind: number, sector: any, a: number, b: number): { number }
	local batch = tracer()
	draw(renderer, batch, kind, sector, a, b, Color.white)
	return batch.places
end

-- What is drawn with OpenGL while run runs, less all that isn't a mesh.
local function caught(run: () -> ()): { any }
	local steps = {}
	local before = Core.batch
	Core.batch = {
		call = function(_self: any, step: any)
			if step.name == "mesh" then
				table.insert(steps, step)
			end
		end,
	}
	local ok, err = pcall(run :: any)
	Core.batch = before
	if not ok then
		error(err, 0)
	end
	return steps
end

function PlanetMarks.ribbon(arc: any, stroke: number): { number }
	local batch = tracer()
	-- It turns culling off and on.
	caught(function()
		arc.planet:drawArcLine(batch, arc.a, arc.b, arc.from, arc.to, arc.length, arc.timeScale, arc.pointCount, stroke)
	end)
	return batch.places
end

function PlanetMarks.meshes(renderer: any, step: any): { any }
	local marks, batch = step.marks, renderer.batch
	local list = marks.list
	local color = Color.new()
	local now = Time.globalTime
	local steps = caught(function()
		Time.globalTime = marks.time
		local Mat3D = (require :: any)("../../arc/math/geom/Mat3D")
		local projection, transform = Mat3D.new(), Mat3D.new()
		table.move(step.shader.uniforms.u_proj, 1, 16, 1, projection.val)
		table.move(step.shader.uniforms.u_trans, 1, 16, 1, transform.val)
		batch:proj(projection)
		for _, orbit in marks.orbits do
			renderer:orbitLine(orbit.planet, orbit.points, color:abgr8888(orbit.color))
		end
		batch:proj():mul(transform)
		for at = 0, (marks.count - 1) * STRIDE, STRIDE do
			color:abgr8888(list[at + 5])
			draw(renderer, batch, list[at + 1], list[at + 2], list[at + 3], list[at + 4], color)
		end
		batch:flush(Gl.triangles)
		for _, arc in marks.arcs do
			local p, a, b = arc.planet, arc.a, arc.b
			if arc.stroke ~= nil then
				p:drawArcLine(batch, a, b, arc.from, arc.to, arc.length, arc.timeScale, arc.pointCount, arc.stroke)
			else
				p:drawArc(batch, a, b, arc.from, arc.to, arc.length, arc.timeScale, arc.pointCount)
			end
		end
	end)
	Time.globalTime = now
	return steps
end

return PlanetMarks
