--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/VertexAttribute.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats and unsigned bytes only, the types whose meshes are ported.

-- A single vertex attribute defined by its size and its alias: what the numbers of a Mesh's vertices are.
--
-- The aliases are Shader's statics upstream. packedNormal is OpenGL 3's, which the port has none of (Core.gl30).
local Gl = require("./Gl")

local VertexAttribute = {}
VertexAttribute.__index = VertexAttribute

type Fields = {
	-- the number of components this attribute has
	components: number,
	-- the OpenGL type of each component
	type: number,
	-- whether an integer type's values stand for 0 to 1
	normalized: boolean,
	-- the alias for the attribute used in a shader
	alias: string,
	-- the size (in bytes) of this attribute
	size: number,
}
export type VertexAttribute = typeof(setmetatable({} :: Fields, VertexAttribute))

-- VertexAttribute(components, alias) is new(components, nil, nil, alias).
function VertexAttribute.new(components: number, type: number?, normalized: boolean?, alias: string): VertexAttribute
	local kind = if type == nil then Gl.float else type
	if kind ~= Gl.float and kind ~= Gl.unsignedByte then
		error(`VertexAttribute: not yet ported (type {kind})`, 2)
	end
	return setmetatable(
		{
			components = components,
			type = kind,
			normalized = normalized == true,
			alias = alias,
			size = if kind == Gl.float then 4 * components else components,
		} :: Fields,
		VertexAttribute
	)
end

VertexAttribute.position = VertexAttribute.new(2, nil, nil, "a_position")
VertexAttribute.position3 = VertexAttribute.new(3, nil, nil, "a_position")
VertexAttribute.texCoords = VertexAttribute.new(2, nil, nil, "a_texCoord0")
VertexAttribute.normal = VertexAttribute.new(3, nil, nil, "a_normal")
VertexAttribute.color = VertexAttribute.new(4, Gl.unsignedByte, true, "a_color")
VertexAttribute.mixColor = VertexAttribute.new(4, Gl.unsignedByte, true, "a_mix_color")

return VertexAttribute
