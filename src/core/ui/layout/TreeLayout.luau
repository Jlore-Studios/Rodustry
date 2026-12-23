--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/layout/TreeLayout.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; the interface is a type.

-- A way to lay out a tree: layout(root) sets every node's x and y. BranchTreeLayout, RadialTreeLayout and
-- RowTreeLayout do it. The tech tree's screen lays its nodes out with one.
--
-- The translation: the interface TreeLayout is the exported type, and its nested class TreeNode is
-- TreeLayout.TreeNode. A node's children are a Luau array (from 1), or nil where Java's are null.
local Num = require("../../java/Num")

local f32 = Num.f32

local TreeLayout = {}

export type TreeLayout = {
	layout: (self: any, root: any) -> (),
}

local TreeNode = {}
TreeNode.__index = TreeNode
TreeLayout.TreeNode = TreeNode

export type TreeNode = typeof(setmetatable(
	{} :: {
		width: number,
		height: number,
		x: number,
		y: number,

		-- should be initialized by user
		children: { any }?,
		parent: any,

		-- internal stuff
		mode: number,
		prelim: number,
		change: number,
		shift: number,
		cachedWidth: number,
		number: number,
		leaves: number,
		thread: any,
		ancestor: any,
	},
	TreeNode
))

-- Java's field initializers, for a subclass's constructor to run first.
function TreeNode.construct(self: any)
	self.width = 0
	self.height = 0
	self.x = 0
	self.y = 0
	self.children = nil
	self.parent = nil
	self.mode = 0
	self.prelim = 0
	self.change = 0
	self.shift = 0
	self.cachedWidth = -1
	self.number = -1
	self.leaves = 0
	self.thread = nil
	self.ancestor = nil
end

function TreeNode.new(): TreeNode
	local self = setmetatable({}, TreeNode) :: any
	TreeNode.construct(self)
	return self
end

function TreeNode.isLeaf(self: TreeNode): boolean
	return self.children == nil or #self.children == 0
end

function TreeNode.calcWidth(self: TreeNode): number
	local children = self.children
	if children == nil then
		return self.width
	end
	if self.cachedWidth > 0 then
		return self.cachedWidth
	end

	local cWidth = 0
	for _, node in children do
		cWidth = f32(cWidth + node:calcWidth())
	end
	self.cachedWidth = Num.max(self.width, cWidth)
	return self.cachedWidth
end

return TreeLayout
