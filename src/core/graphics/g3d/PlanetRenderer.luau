--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/PlanetRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: it draws into the draw list; the overloads dispatch on their arguments; marks.

-- Draws the planets, for the planet dialog, the menu and a map's background: render(params) puts a whole scene on the
-- draw list (Core.batch), as meshes with their shaders (arc/graphics/Mesh) between steps of Gl and Bloom.
--
-- The translation:
--   - PlanetInterfaceRenderer, which the ui implements, is a table with renderSectors(planet), renderProjections(planet)
--     and, if it has one, renderOverProjections(planet).
--   - drawArc and drawArcLine take their defaults for the arguments that are left out.
--   - PlanetRenderer.marks isn't upstream's, and a host's to set: what lies on the planet that is looked at, the arcs over it and the
--     orbits are then one step that names them (PlanetMarks), and not triangles and lines.
local Angles = require("../../arc/math/Angles")
local Bloom = require("../../arc/graphics/g2d/Bloom")
local Camera3D = require("../../arc/graphics/g3d/Camera3D")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local CubemapMesh = require("../CubemapMesh")
local Draw = require("../../arc/graphics/g2d/Draw")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Gl = require("../../arc/graphics/Gl")
local Mat3D = require("../../arc/math/geom/Mat3D")
local MeshBuilder = require("./MeshBuilder")
local Num = require("../../java/Num")
local Pal = require("../Pal")
local PlanetMarks = require("./PlanetMarks")
local PlaneBatch3D = require("../../arc/graphics/g3d/PlaneBatch3D")
local Tmp = require("../../arc/util/Tmp")
local Vec3 = require("../../arc/math/geom/Vec3")
local VertexBatch3D = require("../../arc/graphics/g3d/VertexBatch3D")

local f32, idiv = Num.f32, Num.idiv
local Trigger = EventType.Trigger

local PlanetRenderer = {}
PlanetRenderer.__index = PlanetRenderer

export type PlanetRenderer = any

PlanetRenderer.outlineRad = f32(1.17)
PlanetRenderer.camLength = 4
PlanetRenderer.marks = false
PlanetRenderer.outlineColor = Pal.accent:cpy():aFloat(1)
PlanetRenderer.hoverColor = Pal.accent:cpy():aFloat(0.5)
PlanetRenderer.borderColor = Pal.accent:cpy():aFloat(f32(0.3))
PlanetRenderer.shadowColor = Color.new(0, 0, 0, f32(0.7))

local outlineRad, camLength = PlanetRenderer.outlineRad, PlanetRenderer.camLength

function PlanetRenderer.new(): PlanetRenderer
	local self = setmetatable({
		-- Camera used for rendering.
		cam = Camera3D.new(),
		-- Raw vertex batch.
		batch = VertexBatch3D.new(20000, false, true, 0),

		-- The marks of the frame that is being drawn, if a host wants them.
		marked = nil :: any,

		projector = PlaneBatch3D.new(),
		mat = (Mat3D :: any).new(),

		bloom = Bloom.new(idiv(Core.graphics:getWidth(), 4), idiv(Core.graphics:getHeight(), 4), true, false),
		atmosphere = MeshBuilder.buildHex(Color.white, 2, 1.5),

		-- seed: 8kmfuix03fw
		skybox = CubemapMesh.new({ name = "cubemaps/stars/" }),
	}, PlanetRenderer)
	self.bloom:setThreshold(f32(0.8))
	self.bloom.blurPasses = 6

	self.projector:setScaling(f32(1 / 150))
	self.cam.fov = 60
	self.cam.far = 150
	return self
end

-- Render the entire planet scene to the screen.
function PlanetRenderer.render(self: PlanetRenderer, params: any)
	local cam, bloom, batch = self.cam, self.bloom, self.batch
	Draw.flush()
	Gl.clear(Gl.depthBufferBit)
	Gl.enable(Gl.depthTest)
	Gl.depthMask(true)

	Gl.enable(Gl.cullFaceCap)
	Gl.cullFace(Gl.back)

	local w = if params.viewW <= 0 then Core.graphics:getWidth() else params.viewW
	local h = if params.viewH <= 0 then Core.graphics:getHeight() else params.viewH

	bloom.blending = not params.drawSkybox

	-- lock to up vector so it doesn't get confusing
	cam.up:set(Vec3.Y)

	cam:resize(w, h)
	local size = f32(params.planet.radius + params.planet.camRadius)
	params.camPos:setLength(f32(f32(size * camLength) + f32(f32(f32(params.zoom - 1) * size) * 2)))

	if params.otherCamPos ~= nil then
		cam.position:set(params.otherCamPos):lerp(params.planet.position, params.otherCamAlpha):add(params.camPos)
	else
		cam.position:set(params.planet.position):add(params.camPos)
	end
	-- cam.up:set(params.camUp) TODO broken
	cam:lookAt(params.planet.position)
	cam:update()
	-- write back once it changes.
	params.camUp:set(cam.up)
	params.camDir:set(cam.direction)

	self.projector:proj(cam.combined)
	batch:proj(cam.combined)

	Events.fire(Trigger.universeDrawBegin)

	-- begin bloom
	bloom:resize(w, h)
	bloom:capture()

	if params.drawSkybox then
		-- render skybox at 0,0,0
		local lastPos = Tmp.v31:set(cam.position)
		cam.position:setZero()
		cam:update()

		Gl.depthMask(false)

		self.skybox:render(cam.combined)

		Gl.depthMask(true)

		cam.position:set(lastPos)
		cam:update()
	end

	Events.fire(Trigger.universeDraw)

	local marks = if PlanetRenderer.marks then PlanetMarks.new() else nil
	self.marked = marks

	local solarSystem = params.planet.solarSystem
	self:renderPlanet(solarSystem, params)
	self:renderTransparent(solarSystem, params)

	-- TODO: will draw under icons and look bad. maybe limit arcs based on facing dot product
	if params.renderer ~= nil then
		batch:proj():mul(params.planet:getTransform(self.mat))
		if params.renderer.renderOverProjections ~= nil then
			params.renderer:renderOverProjections(params.planet)
		end
	end

	if marks ~= nil then
		self.marked = nil
		if marks.count > 0 or #marks.arcs > 0 or #marks.orbits > 0 then
			marks.planet, marks.renderer, marks.alpha = params.planet, self, math.max(params.uiAlpha, 0.01)
			marks:flush(cam.combined.val, params.planet:getTransform(self.mat).val)
		end
	end

	bloom:render()

	Events.fire(Trigger.universeDrawEnd)

	Gl.enable(Gl.blend)

	if params.renderer ~= nil then
		params.renderer:renderProjections(params.planet)
	end

	Gl.disable(Gl.cullFaceCap)
	Gl.disable(Gl.depthTest)

	cam:update()
end

function PlanetRenderer.renderPlanet(self: PlanetRenderer, planet: any, params: any)
	if not planet:isVisible() then
		return
	end

	local cam = self.cam
	-- Java's updates it for each planet. Nothing moves it between the sun and the last of them.
	if planet.parent == nil then
		cam:update()
	end

	if cam.frustum:containsSphere(planet.position, planet.clipRadius) then
		-- render planet at offsetted position in the world
		planet:draw(params, cam.combined, planet:getTransform(self.mat))
	end

	for _, child in planet.children do
		self:renderPlanet(child, params)
	end
end

function PlanetRenderer.renderTransparent(self: PlanetRenderer, planet: any, params: any)
	if not planet:isVisible() then
		return
	end

	local cam = self.cam
	-- Java's works out the place of one without clouds as well.
	planet:loadMeshes()
	if planet.cloudMesh ~= nil then
		planet:drawClouds(params, cam.combined, planet:getTransform(self.mat))
	end

	if planet:hasGrid() and planet == params.planet and params.drawUi then
		self:renderSectors(planet, params)
	end

	if
		cam.frustum:containsSphere(planet.position, planet.clipRadius)
		and planet.parent ~= nil
		and planet.hasAtmosphere
		and (params.alwaysDrawAtmosphere or Core.settings:getBool("atmosphere"))
	then
		planet:drawAtmosphere(self.atmosphere, cam)
	end

	for _, child in planet.children do
		self:renderTransparent(child, params)
	end

	self.batch:proj(cam.combined)

	if params.drawUi then
		self:renderOrbit(planet, params)
	end
end

function PlanetRenderer.renderOrbit(self: PlanetRenderer, planet: any, params: any)
	if planet.parent == nil or not planet:isVisible() or params.uiAlpha <= f32(0.02) or not planet.drawOrbit then
		return
	end

	local points = Num.toInt(f32(planet.orbitRadius * 10))
	local color = Pal.gray:write(Tmp.c1):aFloat(params.uiAlpha)
	if self.marked ~= nil then
		self.marked:orbit(planet, points, color)
		return
	end
	self:orbitLine(planet, points, color)
end

-- The rest of renderOrbit, apart for who keeps the line (PlanetMarks).
function PlanetRenderer.orbitLine(self: PlanetRenderer, planet: any, points: number, color: any)
	local center = planet.parent.position
	Angles.circleVectors(points, planet.orbitRadius, function(cx: number, cy: number)
		self.batch:vertex(Tmp.v32:set(center):add(cx, 0, cy), color)
	end)
	self.batch:flush(Gl.lineLoop)
end

function PlanetRenderer.renderSectors(self: PlanetRenderer, planet: any, params: any)
	if params.uiAlpha <= f32(0.02) then
		return
	end
	planet:renderSectors(self.batch, self.cam, params)
end

function PlanetRenderer.drawArcLine(
	self: PlanetRenderer,
	planet: any,
	a: any,
	b: any,
	from: any?,
	to: any?,
	length: number?,
	timeScale: number?,
	pointCount: number?,
	stroke: number?
)
	from, to = from or Pal.accent, to or Tmp.c3:set(Pal.accent):aFloat(0)
	length, timeScale, pointCount, stroke = length or 1, timeScale or 80, pointCount or 25, stroke or f32(0.006)
	if self.marked ~= nil then
		self.marked:arc(planet, a, b, from, to, length, timeScale, pointCount, stroke)
		return
	end
	planet:drawArcLine(self.batch, a, b, from, to, length, timeScale, pointCount, stroke)
end

function PlanetRenderer.drawArc(
	self: PlanetRenderer,
	planet: any,
	a: any,
	b: any,
	from: any?,
	to: any?,
	length: number?,
	timeScale: number?,
	pointCount: number?
)
	from, to = from or Pal.accent, to or Color.clear
	length, timeScale, pointCount = length or 1, timeScale or 80, pointCount or 25
	if self.marked ~= nil then
		self.marked:arc(planet, a, b, from, to, length, timeScale, pointCount, nil)
		return
	end
	planet:drawArc(self.batch, a, b, from, to, length, timeScale, pointCount)
end

function PlanetRenderer.drawBorders(self: PlanetRenderer, sector: any, base: any, alpha: number)
	if self.marked ~= nil then
		self.marked:add(PlanetMarks.BORDERS, sector, 0, 0, sector.planet.sidesColor(base, alpha))
		return
	end
	sector.planet:drawBorders(self.batch, sector, base, alpha)
	if self.batch:getNumVertices() >= self.batch:getMaxVertices() - 6 * 6 then
		self.batch:flush(Gl.triangles)
	end
end

function PlanetRenderer.drawPlane(self: PlanetRenderer, sector: any, run: () -> ())
	Draw.batch(self.projector, function()
		self:setPlane(sector)
		run()
	end)
end

function PlanetRenderer.setPlane(self: PlanetRenderer, sector: any)
	sector.planet:setPlane(sector, self.projector)
end

function PlanetRenderer.fill(self: PlanetRenderer, sector: any, color: any, offset: number)
	if self.marked ~= nil then
		self.marked:add(PlanetMarks.FILL, sector, offset, 0, color)
		return
	end
	sector.planet:fill(self.batch, sector, color, offset)
end

-- drawSelection(sector, alpha) or drawSelection(sector, color, stroke, length).
function PlanetRenderer.drawSelection(self: PlanetRenderer, sector: any, color: any, stroke: number?, length: number?)
	if type(color) == "number" then
		color, stroke, length = Tmp.c1:set(Pal.accent):aFloat(color), f32(0.04), f32(0.001)
	end
	if self.marked ~= nil then
		self.marked:add(PlanetMarks.SELECTION, sector, stroke :: number, length :: number, color)
		return
	end
	sector.planet:drawSelection(self.batch, sector, color, stroke, length)
end

-- Draws sector when selected. Supply the batch with triangle vertices.
function PlanetRenderer.drawSpecialSelection(
	self: PlanetRenderer,
	sector: any,
	color: any,
	stroke: number,
	length: number
)
	if self.marked ~= nil then
		self.marked:add(PlanetMarks.SPECIAL, sector, stroke, length, color)
		return
	end
	self:drawSelection(sector, color, stroke, length)

	local arad = f32(f32(outlineRad + length) * sector.planet.radius)
	local span = f32(0.1)
	local v31, v32, v33, v34 = Tmp.v31, Tmp.v32, Tmp.v33, Tmp.v34

	local corners, v = sector.tile.corners, sector.tile.v
	for i = 0, #corners - 1, 2 do
		local next = corners[(i + 1) % #corners + 1]
		local curr = corners[i + 1]

		next.v:scl(arad)
		curr.v:scl(arad)
		v:scl(arad)

		v31:set(curr.v):sub(v):setLength(f32(curr.v:dst(v) - stroke)):add(v)
		v32:set(next.v):sub(v):setLength(f32(next.v:dst(v) - stroke)):add(v)
		v33:set(v31):lerp(v32, span)
		v34:set(v31):lerp(v32, f32(1 - span))

		v31:set(v33):sub(v)
		v31:setLength(f32(v31:len() - stroke)):add(v)
		v32:set(v34):sub(v)
		v32:setLength(f32(v32:len() - stroke)):add(v)

		self.batch:quad(v33, v34, v32, v31, color)

		v:scl(f32(1 / arad))
		next.v:scl(f32(1 / arad))
		curr.v:scl(f32(1 / arad))
	end
end

function PlanetRenderer.dispose(self: PlanetRenderer)
	self.skybox:dispose()
	self.batch:dispose()
	self.projector:dispose()
	self.atmosphere:dispose()
	self.bloom:dispose()
end

return PlanetRenderer
