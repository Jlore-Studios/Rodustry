--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A group's quad tree, filled when it is asked. Java fills the trees of all units and of all bullets in each update (EntityGroup.updatePhysics),
-- and most of them are thrown away unasked: what a turret or a bullet looks for is in its enemies' own trees (TeamData).
--
-- The tree has to be the one that Java would have, whose nodes, and with them the order of what it finds, come from where everything was at
-- updatePhysics. So note() keeps who was in the group and their boxes. fill() puts everyone back into them for as long as it fills.
-- What has moved, left the group or been made anew by its pool since then is in the tree as it is in Java's.
--
-- A shield asks the tree of bullets in every tick, and mostly none of its enemies' is near. shield() looks at who is in the tree instead.
local Intersector = require("../arc/math/geom/Intersector")
local Num = require("../java/Num")
local QuadTree = require("../arc/math/geom/QuadTree")
local Seq = require("../arc/struct/Seq")

local f32 = Num.f32

local LateTree = {}

-- Whether a tree has what is in the group as it is asked, where that is by then, so that nobody has to be noted. The host of a client sets it for a crowd
-- (src/view/FarUnits), whose server says what is hit.
LateTree.live = false

export type LateTree = {
	-- Whether the tree is still to be filled with these.
	waits: boolean,
	-- Who is in the tree, filled or not. Without `whole` it holds others.
	entities: Seq.Seq,
	whole: boolean,
	-- The group's own, if it is filled with what is in that (live).
	array: Seq.Seq?,
	xs: { number },
	ys: { number },
	sizes: { number },
}

function LateTree.new(): LateTree
	return { waits = false, entities = Seq.new(false, 32), whole = true, array = nil, xs = {}, ys = {}, sizes = {} }
end

-- Fills the tree with these entities, where they are now, once it is asked.
function LateTree.note(late: LateTree, tree: QuadTree.QuadTree, array: Seq.Seq)
	local entities, xs, ys, sizes = late.entities, late.xs, late.ys, late.sizes
	local items, size, plain = array.items, array.size, QuadTree.sized.hitbox
	entities:clear()
	late.waits, late.whole, late.array = false, false, nil
	if LateTree.live then
		if tree.totalObjects > 0 then
			tree:clear()
		end
		late.waits, late.array = true, array
		return
	end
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
	late.waits, late.whole = true, true
end

function LateTree.fill(late: LateTree, tree: QuadTree.QuadTree)
	late.waits = false
	if late.array ~= nil then
		tree:fill(late.array)
		return
	end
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
end

-- tree:intersect(...) for the shield of this team, a regular polygon that these are of, with its consumer, which takes only bullets of others
-- that can be absorbed and are in the polygon. Without one there is nothing to ask the tree for. What it finds goes by where a bullet is now, too,
-- so a single one can be handed over without it, if it is where it was noted: then the tree has it in a square that the shield reaches.
-- With two or more, the tree says which is the first.
function LateTree.shield(
	late: LateTree,
	group: any,
	team: any,
	sides: number,
	x: number,
	y: number,
	radius: number,
	rotation: number,
	consumer: (any) -> ()
)
	if late.array ~= nil then
		-- Backwards, as what is taken goes.
		local far, array = radius + 1, late.array :: Seq.Seq
		for i = array.size, 1, -1 do
			local bullet = array.items[i]
			local bx, by = if bullet ~= nil then bullet.x else x + 2 * far, if bullet ~= nil then bullet.y else y
			if math.abs(bx - x) < far and math.abs(by - y) < far and bullet.team ~= team then
				local type_ = bullet.type
				if
					type_ == nil
					or type_.absorbable and Intersector.isInRegularPolygon(sides, x, y, radius, rotation, bx, by)
				then
					consumer(bullet)
				end
			end
		end
		return
	end
	-- others may have been put into it since it was filled
	local only, alone = nil :: any, late.whole and (late.waits or group.treeField.totalObjects == late.entities.size)
	if alone then
		-- its corners are at its radius, but for the last bits of a float
		local far = radius + 1
		local left, right, bottom, top = x - far, x + far, y - far, y + far
		local xs, ys, sizes = late.xs, late.ys, late.sizes
		local items = late.entities.items
		for i = 1, late.entities.size do
			local bullet = items[i]
			local bx, by = bullet.x, bullet.y
			if bx > left and bx < right and by > bottom and by < top and bullet.team ~= team then
				local type_ = bullet.type
				if
					type_ == nil
					or type_.absorbable and Intersector.isInRegularPolygon(sides, x, y, radius, rotation, bx, by)
				then
					if only ~= nil or type_ == nil or xs[i] ~= bx or ys[i] ~= by or sizes[i] ~= bullet.hitSize then
						alone = false
						break
					end
					only = bullet
				end
			end
		end
	end
	if not alone then
		local size = f32(radius * 2)
		group:intersect(f32(x - radius), f32(y - radius), size, size, consumer)
	elseif only ~= nil then
		consumer(only)
	end
end

return LateTree
