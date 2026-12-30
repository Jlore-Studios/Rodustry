--!strict
-- Rodustry: original file (GPL-3.0).
-- SunMesh.later: a sun's mesh is made when it is drawn, or when a host has it made, once, and is the same as upstream's.
local assert = require("../../../assert")
local Color = require("../../../../src/core/arc/graphics/Color")
local HexMesh = require("../../../../src/core/graphics/g3d/HexMesh")
local SunMesh = require("../../../../src/core/graphics/g3d/SunMesh")

local function sun(): any
	return SunMesh.new(
		{ radius = 4 },
		2,
		5,
		0.3,
		1.7,
		1.2,
		1,
		1.1,
		{ Color.valueOf("ff7a38"), Color.valueOf("ffc64c") }
	)
end

local function numbers(mesh: any): { number }
	local out = {}
	local vertices = mesh.mesh.vertices.data
	for i = 0, buffer.len(vertices) // 4 - 1 do
		out[i + 1] = buffer.readu32(vertices, i * 4)
	end
	return out
end

return {
	["a mesh that waits is made once, and is the one that upstream makes at once"] = function()
		local render, drawn = HexMesh.render, 0
		HexMesh.render = function()
			drawn += 1
		end
		local ok, why = pcall(function()
			local now = sun()
			SunMesh.later = true
			local later, gone = sun(), sun()
			assert.equal(later.mesh, nil)
			later:render(nil, nil, nil)
			local mesh = later.mesh
			assert.equal(numbers(later), numbers(now))
			later:make()
			later:render(nil, nil, nil)
			assert.truthy(rawequal(later.mesh, mesh))
			assert.equal(drawn, 2)
			gone:dispose()
			gone:render(nil, nil, nil)
			assert.equal({ gone.mesh == nil, drawn }, { true, 2 })
		end)
		HexMesh.render, SunMesh.later = render, false
		assert.truthy(ok, why)
	end,
}
