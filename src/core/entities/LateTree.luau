--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A group's quad tree, filled when it is asked. Java fills the trees of all units and of all bullets in each update (EntityGroup.updatePhysics),
-- and most of them are thrown away unasked: what a turret or a bullet looks for is in its enemies' own trees (TeamData).
--
-- The tree has to be the one that Java would have, whose nodes, and with them the order of what it finds, come from where everything was at
-- updatePhysics. So note() keeps who was in the group and their boxes. fill() puts everyone back into them for as long as it fills.
-- What has moved, left the group or been made anew by its pool since then is in the tree as it is in Java's.
local QuadTree = require("../arc/math/geom/QuadTree")
local Seq = require("../arc/struct/Seq")

local LateTree = {}

export type LateTree = {
	-- Whether the tree is still to be filled with these.
	waits: boolean,
	entities: Seq.Seq,
	xs: { number },
	ys: { number },
	sizes: { number },
}

function LateTree.new(): LateTree
	return { waits = false, entities = Seq.new(false, 32), xs = {}, ys = {}, sizes = {} }
end

-- Fills the tree with these entities, where they are now, once it is asked.
function LateTree.note(late: LateTree, tree: QuadTree.QuadTree, array: Seq.Seq)
	local entities, xs, ys, sizes = late.entities, late.xs, late.ys, late.sizes
	local items, size, plain = array.items, array.size, QuadTree.sized.hitbox
	entities:clear()
	late.waits = false
	for i = 1, size do
		local entity = items[i]
		if plain == nil or entity.hitbox ~= plain then
			-- One whose box isn't its hitSize around it.
			entities:clear()
			tree:fill(array)
			return
		end
		xs[i], ys[i], sizes[i] = entity.x, entity.y, entity.hitSize
	end
	entities:addAll(array)
	-- What it was filled with last isn't held on to.
	if tree.totalObjects > 0 then
		tree:clear()
	end
	late.waits = true
end

function LateTree.fill(late: LateTree, tree: QuadTree.QuadTree)
	late.waits = false
	local entities, xs, ys, sizes = late.entities, late.xs, late.ys, late.sizes
	local items, size = entities.items, entities.size
	local function swap(i: number)
		local entity = items[i]
		entity.x, xs[i] = xs[i], entity.x
		entity.y, ys[i] = ys[i], entity.y
		entity.hitSize, sizes[i] = sizes[i], entity.hitSize
	end
	for i = 1, size do
		swap(i)
	end
	tree:fill(entities)
	-- Backwards, for one that is in the group twice.
	for i = size, 1, -1 do
		swap(i)
	end
	entities:clear()
end

return LateTree
