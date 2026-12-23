--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Mesh.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no GL: its vertices are in a buffer, and render is a step of the draw list.

-- A Mesh holds vertices composed of attributes, and optionally indices which specify which vertices define a triangle.
-- (mzechner, Dave Clayton <contact@redskyforge.com> and Xoppa wrote upstream's.)
--
-- render(shader, primitive) is the step
--   { name = "mesh", mesh, vertices, vertexCount, indices, primitive, offset, count, shader }
-- of the draw list (src/view/DrawList). vertices is a buffer of vertexCount vertices, mesh.vertexSize bytes each: what
-- mesh.attributes says, one after another, floats and packed colors as Java has them. With indices, a buffer of
-- unsigned 16-bit numbers, the primitive's corners are the vertices of the count indices from offset. Without, they
-- are the count vertices from offset. shader is a copy of what the shader's uniforms are now (gl/Shader). The buffers
-- don't change after a step has them, but for a mesh its owner writes to in place (getVerticesBuffer): setVertices puts
-- its vertices in a new one. So a host can keep what it makes of a buffer for as long as the mesh isn't disposed.
--
-- The translation:
--   - VertexData and IndexData, and java.nio's buffers, are FloatBuffer and ShortBuffer here, as much as is used:
--     position(), limit() and capacity() read, setPosition and setLimit write, and put(array, offset, length).
--   - The vertex array objects and binding are GL's.
local Core = require("../Core")

local Mesh = {}
Mesh.__index = Mesh

type NumberBuffer = {
	data: buffer,
	size: number,
	at: number,
	last: number,
	max: number,
}

local NumberBuffer = {}
NumberBuffer.__index = NumberBuffer

local function numberBuffer(size: number, capacity: number): any
	return setmetatable(
		{ data = buffer.create(size * capacity), size = size, at = 0, last = 0, max = capacity } :: NumberBuffer,
		NumberBuffer
	)
end

function NumberBuffer.position(self: any): number
	return self.at
end

function NumberBuffer.limit(self: any): number
	return self.last
end

function NumberBuffer.capacity(self: any): number
	return self.max
end

function NumberBuffer.setPosition(self: any, position: number)
	if position < 0 or position > self.last then
		error("IllegalArgumentException: newPosition > limit", 2)
	end
	self.at = position
end

function NumberBuffer.setLimit(self: any, limit: number)
	if limit < 0 or limit > self.max then
		error("IllegalArgumentException: newLimit > capacity", 2)
	end
	self.last = limit
	self.at = math.min(self.at, limit)
end

-- put(array) and put(array, offset, length): offset is from 0.
function NumberBuffer.put(self: any, array: { number }, offset: number?, length: number?)
	local from, count = offset or 0, length or #array
	local at, data = self.at, self.data
	if count > self.last - at then
		error("BufferOverflowException", 2)
	end
	if self.size == 4 then
		for i = 0, count - 1 do
			buffer.writef32(data, (at + i) * 4, array[from + i + 1])
		end
	else
		for i = 0, count - 1 do
			buffer.writeu16(data, (at + i) * 2, array[from + i + 1])
		end
	end
	self.at = at + count
end

-- get(index).
function NumberBuffer.get(self: any, index: number): number
	return if self.size == 4 then buffer.readf32(self.data, index * 4) else buffer.readu16(self.data, index * 2)
end

export type Mesh = typeof(setmetatable(
	{} :: {
		vertexSize: number,
		attributes: { any },
		vertices: any,
		indices: any,
		disposed: boolean,
	},
	Mesh
))

-- Creates a new Mesh with the given attributes.
-- @param isStatic whether this mesh is static or not. Allows for internal optimizations.
-- @param maxVertices the maximum number of vertices this mesh can hold
-- @param maxIndices the maximum number of indices this mesh can hold
-- @param attributes the VertexAttributes, a Luau array.
function Mesh.new(_isStatic: boolean, maxVertices: number, maxIndices: number, attributes: { any }): Mesh
	local count = 0
	for _, attribute in attributes do
		count += attribute.size
	end
	return setmetatable({
		-- The size of one vertex, in bytes.
		vertexSize = count,
		-- Do not modify.
		attributes = attributes,
		vertices = numberBuffer(4, count / 4 * maxVertices),
		indices = numberBuffer(2, maxIndices),
		disposed = false,
	}, Mesh)
end

-- Sets the vertices of this Mesh: count floats of vertices from offset, or all.
function Mesh.setVertices(self: Mesh, vertices: { number }, offset: number?, count: number?): Mesh
	local length = count or #vertices
	local max = self.vertices.max
	if length > max then
		error("BufferOverflowException", 2)
	end
	-- A new buffer of just the vertices, since a step may have the one before.
	local into = numberBuffer(4, length)
	into:setLimit(length)
	into:put(vertices, offset, length)
	into:setPosition(0)
	into.max = max
	self.vertices = into
	return self
end

-- The number of defined indices
function Mesh.getNumIndices(self: Mesh): number
	return self.indices:limit()
end

-- The number of defined vertices
function Mesh.getNumVertices(self: Mesh): number
	return self.vertices:limit() * 4 // self.vertexSize
end

-- The maximum number of vertices this mesh can hold
function Mesh.getMaxVertices(self: Mesh): number
	return self.vertices:capacity() * 4 // self.vertexSize
end

-- The maximum number of indices this mesh can hold
function Mesh.getMaxIndices(self: Mesh): number
	return self.indices:capacity()
end

-- The size of a single vertex in bytes
function Mesh.getVertexSize(self: Mesh): number
	return self.vertexSize
end

-- Renders the mesh using the given primitive type (Gl.triangles). offset specifies the offset into either the vertex
-- buffer or the index buffer depending on whether indices are defined, and count the number of vertices or indices to
-- use: all, without them.
function Mesh.render(self: Mesh, shader: any, primitiveType: number, offset: number?, count: number?)
	local indexed = self:getMaxIndices() > 0
	local length = count or (if indexed then self:getNumIndices() else self:getNumVertices())
	if length == 0 then
		return
	end
	Core.batch:call({
		name = "mesh",
		mesh = self,
		vertices = self.vertices.data,
		vertexCount = self:getNumVertices(),
		indices = if indexed then self.indices.data else nil,
		primitive = primitiveType,
		offset = offset or 0,
		count = length,
		shader = shader:snapshot(),
	})
end

-- Tells a host, by disposed, that no later frame draws it.
function Mesh.dispose(self: Mesh)
	self.disposed = true
end

-- Disposable's default, which upstream's Mesh leaves as it is.
function Mesh.isDisposed(_self: Mesh): boolean
	return false
end

-- The buffer holding the vertices
function Mesh.getVerticesBuffer(self: Mesh): any
	return self.vertices
end

-- The buffer holding the indices
function Mesh.getIndicesBuffer(self: Mesh): any
	return self.indices
end

return Mesh
