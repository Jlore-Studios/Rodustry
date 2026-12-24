--!strict
-- Rodustry: original file (GPL-3.0).
-- What is known of a player's plans, from one picture to the next. Upstream asks in every frame, of each plan that it draws,
-- whether it can be placed and how its belt bends, and puts all plans into a tree. With 200 plans that is most of a frame, and
-- the answers are the ones of the frame before. Here a plan has the last answers with it (plan.kept) and is asked about again
--   - at once if it is new, or is of another block now,
--   - in this picture if it was moved or turned, or a plan beside it came, went, moved or turned. If that is so of more than MANY,
--     as when a large schematic is dragged, they take turns, about so many in a picture,
--   - and every AGE ticks, since anything else may change the answer: a unit in the way, a building, the rules. How a belt
--     bends only after LONG ticks, if no tile of the world changed.
--
-- Only a client in a server's game keeps them. In any other game (the editor's, one without a server) each is asked in every frame, as
-- upstream does.
--
-- The input handler has one of these. It says what the queue, the hand and the line have (changed), and a plan that is in none of
-- them (a schematic's, another player's, the one at the cursor) isn't kept: it has no plan.kept, and is asked about each time.
local Core = require("../arc/Core")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local KeptPlans = {}
KeptPlans.__index = KeptPlans

-- In ticks, but for MANY.
local AGE, LONG, MANY = 20, 60, 48

-- What was asked of a plan. x to breaking: how it was as its set was looked at last.
export type Kept = {
	set: any,
	stamp: number,
	x: number,
	y: number,
	rotation: number,
	block: any,
	breaking: boolean,
	-- Its number, for whose turn it is, and in how many pictures those that are in doubt with it each have one.
	number: number,
	turns: number,
	-- Whether it can be placed, and what else ask() said. When that was asked, and whether it is in doubt.
	valid: boolean?,
	also: boolean?,
	validAt: number,
	validDoubt: boolean,
	-- How it bends (Autotiler.getTiling), or nil if it has no tile. What block was asked, when, and at which change of the world.
	tiling: { number }?,
	tiled: any,
	tiledAt: number,
	tiledDoubt: boolean,
	tiles: number,
}

-- Plans that are looked at together: which they were, as Seq and by the stamp each has, and the tree they were put in.
export type Set = { plans: any, stamp: number, tree: any }

export type KeptPlans = typeof(setmetatable(
	{} :: {
		handler: any,
		queue: Set,
		hand: Set,
		line: Set,
		-- The picture that the line was looked at for, how many there were, and how many plans.
		picture: number,
		pictures: number,
		count: number,
		around: any,
		near: any,
	},
	KeptPlans
))

local function newSet(): Set
	return { plans = Seq.new(), stamp = 0, tree = nil }
end

function KeptPlans.new(handler: any): KeptPlans
	return setmetatable({
		handler = handler,
		queue = newSet(),
		hand = newSet(),
		line = newSet(),
		picture = -1,
		pictures = 0,
		count = 0,
		around = Rect.new(),
		near = Seq.new(),
	}, KeptPlans)
end

-- Has the box hold the tiles that a block covers there, and those beside them.
local function cover(around: any, box: any, block: any, x: number, y: number, empty: boolean)
	block:bounds(x, y, box):grow(Vars.tilesize * 2 + 1)
	if empty then
		around:set(box)
	else
		around:merge(box)
	end
end

local box = Rect.new()

-- Whether a set isn't what it was: another tree, other plans, or one of them moved, turned or became another block. Then what
-- is beside those that differ is in doubt, once doubt() is called.
function KeptPlans.changed(self: KeptPlans, set: Set, tree: any, plans: any?): boolean
	if not Vars.net:client() then
		return true
	end
	local count, same = 0, set.tree == tree
	if plans ~= nil then
		local stamp = set.stamp
		for _, plan in plans do
			count += 1
			local kept: Kept = plan.kept
			if
				kept == nil
				or kept.set ~= set
				or kept.stamp ~= stamp
				or kept.x ~= plan.x
				or kept.y ~= plan.y
				or kept.rotation ~= plan.rotation
				or kept.block ~= plan.block
				or kept.breaking ~= plan.breaking
			then
				same = false
				break
			end
		end
	end
	local before = set.plans
	if same and count == before.size then
		return false
	end

	-- What differs, and the box around it.
	local stamp = set.stamp + 1
	local around, empty = self.around, true
	if plans ~= nil then
		for _, plan in plans do
			local kept: Kept = plan.kept
			local block = plan.block
			if kept ~= nil and kept.set == set and kept.stamp == stamp - 1 then
				kept.stamp = stamp
				if
					kept.x == plan.x
					and kept.y == plan.y
					and kept.rotation == plan.rotation
					and kept.block == block
					and kept.breaking == plan.breaking
				then
					continue
				end
				if kept.block ~= nil then
					cover(around, box, kept.block, kept.x, kept.y, empty)
					empty = false
				end
			else
				self.count += 1
				if kept == nil then
					kept = {
						number = self.count,
						turns = 1,
						validAt = 0,
						validDoubt = false,
						tiledAt = 0,
						tiledDoubt = false,
						tiles = 0,
					} :: any
					plan.kept = kept
				end
				kept.set, kept.stamp = set, stamp
			end
			kept.x, kept.y, kept.rotation, kept.block, kept.breaking =
				plan.x, plan.y, plan.rotation, block, plan.breaking
			if block ~= nil then
				cover(around, box, block, plan.x, plan.y, empty)
				empty = false
			end
		end
	end
	-- Those that are gone.
	for i = 1, before.size do
		local kept: Kept = before.items[i].kept
		if kept.set == set and kept.stamp ~= stamp and kept.block ~= nil then
			cover(around, box, kept.block, kept.x, kept.y, empty)
			empty = false
		end
	end
	before:clear()
	if plans ~= nil then
		for _, plan in plans do
			before:add(plan)
		end
	end
	set.stamp, set.tree = stamp, tree
	if empty then
		around:set(-1e6, -1e6, 0, 0)
	end
	return true
end

local function doubted(plan: any, turns: number)
	local kept: Kept = plan.kept
	if kept ~= nil then
		kept.turns = if kept.validDoubt or kept.tiledDoubt then math.min(kept.turns, turns) else turns
		kept.validDoubt, kept.tiledDoubt = true, true
	end
end

-- After changed(), once the trees have what the sets do: asks again about all that is where something differs.
function KeptPlans.doubt(self: KeptPlans)
	if not Vars.net:client() then
		return
	end
	local handler, near, around = self.handler, self.near, self.around
	near:clear()
	handler.playerPlanTree:intersect(around, near)
	handler.selectPlanTree:intersect(around, near)
	-- A line's plans aren't in a tree.
	near:addAll(self.line.plans)
	local turns = math.ceil(near.size / MANY)
	for i = 1, near.size do
		doubted(near.items[i], turns)
	end
	near:clear()
end

-- Whether to ask again for an answer from `at`.
local function due(self: KeptPlans, kept: Kept, at: number, doubt: boolean, age: number): boolean
	local now = Time.globalTime
	return (doubt and (self.pictures + kept.number) % kept.turns == 0) or now - at >= age or now < at
end

-- When an answer counts as given that was asked for now. Those that were asked together part, since they age by their numbers.
local function given(kept: Kept, together: boolean): number
	return Time.globalTime - (if together then kept.number % AGE else 0)
end

-- Whether a plan's answers are kept. The first to ask in a picture looks at the line, which is in no tree.
local function keeps(self: KeptPlans, plan: any): boolean
	if not Vars.net:client() then
		return false
	end
	local picture = Core.graphics:getFrameId()
	if picture ~= self.picture then
		self.picture = picture
		self.pictures += 1
		if self:changed(self.line, nil, self.handler.linePlans) then
			self:doubt()
		end
	end
	return plan.kept ~= nil
end

-- Whether a plan can be placed, and what else ask(handler, plan) says.
function KeptPlans.valid(self: KeptPlans, plan: any, ask: (any, any) -> (boolean, boolean?)): (boolean, boolean?)
	if not keeps(self, plan) then
		return ask(self.handler, plan)
	end
	local kept: Kept = plan.kept
	local valid = kept.valid
	if valid == nil or kept.block ~= plan.block or due(self, kept, kept.validAt, kept.validDoubt, AGE) then
		local answer, also = ask(self.handler, plan)
		kept.validAt = given(kept, valid == nil or kept.validDoubt)
		kept.valid, kept.also, kept.validDoubt = answer, also, false
		return answer, also
	end
	return valid, kept.also
end

-- How a plan bends (Autotiler.getTiling), for whoever only reads it. ask(tiler, plan, list) says it.
function KeptPlans.tiling(
	self: KeptPlans,
	tiler: any,
	plan: any,
	list: any,
	ask: (any, any, any) -> { number }?
): { number }?
	if not keeps(self, plan) then
		return ask(tiler, plan, list)
	end
	local kept: Kept = plan.kept
	local tiles = Vars.world.tileChanges
	if
		kept.tiled ~= tiler or due(self, kept, kept.tiledAt, kept.tiledDoubt, if kept.tiles == tiles then LONG else AGE)
	then
		local bits = ask(tiler, plan, list)
		if bits == nil then
			kept.tiling = nil
		else
			-- The answer is one array for all.
			local own = kept.tiling or table.create(#bits)
			table.move(bits, 1, #bits, 1, own)
			kept.tiling = own
		end
		kept.tiledAt = given(kept, kept.tiled ~= tiler or kept.tiledDoubt)
		kept.tiled, kept.tiledDoubt, kept.tiles = tiler, false, tiles
	end
	return kept.tiling
end

return KeptPlans
