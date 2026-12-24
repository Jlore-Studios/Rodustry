--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands in its place and only turns from picture to picture, all of a kind at once: the belts of conveyors. Drawn as sprites,
-- a thousand of them are most of what a frame of a base has to tell, though all that changed is which of four pictures they show.
--
-- One that draws itself (DrawList.stand, by Draw.stand) says each time where it stands, and which picture its kind shows now. The board
-- keeps it as a member of a group, whose members all show the same picture. The draw list gets one step for all of them, a CALL
-- { name = "board", groups = { Group } }, on the layer they are drawn on. They must not overlap each other.
--
-- A renderer has a sprite for each member and each picture, and shows those of the group's `frame`. It goes by a group's `ops`,
-- what changed since the last frame, in order: a Member joins at the end, or the one at a place (from 1) leaves, whose place the
-- last one takes. `total` counts them for all time, so a renderer that missed some knows it, and begins again from `members`.
--
-- What isn't drawn in a frame has left at its end (sweep).
--
-- What such things carry goes over it, too: the items on belts, each on a layer of its own by where it is. Whatever carries some has a Load
-- (DrawList.carry, by Draw.carry), the same one each time, with a table for each item in which a renderer keeps its sprite. The draw list
-- gets steps for them, each a CALL { name = "carried", all, from, to }, in one flush of a frame. `all` is the same for all steps:
-- { items, order, count, size }, where order has a number for each of the count items, first drawn first. Without what is over MANY it is
-- the item's place in items. A step is those from `from` to `to`.
local Board = {}
Board.__index = Board

export type Member = {
	board: any,
	group: any,
	place: number,
	turn: number,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
}

export type Group = {
	-- The pictures: texture regions, from 1. And what else its members have in common.
	regions: { any },
	kind: number,
	-- Which of them it shows, from 0, and the turn it said so.
	frame: number,
	turn: number,
	members: { Member },
	ops: { Member | number },
	total: number,
}

-- What is carried: a texture region, and where its middle is, x, y and the layer. The rest is a renderer's own.
export type Item = { region: any, at: vector, [string]: any }

export type Load = {
	count: number,
	-- From 1. There may be more than count.
	items: { Item },
	-- The turn it was last drawn in, its first item's place, and how many draws there were before it in the same flush.
	turn: number,
	first: number,
	after: number,
}

-- A number in `order`: the bits of layer + 16, as DrawList sorts by, times MANY, and below that the item's place.
local MANY = 2 ^ 21
Board.MANY = MANY
local LIFT = vector.create(0, 0, 16)
-- Between 32 and 64 a float's lowest bit is 2 ^ -18.
local STEPS = 2 ^ 18 * MANY

export type Board = typeof(setmetatable(
	{} :: {
		turn: number,
		-- The turn of the last step, the layer it is on, and the turn of the last that a flush has drawn.
		stepped: number,
		drawn: number,
		z: number,
		step: { name: string, groups: { Group } },
		-- By their pictures, then by their kind.
		known: { [any]: { [number]: Group } },
		-- What is carried in this turn, and whether the step for it has been told.
		load: { items: { Item }, order: { number }, count: number, size: number },
		loads: { Load },
		number: number,
		told: boolean,
	},
	Board
))

function Board.new(): Board
	return setmetatable(
		{
			turn = 1,
			stepped = 0,
			drawn = 0,
			z = 0,
			step = { name = "board", groups = {} },
			known = {},
			load = { items = {}, order = {}, count = 0, size = 0 },
			loads = {},
			number = 0,
			told = false,
		} :: any,
		Board
	)
end

-- Adds what a load has now. Each item is `size` by `size`. False if others in this turn are of another size, or if it was drawn in this
-- turn before.
function Board.carry(self: Board, load: Load, size: number, after: number): boolean
	local all, n = self.load, self.number + 1
	if load.turn == self.turn then
		return false
	elseif n == 1 then
		all.size = size
	elseif all.size ~= size then
		return false
	end
	local place = all.count
	self.number, self.loads[n] = n, load
	load.turn, load.first, load.after = self.turn, place + 1, after
	local items, order, own = all.items, all.order, load.items
	for i = 1, load.count do
		local item = own[i]
		place += 1
		items[place] = item
		order[place] = (item.at + LIFT).z * STEPS + place
	end
	all.count = place
	return true
end

-- Puts what is carried in order. Returns what its first and its last item sort by in DrawList, or nil if that can't be told.
function Board.sorted(self: Board): (number?, number?)
	local all = self.load
	local order, count = all.order, all.count
	for i = #order, count + 1, -1 do
		order[i] = nil
	end
	table.sort(order)
	local first, last = order[1] // MANY, order[count] // MANY
	if first >= 32 * 2 ^ 18 and last < 64 * 2 ^ 18 then
		-- The bits of 32 are 0x42000000.
		return 0x42000000 - 2 ^ 23 + first, 0x42000000 - 2 ^ 23 + last
	end
	return nil, nil
end

-- How many of the items are drawn before the request `i` of a flush, which sorts by so much more than the first item. On the same layer
-- what was drawn first is.
function Board.before(self: Board, more: number, i: number): number
	local all, loads = self.load, self.loads
	local order = all.order
	local low, high = 1, self.number + 1
	while low < high do
		local n = (low + high) // 2
		if loads[n].after < i then
			low = n + 1
		else
			high = n
		end
	end
	-- That many of the first loads were drawn before it.
	local place = if low > self.number then all.count + 1 else loads[low].first
	local key = (order[1] // MANY + more) * MANY + place
	low, high = 1, all.count + 1
	while low < high do
		local k = (low + high) // 2
		if order[k] < key then
			low = k + 1
		else
			high = k
		end
	end
	return low - 1
end

-- A step for some of the items.
function Board.part(self: Board, from: number, to: number): any
	return { name = "carried", all = self.load, from = from, to = to }
end

-- Forgets what is carried, which has been drawn some other way.
function Board.drop(self: Board)
	self.number, self.load.count = 0, 0
end

local function leave(member: Member)
	local group: Group = member.group
	local members, place = group.members, member.place
	local last = members[#members]
	members[place], last.place = last, place
	members[#members] = nil
	table.insert(group.ops, place)
	group.total += 1
	member.group = nil
end

-- One stands there, which hasn't until now or stood otherwise. Its owner has the member in its field `standing`. False if its group
-- shows another picture in this turn.
function Board.join(
	self: Board,
	owner: any,
	regions: { any },
	kind: number,
	frame: number,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
): boolean
	local member: Member? = owner.standing
	if member ~= nil and member.board == self and member.group ~= nil then
		leave(member)
	end
	local kinds = self.known[regions]
	if kinds == nil then
		kinds = {}
		self.known[regions] = kinds
	end
	local group = kinds[kind]
	if group == nil then
		group = { regions = regions, kind = kind, frame = frame, turn = 0, members = {}, ops = {}, total = 0 }
		kinds[kind] = group
		table.insert(self.step.groups, group)
	end
	if group.turn ~= self.turn then
		group.turn, group.frame = self.turn, frame
	elseif group.frame ~= frame then
		return false
	end
	local new: Member = {
		board = self,
		group = group,
		place = #group.members + 1,
		turn = self.turn,
		x = x,
		y = y,
		width = width,
		height = height,
		rotation = rotation,
	}
	owner.standing = new
	table.insert(group.members, new)
	table.insert(group.ops, new)
	group.total += 1
	return true
end

-- Ends a turn: who hasn't been drawn in it leaves.
function Board.sweep(self: Board)
	local turn, groups = self.turn, self.step.groups
	for _, group in groups do
		local members = group.members
		for place = #members, 1, -1 do
			if members[place].turn ~= turn then
				leave(members[place])
			end
		end
	end
end

-- Begins the next turn, once a renderer has seen the last one.
function Board.next(self: Board)
	self.turn += 1
	self.told = false
	-- Those of an earlier turn that had more.
	local loads, items = self.loads, self.load.items
	for n = #loads, self.number + 1, -1 do
		loads[n] = nil
	end
	for n = #items, self.load.count + 1, -1 do
		items[n] = nil
	end
	self:drop()
	local groups = self.step.groups
	for n = #groups, 1, -1 do
		local group = groups[n]
		if #group.members == 0 then
			table.remove(groups, n)
			self.known[group.regions][group.kind] = nil
			if next(self.known[group.regions]) == nil then
				self.known[group.regions] = nil
			end
		elseif #group.ops > 0 then
			table.clear(group.ops)
		end
	end
end

return Board
