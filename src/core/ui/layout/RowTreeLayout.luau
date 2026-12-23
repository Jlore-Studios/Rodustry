--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/layout/RowTreeLayout.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two layout overloads are one method.

-- Lays a tree out in rows, one per depth, each row's nodes packed from the left.
--
-- The translation: Java's private layout(node, depth, nexts) is layout with its optional arguments.
local IntSeq = require("../../arc/struct/IntSeq")
local Num = require("../../java/Num")
local TreeLayout = require("./TreeLayout")

local f32 = Num.f32

local RowTreeLayout = {}
RowTreeLayout.__index = RowTreeLayout

export type RowTreeLayout = typeof(setmetatable({}, RowTreeLayout))

function RowTreeLayout.new(): RowTreeLayout
	return setmetatable({}, RowTreeLayout)
end

function RowTreeLayout.layout(
	self: RowTreeLayout,
	node: TreeLayout.TreeNode,
	depthArg: number?,
	nextsArg: IntSeq.IntSeq?
)
	local depth = depthArg or 0
	local nexts: IntSeq.IntSeq = if nextsArg == nil then IntSeq.new() else nextsArg

	local size = f32(node.height * 5)

	if nexts.size < depth + 1 then
		nexts:ensureCapacity(depth + 1)
		nexts.size = depth + 1
	end

	node.x = f32(size * nexts:get(depth))
	node.y = f32(size * depth)
	nexts:incr(depth, 1)
	for _, child in node.children :: { any } do
		self:layout(child, depth + 1, nexts)
	end
end

return RowTreeLayout
