--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/layout/BranchTreeLayout.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; float steps are rounded with Num.f32.

-- Algorithm taken from TreeLayout (https://github.com/abego/treelayout): a compact layered layout, each level's nodes
-- on a line and each parent centered over its children.
--
-- The translation: Java's private methods are module functions a subclass could override too, as nothing calls them
-- from outside. A layout reused for a second tree keeps its level sizes and bounds, as Java's does.
local FloatSeq = require("../../arc/struct/FloatSeq")
local JavaEnum = require("../../java/JavaEnum")
local Num = require("../../java/Num")
local Rect = require("../../arc/math/geom/Rect")
local TreeLayout = require("./TreeLayout")

local f32 = Num.f32

-- Float.MAX_VALUE, and Float.MIN_VALUE, which is the smallest positive float, not the lowest.
local MAX_VALUE = Num.intBitsToFloat(0x7f7fffff)
local MIN_VALUE = Num.intBitsToFloat(1)

type TreeNode = TreeLayout.TreeNode

local TreeLocation = table.freeze({
	top = JavaEnum.value("top", 0),
	left = JavaEnum.value("left", 1),
	bottom = JavaEnum.value("bottom", 2),
	right = JavaEnum.value("right", 3),
})

local TreeAlignment = table.freeze({
	center = JavaEnum.value("center", 0),
	towardsRoot = JavaEnum.value("towardsRoot", 1),
	awayFromRoot = JavaEnum.value("awayFromRoot", 2),
})

local BranchTreeLayout = {}
BranchTreeLayout.__index = BranchTreeLayout
BranchTreeLayout.TreeLocation = TreeLocation
BranchTreeLayout.TreeAlignment = TreeAlignment

export type BranchTreeLayout = typeof(setmetatable(
	{} :: {
		rootLocation: JavaEnum.Value,
		alignment: JavaEnum.Value,
		gapBetweenLevels: number,
		gapBetweenNodes: number,
		sizeOfLevel: FloatSeq.FloatSeq,
		boundsLeft: number,
		boundsRight: number,
		boundsTop: number,
		boundsBottom: number,
	},
	BranchTreeLayout
))

function BranchTreeLayout.new(): BranchTreeLayout
	return setmetatable({
		rootLocation = TreeLocation.top,
		alignment = TreeAlignment.awayFromRoot,
		gapBetweenLevels = 10,
		gapBetweenNodes = 10,
		sizeOfLevel = FloatSeq.new(),
		boundsLeft = MAX_VALUE,
		boundsRight = MIN_VALUE,
		boundsTop = MAX_VALUE,
		boundsBottom = MIN_VALUE,
	}, BranchTreeLayout)
end

function BranchTreeLayout.layout(self: BranchTreeLayout, root: TreeNode)
	self:firstWalk(root, nil)
	self:calcSizeOfLevels(root, 0)
	self:secondWalk(root, -root.prelim, 0, 0)
end

function BranchTreeLayout.getWidthOrHeightOfNode(
	_self: BranchTreeLayout,
	treeNode: TreeNode,
	returnWidth: boolean
): number
	return if returnWidth then treeNode:calcWidth() else treeNode.height
end

function BranchTreeLayout.getNodeThickness(self: BranchTreeLayout, treeNode: TreeNode): number
	return self:getWidthOrHeightOfNode(treeNode, not self:isLevelChangeInYAxis())
end

function BranchTreeLayout.getNodeSize(self: BranchTreeLayout, treeNode: TreeNode): number
	return self:getWidthOrHeightOfNode(treeNode, self:isLevelChangeInYAxis())
end

function BranchTreeLayout.isLevelChangeInYAxis(self: BranchTreeLayout): boolean
	return self.rootLocation == TreeLocation.top or self.rootLocation == TreeLocation.bottom
end

function BranchTreeLayout.getLevelChangeSign(self: BranchTreeLayout): number
	return if self.rootLocation == TreeLocation.bottom or self.rootLocation == TreeLocation.right then -1 else 1
end

function BranchTreeLayout.updateBounds(self: BranchTreeLayout, node: TreeNode, centerX: number, centerY: number)
	local halfWidth = f32(node.width / 2)
	local halfHeight = f32(node.height / 2)
	local left = f32(centerX - halfWidth)
	local right = f32(centerX + halfWidth)
	local top = f32(centerY - halfHeight)
	local bottom = f32(centerY + halfHeight)
	if self.boundsLeft > left then
		self.boundsLeft = left
	end
	if self.boundsRight < right then
		self.boundsRight = right
	end
	if self.boundsTop > top then
		self.boundsTop = top
	end
	if self.boundsBottom < bottom then
		self.boundsBottom = bottom
	end
end

-- The laid out nodes' bounds. Upstream's rectangle runs from the bottom to the top, so its height is negative.
function BranchTreeLayout.getBounds(self: BranchTreeLayout): Rect.Rect
	return Rect.new(
		self.boundsLeft,
		self.boundsBottom,
		f32(self.boundsRight - self.boundsLeft),
		f32(self.boundsTop - self.boundsBottom)
	)
end

function BranchTreeLayout.calcSizeOfLevels(self: BranchTreeLayout, node: TreeNode, level: number)
	local oldSize
	if self.sizeOfLevel.size <= level then
		self.sizeOfLevel:add(0)
		oldSize = 0
	else
		oldSize = self.sizeOfLevel:get(level)
	end

	local size = self:getNodeThickness(node)
	if oldSize < size then
		self.sizeOfLevel:set(level, size)
	end

	if not node:isLeaf() then
		for _, child in node.children :: { any } do
			self:calcSizeOfLevels(child, level + 1)
		end
	end
end

function BranchTreeLayout.getLevelCount(self: BranchTreeLayout): number
	return self.sizeOfLevel.size
end

function BranchTreeLayout.getGapBetweenNodes(self: BranchTreeLayout, _a: TreeNode, _b: TreeNode): number
	return self.gapBetweenNodes
end

function BranchTreeLayout.getSizeOfLevel(self: BranchTreeLayout, level: number): number
	if not (level >= 0) then
		error("level must be >= 0", 2)
	end
	if not (level < self:getLevelCount()) then
		error("level must be < levelCount", 2)
	end

	return self.sizeOfLevel:get(level)
end

function BranchTreeLayout.getAncestor(_self: BranchTreeLayout, node: TreeNode): TreeNode
	return if node.ancestor ~= nil then node.ancestor else node
end

function BranchTreeLayout.getDistance(self: BranchTreeLayout, v: TreeNode, w: TreeNode): number
	local sizeOfNodes = f32(self:getNodeSize(v) + self:getNodeSize(w))

	return f32(f32(sizeOfNodes / 2) + self:getGapBetweenNodes(v, w))
end

function BranchTreeLayout.nextLeft(_self: BranchTreeLayout, v: TreeNode): TreeNode?
	return if v:isLeaf() then v.thread else (v.children :: { any })[1]
end

function BranchTreeLayout.nextRight(_self: BranchTreeLayout, v: TreeNode): TreeNode?
	if v:isLeaf() then
		return v.thread
	end
	local children = v.children :: { any }
	return children[#children]
end

function BranchTreeLayout.getNumber(_self: BranchTreeLayout, node: TreeNode, parentNode: TreeNode): number
	if node.number == -1 then
		local number = 1
		for _, child in parentNode.children :: { any } do
			child.number = number
			number += 1
		end
	end
	return node.number
end

-- Java's ancestor(...).
function BranchTreeLayout.ancestor(
	self: BranchTreeLayout,
	vIMinus: TreeNode,
	parentOfV: TreeNode,
	defaultAncestor: TreeNode
): TreeNode
	local ancestor = self:getAncestor(vIMinus)
	return if ancestor.parent == parentOfV then ancestor else defaultAncestor
end

function BranchTreeLayout.moveSubtree(
	self: BranchTreeLayout,
	wMinus: TreeNode,
	wPlus: TreeNode,
	parent: TreeNode,
	shift: number
)
	local subtrees = self:getNumber(wPlus, parent) - self:getNumber(wMinus, parent)
	local share = f32(shift / subtrees)
	wPlus.change = f32(wPlus.change - share)
	wPlus.shift = f32(wPlus.shift + shift)
	wMinus.change = f32(wMinus.change + share)
	wPlus.prelim = f32(wPlus.prelim + shift)
	wPlus.mode = f32(wPlus.mode + shift)
end

function BranchTreeLayout.apportion(
	self: BranchTreeLayout,
	v: TreeNode,
	defaultAncestor: TreeNode,
	leftSibling: TreeNode?,
	parentOfV: TreeNode
): TreeNode
	if leftSibling == nil then
		return defaultAncestor
	end

	local vOPlus: any = v
	local vIPlus: any = v
	local vIMinus: any = leftSibling

	local vOMinus: any = (parentOfV.children :: { any })[1]

	local sIPlus = vIPlus.mode
	local sOPlus = vOPlus.mode
	local sIMinus = vIMinus.mode
	local sOMinus = vOMinus.mode

	local nextRightVIMinus: any = self:nextRight(vIMinus)
	local nextLeftVIPlus: any = self:nextLeft(vIPlus)

	while nextRightVIMinus ~= nil and nextLeftVIPlus ~= nil do
		vIMinus = nextRightVIMinus
		vIPlus = nextLeftVIPlus
		vOMinus = self:nextLeft(vOMinus)
		vOPlus = self:nextRight(vOPlus)
		vOPlus.ancestor = v
		local shift =
			f32(f32(f32(vIMinus.prelim + sIMinus) - f32(vIPlus.prelim + sIPlus)) + self:getDistance(vIMinus, vIPlus))

		if shift > 0 then
			self:moveSubtree(self:ancestor(vIMinus, parentOfV, defaultAncestor), v, parentOfV, shift)
			sIPlus = f32(sIPlus + shift)
			sOPlus = f32(sOPlus + shift)
		end
		sIMinus = f32(sIMinus + vIMinus.mode)
		sIPlus = f32(sIPlus + vIPlus.mode)
		sOMinus = f32(sOMinus + vOMinus.mode)
		sOPlus = f32(sOPlus + vOPlus.mode)

		nextRightVIMinus = self:nextRight(vIMinus)
		nextLeftVIPlus = self:nextLeft(vIPlus)
	end

	if nextRightVIMinus ~= nil and self:nextRight(vOPlus) == nil then
		vOPlus.thread = nextRightVIMinus
		vOPlus.mode = f32(vOPlus.mode + f32(sIMinus - sOPlus))
	end

	if nextLeftVIPlus ~= nil and self:nextLeft(vOMinus) == nil then
		vOMinus.thread = nextLeftVIPlus
		vOMinus.mode = f32(vOMinus.mode + f32(sIPlus - sOMinus))
		defaultAncestor = v
	end
	return defaultAncestor
end

function BranchTreeLayout.executeShifts(_self: BranchTreeLayout, v: TreeNode)
	local shift = 0
	local change = 0

	local children = v.children :: { any }
	for i = #children, 1, -1 do
		local w = children[i]
		change = f32(change + w.change)
		w.prelim = f32(w.prelim + shift)
		w.mode = f32(w.mode + shift)
		shift = f32(shift + f32(w.shift + change))
	end
end

function BranchTreeLayout.firstWalk(self: BranchTreeLayout, v: TreeNode, leftSibling: TreeNode?)
	if v:isLeaf() then
		if leftSibling ~= nil then
			v.prelim = f32(leftSibling.prelim + self:getDistance(v, leftSibling))
		end
	else
		local children = v.children :: { any }
		local defaultAncestor = children[1]
		local previousChild = nil
		for _, w in children do
			self:firstWalk(w, previousChild)
			defaultAncestor = self:apportion(w, defaultAncestor, previousChild, v)
			previousChild = w
		end
		self:executeShifts(v)
		local midpoint = f32(f32(children[1].prelim + children[#children].prelim) / 2)
		if leftSibling ~= nil then
			v.prelim = f32(leftSibling.prelim + self:getDistance(v, leftSibling))
			v.mode = f32(v.prelim - midpoint)
		else
			v.prelim = midpoint
		end
	end
end

function BranchTreeLayout.secondWalk(self: BranchTreeLayout, v: TreeNode, m: number, level: number, levelStart: number)
	local levelChangeSign = self:getLevelChangeSign()
	local levelChangeOnYAxis = self:isLevelChangeInYAxis()
	local levelSize = self:getSizeOfLevel(level)

	local x = f32(v.prelim + m)

	local y
	if self.alignment == TreeAlignment.center then
		y = f32(levelStart + levelChangeSign * f32(levelSize / 2))
	elseif self.alignment == TreeAlignment.towardsRoot then
		y = f32(levelStart + levelChangeSign * f32(self:getNodeThickness(v) / 2))
	else
		y = f32(f32(levelStart + levelSize) - levelChangeSign * f32(self:getNodeThickness(v) / 2))
	end

	if not levelChangeOnYAxis then
		x, y = y, x
	end

	v.x = x
	v.y = y
	self:updateBounds(v, x, y)

	if not v:isLeaf() then
		local nextLevelStart = f32(levelStart + f32(levelSize + self.gapBetweenLevels) * levelChangeSign)
		for _, w in v.children :: { any } do
			self:secondWalk(w, f32(m + v.mode), level + 1, nextLevelStart)
		end
	end
end

return BranchTreeLayout
