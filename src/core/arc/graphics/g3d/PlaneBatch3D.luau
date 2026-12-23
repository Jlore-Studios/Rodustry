--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/graphics/g3d/PlaneBatch3D.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; its steps go to the batch it stands in for.

-- A batch that projects sprites onto a plane in 3D space: Draw.batch(projector, run) draws what run does on it. A flush
-- is a mesh (arc/graphics/Mesh) on the draw list that Draw.batch put it in the place of, its outer batch.
--
-- draw(texture, vertices, offset, count) is drawVertices, as Batch's is.
local Batch = require("../g2d/Batch")
local Gl = require("../Gl")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Vec3 = require("../../math/geom/Vec3")
local VertexBatch3D = require("./VertexBatch3D")

local f32, idiv = Num.f32, Num.idiv

local PlaneBatch3D = setmetatable({}, Batch)
PlaneBatch3D.__index = PlaneBatch3D

export type PlaneBatch3D = any

-- SpriteBatch.SPRITE_SIZE: the numbers of a sprite's four corners.
local SPRITE_SIZE = 24

function PlaneBatch3D.new(vertices: number?): PlaneBatch3D
	local self: any = setmetatable({}, PlaneBatch3D)
	Batch.construct(self)
	self.up = Vec3.new()
	self.right = Vec3.new()
	self.origin = Vec3.new()
	self.vec = Vec3.new()
	self.batch = VertexBatch3D.new(vertices or 5000, false, true, 1)
	-- format: xyzcuv
	self.vertexField = { 0, 0, 0, 0, 0, 0 }
	self.scaling = 1
	self.idx = 0
	self.lastTexture = nil
	return self
end

-- Sets scaling of sprite units.
function PlaneBatch3D.setScaling(self: PlaneBatch3D, scaling: number)
	self.scaling = scaling
end

-- Sets the plane that this batch projects sprites onto.
function PlaneBatch3D.setPlane(self: PlaneBatch3D, origin: any, up: any, right: any)
	self.origin:set(origin)
	self.up:set(up):nor()
	self.right:set(right):nor()
end

function PlaneBatch3D.proj(self: PlaneBatch3D, mat: any)
	self.batch:proj(mat)
end

-- The port's: a step goes to the batch this one stands in for.
function PlaneBatch3D.call(self: PlaneBatch3D, what: any)
	self.outer:call(what)
end

function PlaneBatch3D.flush(self: PlaneBatch3D)
	if self.lastTexture == nil or self.idx == 0 then
		return
	end

	-- disable depth mask when flushing to prevent Z fighting
	Gl.depthMask(false)

	Gl.bindTexture(self.lastTexture)
	self.batch:flush(Gl.triangles)
	self.idx = 0

	Gl.depthMask(true)
end

-- As upstream's: the vertices that wait stay in batch, and go with the next flush that has a sprite.
function PlaneBatch3D.discard(self: PlaneBatch3D)
	self.idx = 0
end

local function checkFlush(self: PlaneBatch3D)
	if self.idx >= idiv(idiv(self.batch:getMaxVertices(), 6), 6) then
		self:flush()
	end
end

local function switchTexture(self: PlaneBatch3D, texture: any)
	self:flush()
	self.lastTexture = texture
end

local function vertex(self: PlaneBatch3D, x1: number, y1: number, c1: number, u1: number, v1: number)
	local vec, out = self.vec, self.vertexField
	vec:set(self.origin):add(self.right, f32(x1 * self.scaling)):add(self.up, f32(y1 * self.scaling))
	out[1] = vec.x
	out[2] = vec.y
	out[3] = vec.z
	out[4] = c1
	out[5] = u1
	out[6] = v1
	self.batch:vertex(out)
end

function PlaneBatch3D.draw(
	self: PlaneBatch3D,
	region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number
)
	local texture = region.texture
	if texture ~= self.lastTexture then
		switchTexture(self, texture)
	end

	checkFlush(self)

	local worldOriginX = f32(x + originX)
	local worldOriginY = f32(y + originY)
	local fx = -originX
	local fy = -originY
	local fx2 = f32(width - originX)
	local fy2 = f32(height - originY)

	-- rotate
	local cos = Mathf.cosDeg(rotation)
	local sin = Mathf.sinDeg(rotation)

	local x1 = f32(f32(cos * fx) - f32(sin * fy))
	local y1 = f32(f32(sin * fx) + f32(cos * fy))

	local x2 = f32(f32(cos * fx) - f32(sin * fy2))
	local y2 = f32(f32(sin * fx) + f32(cos * fy2))

	local x3 = f32(f32(cos * fx2) - f32(sin * fy2))
	local y3 = f32(f32(sin * fx2) + f32(cos * fy2))

	local x4 = f32(x1 + f32(x3 - x2))
	local y4 = f32(y3 - f32(y2 - y1))

	x1 = f32(x1 + worldOriginX)
	y1 = f32(y1 + worldOriginY)
	x2 = f32(x2 + worldOriginX)
	y2 = f32(y2 + worldOriginY)
	x3 = f32(x3 + worldOriginX)
	y3 = f32(y3 + worldOriginY)
	x4 = f32(x4 + worldOriginX)
	y4 = f32(y4 + worldOriginY)

	local u = region.u
	local v = region.v2
	local u2 = region.u2
	local v2 = region.v
	local color = self.colorPacked

	vertex(self, x2, y2, color, u, v2)
	vertex(self, x1, y1, color, u, v)
	vertex(self, x3, y3, color, u2, v2)

	vertex(self, x4, y4, color, u2, v)
	vertex(self, x3, y3, color, u2, v2)
	vertex(self, x1, y1, color, u, v)

	self.idx += 1
end

function PlaneBatch3D.drawVertices(self: PlaneBatch3D, texture: any, v: { number }, offset: number, count: number)
	if texture ~= self.lastTexture then
		switchTexture(self, texture)
	end

	for i = offset, count - 1, SPRITE_SIZE do
		checkFlush(self)

		vertex(self, v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5])
		vertex(self, v[i + 13], v[i + 14], v[i + 15], v[i + 16], v[i + 17])
		vertex(self, v[i + 7], v[i + 8], v[i + 9], v[i + 10], v[i + 11])

		vertex(self, v[i + 13], v[i + 14], v[i + 15], v[i + 16], v[i + 17])
		vertex(self, v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5])
		vertex(self, v[i + 19], v[i + 20], v[i + 21], v[i + 22], v[i + 23])

		self.idx += 1
	end
end

function PlaneBatch3D.dispose(self: PlaneBatch3D)
	self.batch:dispose()
end

return PlaneBatch3D
