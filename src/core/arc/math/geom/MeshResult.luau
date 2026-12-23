--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/MeshResult.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

local FloatSeq = require("../../struct/FloatSeq")
local IntSeq = require("../../struct/IntSeq")

local MeshResult = {}
MeshResult.__index = MeshResult

type Fields = {
	vertices: FloatSeq.FloatSeq,
	indices: IntSeq.IntSeq,
}
export type MeshResult = typeof(setmetatable({} :: Fields, MeshResult))

function MeshResult.new(): MeshResult
	return setmetatable({ vertices = FloatSeq.new(), indices = IntSeq.new() } :: Fields, MeshResult)
end

return MeshResult
