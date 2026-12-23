--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/layout/RadialTreeLayout.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Lays a tree out in rings around its root, each node's share of its parent's arc as wide as its share of the leaves.
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ObjectSet = require("../../arc/struct/ObjectSet")
local Queue = require("../../arc/struct/Queue")
local TreeLayout = require("./TreeLayout")

local f32 = Num.f32

local F2_4 = f32(2.4)
local F20_4 = f32(20.4)

local RadialTreeLayout = {}
RadialTreeLayout.__index = RadialTreeLayout

export type RadialTreeLayout = typeof(setmetatable({} :: { startRadius: number, delta: number }, RadialTreeLayout))

local visited = ObjectSet.new()
local queue = Queue.new()

function RadialTreeLayout.new(): RadialTreeLayout
	return setmetatable({ startRadius = 0, delta = 0 }, RadialTreeLayout)
end

function RadialTreeLayout.layout(self: RadialTreeLayout, root: TreeLayout.TreeNode)
	self.startRadius = f32(root.height * F2_4)
	self.delta = f32(root.height * F20_4)

	self:bfs(root, true)

	local all = ObjectSet.new(visited)
	for _, node in all do
		node.leaves = self:bfs(node, false)
	end

	self:radialize(root, self.startRadius, 0, 360)
end

function RadialTreeLayout.radialize(
	self: RadialTreeLayout,
	root: TreeLayout.TreeNode,
	radius: number,
	from: number,
	to: number
)
	local angle = from

	for _, child in root.children :: { any } do
		local nextAngle = f32(angle + f32(f32(child.leaves / root.leaves) * f32(to - from)))

		local middle = f32(f32(f32(angle + nextAngle) / 2) * Mathf.degRad)
		local x = f32(radius * Mathf.cos(middle))
		local y = f32(radius * Mathf.sin(middle))

		child.x = x
		child.y = y

		if #child.children > 0 then
			self:radialize(child, f32(radius + self.delta), angle, nextAngle)
		end
		angle = nextAngle
	end
end

function RadialTreeLayout.bfs(_self: RadialTreeLayout, node: TreeLayout.TreeNode, assign: boolean): number
	visited:clear()
	queue:clear()
	if assign then
		node.number = 0
	end
	local leaves = 0

	visited:add(node)
	queue:addFirst(node)

	while not queue:isEmpty() do
		local current = queue:removeFirst()
		if #current.children == 0 then
			leaves += 1
		end

		for _, child in current.children do
			if assign then
				child.number = current.number + 1
			end
			if visited:add(child) then
				queue:addLast(child)
			end
		end
	end

	return leaves
end

return RadialTreeLayout
