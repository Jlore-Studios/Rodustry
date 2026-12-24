--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/Batch.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no mesh, shader uniforms or GL; draw's overloads take their own names.

-- Base batch class. Provides the state every draw call reads: the color, the mix color, the blending, the shader, the
-- layer and the matrices. src/view/DrawList is the one that draws: it writes a list of sprites for a renderer.
--
-- The translation:
--   - draw(region, ...) keeps its name, draw(texture, vertices, offset, count) is drawVertices, and draw(Runnable) is
--     drawRunnable.
--   - setSort and the rest are Java's protected methods, which Draw calls from the same package.
--   - A batch's mesh, index and last texture, setupMatrices and dispose are GL's (tracker reason gl-rendering).
--   - blit and stencil are the port's: what Draw.blit and Draw's stencils do through Gl upstream goes through the
--     batch here, since the batch is what stands between the drawing code and the renderer.
local Blending = require("../Blending")
local Color = require("../Color")
local Mat = require("../../math/Mat")

local Batch = {}
Batch.__index = Batch

export type Batch = any

local function abstract(what: string): never
	error(`AbstractMethodError: Batch.{what}`, 3)
end

function Batch.construct(self: Batch)
	self.zField = 0

	self.transformMatrix = Mat.new()
	self.projectionMatrix = Mat.new()

	self.blending = Blending.normal

	-- Java's shader, which a batch makes for itself.
	self.defaultShader = nil
	self.customShader = nil
	self.apply = false

	self.colorPacked = Color.whiteFloatBits
	self.mixColorPacked = Color.clearFloatBits
end

function Batch.z(self: Batch, z: number)
	self.zField = z
end

-- Enables or disables Z-sorting. Flushes the batch. Only does something on supported batches.
function Batch.setSort(_self: Batch, _sort: boolean) end

function Batch.setPackedColor(self: Batch, packedColor: number)
	self.colorPacked = packedColor
end

function Batch.getPackedColor(self: Batch): number
	return self.colorPacked
end

function Batch.setPackedMixColor(self: Batch, packedColor: number)
	self.mixColorPacked = packedColor
end

function Batch.getPackedMixColor(self: Batch): number
	return self.mixColorPacked
end

-- Java's draw(Texture, float[], int, int): count floats from offset (from 0) in vertices, 24 to a quad: x, y, packed
-- color, u, v, packed mix color for each corner.
function Batch.drawVertices(_self: Batch, _texture: any, _vertices: { number }, _offset: number, _count: number)
	abstract("draw(Texture, float[], int, int)")
end

-- Java's draw(TextureRegion, ...): x and y are the bottom left corner, and the origin, which it rotates around, is
-- relative to them.
function Batch.draw(
	_self: Batch,
	_region: any,
	_x: number,
	_y: number,
	_originX: number,
	_originY: number,
	_width: number,
	_height: number,
	_rotation: number
)
	abstract("draw(TextureRegion, ...)")
end

function Batch.drawRunnable(_self: Batch, request: () -> ())
	request()
end

function Batch.flush(_self: Batch)
	abstract("flush()")
end

-- Discards any pending sprites.
function Batch.discard(_self: Batch) end

function Batch.setBlending(self: Batch, blending: any)
	if self.blending ~= blending then
		self:flush()
	end
	self.blending = blending
end

function Batch.getBlending(self: Batch): any
	return self.blending
end

function Batch.getProjection(self: Batch): any
	return self.projectionMatrix
end

function Batch.getTransform(self: Batch): any
	return self.transformMatrix
end

function Batch.setProjection(self: Batch, projection: any)
	self:flush()
	self.projectionMatrix:set(projection)
end

function Batch.setTransform(self: Batch, transform: any)
	self:flush()
	self.transformMatrix:set(transform)
end

function Batch.setShader(self: Batch, shader: any?, apply: boolean?)
	self:flush()
	self.customShader = shader
	self.apply = apply ~= false
end

function Batch.getShader(self: Batch): any?
	return if self.customShader == nil then self.defaultShader else self.customShader
end

-- The port's: draws a texture, or what is on the screen when it is nil, over the whole screen with a shader.
function Batch.blit(_self: Batch, _texture: any?, _shader: any)
	abstract("blit")
end

-- The port's: an empty list of the batch's kind, for what is drawn once and kept: { name = "list", list = ... } in a call
-- draws it (src/view/DrawList).
function Batch.newList(_self: Batch): any
	return abstract("newList")
end

-- The port's: of a list that newList gave, once all is drawn that is to be in it: the list to keep in its place, which stays
-- as it is and may take less memory.
function Batch.seal(self: Batch): any
	return self
end

-- The port's: what the lists of a batch's kind that are packed together share, and seal for one of them. It may take less memory
-- than sealed, and longer to read. With stamps the list that was packed is empty after, for the next.
function Batch.newStamps(_self: Batch): any
	return nil
end

function Batch.pack(self: Batch, _stamps: any): any
	return self:seal()
end

-- The port's: whose what comes next is, until it is another's: an entity's, with x and y, or nil. A host can then show it
-- where the entity has gone since, without drawing it again (src/view/DrawList). Returns false if the entity needn't draw,
-- since nothing of it can be seen.
function Batch.own(_self: Batch, _entity: any?): boolean
	return true
end

-- The port's: a step between draws that Gl does upstream, for whatever renders the list.
function Batch.call(_self: Batch, _what: any)
	abstract("call")
end

-- The port's: Draw's stencil steps, "begin", "contents" and "end".
function Batch.stencil(_self: Batch, _step: string)
	abstract("stencil")
end

return Batch
