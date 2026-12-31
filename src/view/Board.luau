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
-- What isn't drawn in a frame has left at its end (sweep). But who is only out of sight (board.box, all of which is drawn), and would be seen if the view
-- were as wide as it was a while ago, stays and turns with the others: nobody sees it, and as a camera zooms in and out hundreds would leave and
-- join, for which a renderer makes their lines anew. What a camera flies away from leaves at once.
local Board = {}
Board.__index = Board

-- For how many turns the widest view counts, and as many more at most.
local KEEP = 60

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

export type Board = typeof(setmetatable(
	{} :: {
		turn: number,
		-- The turn of the last step, that of the last one that a flush has drawn, and the layer it is on.
		stepped: number,
		drawn: number,
		z: number,
		-- What is seen in this turn, and a little more: left, bottom, right, top. Without it, nobody stays who isn't drawn. Whoever draws sets it.
		box: { number }?,
		-- Half the width and the height of the widest view since the turn `since`, and of the KEEP turns before that.
		wide: number,
		high: number,
		wideBefore: number,
		highBefore: number,
		since: number,
		step: { name: string, groups: { Group } },
		-- By their pictures, then by their kind.
		known: { [any]: { [number]: Group } },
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
			wide = 0,
			high = 0,
			wideBefore = 0,
			highBefore = 0,
			since = 1,
		} :: any,
		Board
	)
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

-- Ends a turn: who hasn't been drawn in it leaves, unless they are only out of sight.
function Board.sweep(self: Board)
	local turn, groups, box = self.turn, self.step.groups, self.box
	local left, bottom, right, top = -math.huge, -math.huge, math.huge, math.huge
	-- Where the middle of the view is, and how far from it one may be that stays.
	local x, y, wide, high = 0, 0, 0, 0
	if box ~= nil then
		left, bottom, right, top = box[1], box[2], box[3], box[4]
		x, y, wide, high = (left + right) / 2, (bottom + top) / 2, (right - left) / 2, (top - bottom) / 2
		if turn - self.since >= KEEP then
			self.wideBefore, self.highBefore, self.wide, self.high, self.since = self.wide, self.high, 0, 0, turn
		end
		self.wide, self.high = math.max(self.wide, wide), math.max(self.high, high)
		wide, high = math.max(self.wide, self.wideBefore), math.max(self.high, self.highBefore)
	end
	for _, group in groups do
		local members = group.members
		for place = #members, 1, -1 do
			local member = members[place]
			if member.turn ~= turn then
				-- However it is turned, it is within this.
				local reach = (math.abs(member.width) + math.abs(member.height)) / 2
				if
					math.abs(member.x - x) - reach >= wide
					or math.abs(member.y - y) - reach >= high
					or member.x + reach > left
						and member.x - reach < right
						and member.y + reach > bottom
						and member.y - reach < top
				then
					leave(member)
				end
			end
		end
	end
end

-- Begins the next turn, once a renderer has seen the last one.
function Board.next(self: Board)
	self.turn += 1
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
