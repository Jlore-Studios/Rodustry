--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/graphics/g3d/VertexBatch3D.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no GLSL: the default shader is a name; overloads dispatch on arguments.

-- Collects vertices in 3D space, then draws them all as one mesh (flush), which is a step of the draw list
-- (arc/graphics/Mesh).
--
-- The translation:
--   - The default shader, which upstream writes in GLSL for the batch's attributes, is a Shader named "vertexbatch":
--     a vertex's color (or white), times its texture's at each texture coordinate.
--   - vertex(floats) copies one vertex. color(r, g, b, a), color(color) and color(bits) are one method, and so are
--     vertex(vector), vertex(vector, color), vertex(x, y, z), vertex(x, y, z, bits) and vertex(floats).
--   - vertexAll, of many whole vertices at once, is the port's.
local Color = require("../Color")
local Mat3D = require("../../math/geom/Mat3D")
local Mesh = require("../Mesh")
local Shader = require("../gl/Shader")
local VertexAttribute = require("../VertexAttribute")

local VertexBatch3D = {}
VertexBatch3D.__index = VertexBatch3D

export type VertexBatch3D = any

-- Room for how many vertices a batch starts with: Java's has all of it at once, but the planets' has 20,000, and their
-- dialog takes some 1,000 of it.
local FIRST = 256

local function buildVertexAttributes(hasNormals: boolean, hasColor: boolean, numTexCoords: number): { any }
	local attribs: { any } = { VertexAttribute.position3 }
	if hasNormals then
		table.insert(attribs, VertexAttribute.normal)
	end
	if hasColor then
		table.insert(attribs, VertexAttribute.color)
	end
	for i = 0, numTexCoords - 1 do
		table.insert(attribs, VertexAttribute.new(2, nil, nil, "a_texCoord" .. i))
	end
	return attribs
end

-- Returns a new instance of the default shader.
function VertexBatch3D.createDefaultShader(_hasNormals: boolean, _hasColors: boolean, _numTexCoords: number): any
	return Shader.new("vertexbatch")
end

-- Upstream's shorter constructor, without maxVertices, has 5000.
function VertexBatch3D.new(
	maxVertices: number,
	hasNormals: boolean,
	hasColors: boolean,
	numTexCoords: number,
	shader: any?
): VertexBatch3D
	local mesh = Mesh.new(false, maxVertices, 0, buildVertexAttributes(hasNormals, hasColors, numTexCoords))
	local vertexSize = mesh.vertexSize // 4

	local offset = 3
	local normalOffset, colorOffset = 0, 0
	if hasNormals then
		normalOffset = offset
		offset += 3
	end
	if hasColors then
		colorOffset = offset
		offset += 1
	end

	local room = math.min(maxVertices, FIRST)
	return setmetatable({
		maxVertices = maxVertices,
		mesh = mesh,
		numTexCoords = numTexCoords,
		vertexSize = vertexSize,
		normalOffset = normalOffset,
		colorOffset = colorOffset,
		texCoordOffset = offset,
		projField = Mat3D.new(),
		vertices = table.create(room * vertexSize, 0),
		-- A vertex from here on needs more room (grow).
		grows = if room < maxVertices then (room - 1) * vertexSize else maxVertices * vertexSize,
		vertexIdx = 0,
		numSetTexCoords = 0,
		numVertices = 0,
		shader = shader or VertexBatch3D.createDefaultShader(hasNormals, hasColors, numTexCoords),
		ownsShader = shader == nil,
	}, VertexBatch3D)
end

function VertexBatch3D.setShader(self: VertexBatch3D, shader: any)
	if self.ownsShader then
		self.shader:dispose()
	end
	self.shader = shader
	self.ownsShader = false
end

function VertexBatch3D.color(self: VertexBatch3D, r: any, g: number?, b: number?, a: number?)
	local bits = if g ~= nil then Color.toFloatBits(r, g, b, a) elseif type(r) == "number" then r else r:toFloatBits()
	self.vertices[self.vertexIdx + self.colorOffset + 1] = bits
end

function VertexBatch3D.texCoord(self: VertexBatch3D, u: number, v: number)
	local idx = self.vertexIdx + self.texCoordOffset
	self.vertices[idx + self.numSetTexCoords + 1] = u
	self.vertices[idx + self.numSetTexCoords + 2] = v
	self.numSetTexCoords += 2
end

-- normal(vector) or normal(x, y, z).
function VertexBatch3D.normal(self: VertexBatch3D, x: any, y: number?, z: number?)
	if y == nil then
		x, y, z = x.x, x.y, x.z
	end
	local idx = self.vertexIdx + self.normalOffset
	self.vertices[idx + 1] = x
	self.vertices[idx + 2] = y
	self.vertices[idx + 3] = z
end

function VertexBatch3D.tri2(self: VertexBatch3D, v1: any, v2: any, v3: any, color: any)
	self:tri(v1, v2, v3, color)
	self:tri(v1, v3, v2, color)
end

-- tri(v1, v2, v3, color), or tri(x1, y1, z1, x2, y2, z2, x3, y3, z3, color).
function VertexBatch3D.tri(
	self: VertexBatch3D,
	a: any,
	b: any,
	c: any,
	d: any,
	e: number?,
	f: number?,
	g: number?,
	h: number?,
	i: number?,
	color: any?
)
	if e == nil then
		local bits = d:toFloatBits()
		self:vertex(a.x, a.y, a.z, bits)
		self:vertex(b.x, b.y, b.z, bits)
		self:vertex(c.x, c.y, c.z, bits)
		return
	end
	local bits = (color :: any):toFloatBits()
	self:vertex(a, b, c, bits)
	self:vertex(d, e, f, bits)
	self:vertex(g, h, i, bits)
end

function VertexBatch3D.quad(self: VertexBatch3D, v1: any, v2: any, v3: any, v4: any, color: any)
	self:tri(v1, v2, v3, color)
	self:tri(v1, v3, v4, color)
end

-- Room for twice as many vertices. There is always some for the one that comes next, whose color and normal are set before it.
local function grow(self: VertexBatch3D)
	local vertices, size, most = self.vertices, self.vertexSize, self.maxVertices
	local had = #vertices // size
	if had >= most then
		-- Java's array is out of bounds a vertex after the last.
		local idx = self.vertexIdx
		error(`ArrayIndexOutOfBoundsException: Index {idx} out of bounds for length {idx}`, 3)
	end
	local room = math.min(had * 2, most)
	for i = had * size + 1, room * size do
		vertices[i] = 0
	end
	self.grows = if room < most then (room - 1) * size else most * size
end

function VertexBatch3D.vertex(self: VertexBatch3D, a: any, b: any?, c: number?, d: number?)
	local vertices, idx = self.vertices, self.vertexIdx
	if idx >= self.grows then
		grow(self)
	end
	if type(a) == "number" then
		vertices[idx + 1], vertices[idx + 2], vertices[idx + 3] = a, b :: number, c :: number
		if d ~= nil then
			vertices[idx + self.colorOffset + 1] = d
		end
	elseif getmetatable(a) == nil then
		-- numSetTexCoords stays, as upstream's does here alone.
		table.move(a, 1, self.vertexSize, idx + 1, vertices)
		self.vertexIdx = idx + self.vertexSize
		self.numVertices += 1
		return
	else
		if b ~= nil then
			self:color(b)
		end
		vertices[idx + 1], vertices[idx + 2], vertices[idx + 3] = a.x, a.y, a.z
	end
	self.numSetTexCoords = 0
	self.vertexIdx = idx + self.vertexSize
	self.numVertices += 1
end

-- The port's: whole vertices, one after another, as vertex(floats) takes one.
function VertexBatch3D.vertexAll(self: VertexBatch3D, floats: { number })
	local idx, count, size = self.vertexIdx, #floats, self.vertexSize
	-- One more than these, as vertex leaves it.
	while idx + count > self.grows do
		grow(self)
	end
	table.move(floats, 1, count, idx + 1, self.vertices)
	self.vertexIdx = idx + count
	self.numVertices += count // size
	self.numSetTexCoords = 0
end

-- proj(): the matrix that everything is drawn with. proj(matrix): sets it.
function VertexBatch3D.proj(self: VertexBatch3D, projModelView: any?): any
	if projModelView ~= nil then
		self.projField:set(projModelView)
	end
	return self.projField
end

-- flush(primitiveType) or flush(primitiveType, shader).
function VertexBatch3D.flush(self: VertexBatch3D, primitiveType: number, with: any?)
	if self.numVertices == 0 then
		return
	end
	local shader = with or self.shader
	shader:bind()
	shader:apply()
	shader:setUniformMatrix4("u_proj", self.projField.val)
	for i = 0, self.numTexCoords - 1 do
		shader:setUniformi("u_sampler" .. i, i)
	end
	self.mesh:setVertices(self.vertices, 0, self.vertexIdx)
	self.mesh:render(shader, primitiveType)

	self.numSetTexCoords = 0
	self.vertexIdx = 0
	self.numVertices = 0
end

function VertexBatch3D.getNumVertices(self: VertexBatch3D): number
	return self.numVertices
end

function VertexBatch3D.getMaxVertices(self: VertexBatch3D): number
	return self.maxVertices
end

function VertexBatch3D.dispose(self: VertexBatch3D)
	if self.ownsShader then
		self.shader:dispose()
	end
	self.mesh:dispose()
end

return VertexBatch3D
