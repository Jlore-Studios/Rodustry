--!strict
-- Rodustry: original file (GPL-3.0).
-- What VertexBatch3D and PlaneBatch3D (src/core/arc/graphics/g3d) keep between calls, read next to the Java. What they
-- draw is held to Java's by the planets' specs (tests/core/graphics/g3d).
local assert = require("../../../../assert")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../../drawn")
local Fill = require("../../../../../src/core/arc/graphics/g2d/Fill")
local keep = require("../../../../keep")
local PlaneBatch3D = require("../../../../../src/core/arc/graphics/g3d/PlaneBatch3D")
local VertexBatch3D = require("../../../../../src/core/arc/graphics/g3d/VertexBatch3D")

return keep({ Core }, {
	["a vertex from an array keeps the count of texture coordinates, as only vertex(x, y, z) forgets it"] = function()
		-- x, y, z, color, u and v, u and v
		local batch = VertexBatch3D.new(4, false, true, 2, {})
		batch:texCoord(1, 2)
		batch:vertex({ 3, 4, 5, 0, 6, 7, 8, 9 })
		-- The second pair of the second vertex: Java's numSetTexCoords is still 2.
		batch:texCoord(10, 11)
		assert.equal({ table.unpack(batch.vertices, 13, 16) }, { 0, 0, 10, 11 })
		batch:vertex(0, 0, 0)
		batch:texCoord(12, 13)
		assert.equal({ table.unpack(batch.vertices, 21, 24) }, { 12, 13, 0, 0 })
	end,

	["a plane's batch that discards draws nothing, until a sprite comes"] = function()
		local list = drawn.setup()
		local plane = PlaneBatch3D.new()
		local function meshes(): { number }
			local counts = {}
			for i = 0, list.count - 1 do
				local step = drawn.command(list, i)[2]
				if type(step) == "table" and step.name == "mesh" then
					table.insert(counts, step.count)
				end
			end
			return counts
		end
		list:begin()
		Draw.batch(plane, function()
			Fill.crect(0, 0, 5, 5)
			Draw.discard()
		end)
		assert.equal(meshes(), {})
		-- Upstream drops the count and not the vertices.
		Draw.batch(plane, function()
			Fill.crect(0, 0, 5, 5)
		end)
		assert.equal(meshes(), { 12 })
		assert.truthy(Core.batch == list)
	end,
})
