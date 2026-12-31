--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/EntityGroup.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by their arguments, listed below.

-- Represents a group of a certain type of entity.
--
-- The translation:
--   - Java's Class argument only types the backing array, so new(spatial, mapping, indexer?) leaves it out.
--   - A method that shares its name with a private field takes the name and the field a Field suffix: tree() and
--     treeField, index(i) and indexField.
--   - update(filter) and each(filter, cons) are their methods' longer forms: update(filter?), each(a, b?).
--   - intersect(x, y, width, height, Cons) and intersect(x, y, width, height) are one intersect(..., out?), and the
--     Boolf one is intersectBoolf, as QuadTree's is.
--   - Every loop runs on the group's own indexField, as Java's does, so removing an entity mid-loop moves it back and a
--     loop inside another on the same group moves the outer one.
--   - A tree is filled when it is asked, with what updatePhysics would have filled it with (LateTree.luau).
--   - Groups.build passes over the buildings that rest (Idle.luau), whose update would change nothing.
--   - Groups.bullet works out in one loop what most bullets do (Flight.luau).
local Core = require("../arc/Core")
local EntityIndexer = require("./EntityIndexer")
local Idle = require("./Idle")
local IntMap = require("../arc/struct/IntMap")
local IntSet = require("../arc/struct/IntSet")
local LateTree = require("./LateTree")
local Num = require("../java/Num")
local QuadTree = require("../arc/math/geom/QuadTree")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time")
local lazy = require("../java/lazy")

local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

local EntityGroup = {}
EntityGroup.__index = EntityGroup

type Fields = {
	array: Seq.Seq,
	intersectArray: Seq.Seq,
	intersectRect: Rect.Rect,
	indexer: EntityIndexer.EntityIndexer?,
	map: IntMap.IntMap?,
	treeField: QuadTree.QuadTree?,
	late: LateTree.LateTree,
	clearing: boolean,
	indexField: number,
	viewport: Rect.Rect,
	fixedCounter: number,
	timeCounter: number,
	lastTimeAccess: number,
	timeRuns: any,
	-- Which of its entities rest, in Groups.build only.
	idle: Idle.Idle?,
	-- What does the same as update() without a filter, in Groups.bullet only.
	fly: ((group: any) -> ())?,
}

export type EntityGroup = typeof(setmetatable({} :: Fields, EntityGroup))

local INT_MAX = 2147483647
local f32 = Num.f32

-- Private in Java. A field, so that a spec can start from a known ID.
EntityGroup.lastId = 0

function EntityGroup.nextId(): number
	if EntityGroup.lastId >= INT_MAX - 2 then
		EntityGroup.lastId = 0
	end
	local id = EntityGroup.lastId
	EntityGroup.lastId += 1
	return id
end

-- Makes sure the next ID counter is higher than this number, so future entities cannot possibly use this ID.
function EntityGroup.checkNextId(id: number)
	EntityGroup.lastId = math.max(EntityGroup.lastId, Num.int32(id + 1))
end

function EntityGroup.new(spatial: boolean, mapping: boolean, indexer: EntityIndexer.EntityIndexer?): EntityGroup
	return setmetatable(
		{
			array = Seq.new(false, 32),
			intersectArray = Seq.new(),
			intersectRect = Rect.new(),
			indexer = indexer,
			map = if mapping then IntMap.new() else nil,
			treeField = if spatial then QuadTree.new(Rect.new(0, 0, 0, 0)) else nil,
			late = LateTree.new(),
			clearing = false,
			indexField = 0,
			viewport = Rect.new(),
			fixedCounter = 0,
			timeCounter = 0,
			lastTimeAccess = -1,
			timeRuns = {},
		} :: Fields,
		EntityGroup
	)
end

-- Entities with colliding IDs, or an empty array.
function EntityGroup.checkIDCollisions(self: EntityGroup): Seq.Seq
	local out = Seq.new()
	local ints = IntSet.new()
	self:each(function(u: any)
		if not ints:add(u.id) then
			out:add(u)
		end
	end)
	return out
end

function EntityGroup.sort(self: EntityGroup, comp: (any, any) -> number)
	if self.idle ~= nil then
		Idle.wakeAll()
	end
	self.array:sort(comp)
end

-- Vars.collisions, on first use: Vars requires the groups.
local function collisions(): any
	return vars().collisions
end

function EntityGroup.collide(self: EntityGroup)
	collisions():collideEntityGroup(self)
end

function EntityGroup.updatePhysics(self: EntityGroup)
	collisions():updatePhysics(self)
end

-- Asked for one that is awake: whether it has its update now, and for how many ticks from now on it has none, if that is known. The
-- other arguments are whether its rest has just ended by its own clock, and what it is due besides this pass, in ticks. The last result
-- is asked after the update whether it is longer than that.
type After = (item: any, pause: number) -> number
type Filter = (item: any, roused: boolean?, owed: number?) -> (boolean, number?, After?)

-- After so many buildings whose blocks are Idle's `always` the filter is asked all the same: a frame may wait there for the next one of the screen.
local RUN = 8

-- update() of a group in which some rest: the same loop, but for those.
local function updateAwake(self: EntityGroup, idle: Idle.Idle, filter: Filter?)
	local state = vars().state
	if state ~= nil and Idle.cheating(idle, state.teams:getActive(), state.rules) then
		Idle.wakeAll()
	end
	Idle.begin(idle)
	local array, untils, clock, pass = self.array, idle.untils, idle.clock, idle.pass
	local check, draws, pours = Idle.check, idle.draws, idle.pours
	-- only a filter has anyone wait
	local holds, froms = if filter ~= nil then idle.holds else nil, idle.froms
	local always, run = if filter ~= nil then idle.always else nil, 0
	-- a client goes over those that are live, and turn is where it is among them
	local only, live, turn = idle.only, idle.live, 0
	-- by the time that passes, not by updates: the slower the ticks come, the sooner a base has to come to rest
	local every = math.max(1, math.round((if pass > Idle.NEW then Idle.EVERY else Idle.NEWLY) / Time.delta))
	local asks = pass > 1
	-- A filter may give each its own delta (src/view/Turrets.luau). What rests goes by the pass's.
	local delta, passes = Time.delta, 1
	self.indexField = 0
	while true do
		local place, size = self.indexField + 1, array.size
		if only ~= nil and live ~= nil then
			repeat
				turn += 1
				place = only[turn] or math.huge
			until place > size
				or (
					(untils[place] <= clock or draws[place])
					and (holds == nil or holds[place] <= clock)
					and live[place]
				)
		elseif check == nil then
			if holds == nil then
				while place <= size and untils[place] > clock and not draws[place] do
					place += 1
				end
			else
				while place <= size and ((untils[place] > clock and not draws[place]) or holds[place] > clock) do
					place += 1
				end
			end
		end
		if place > size then
			break
		end
		self.indexField = place - 1
		if filter ~= nil then
			Time.delta = delta
		end
		local item = array.items[place]
		local till, roused, pause, after = untils[place], false, nil :: number?, nil :: After?
		if till > 0 then
			local slot = idle.flows[place]
			if slot then
				idle.at = place
				if idle.step(idle, slot :: number) then
					self.indexField += 1
					continue
				end
				-- it isn't there any more, and has an update of its own
				till = 0
			end
			local flow = pours[place]
			if flow then
				if check == nil and filter == nil then
					idle.at = place
					-- its step is the first in it (LiquidFlow.luau)
					local done, still = flow[1](idle, flow, delta)
					if not done then
						done, still = Idle.boostEnds(idle, item, place, delta)
					end
					if done then
						if (pass + place) % every < 1 and pours[place] then
							Idle.calm(idle, item, place, still)
						end
						self.indexField += 1
						continue
					end
				end
				idle.at = place - 1
				Idle.settle(idle, item, place)
				Idle.stand(idle, place, true)
				till = 0
			end
		end
		if till > 0 then
			idle.at = place - 1
			if check == nil and till > clock and not Idle.drawn(draws[place] :: number) then
				self.indexField += 1
				continue
			end
			Idle.settle(idle, item, place)
			if check ~= nil and till > clock then
				(check :: any)(item, idle)
				idle.since[place], idle.boosts[place] = pass, pass
				self.indexField += 1
				continue
			end
			if
				check == nil
				and till <= clock
				and ((filter == nil and Idle.lapse(idle, item, place)) or Idle.more(idle, item, place))
			then
				self.indexField += 1
				continue
			end
			Idle.stand(idle, place, true)
			roused = true
		end
		idle.at = place
		if always ~= nil and always[item.block] and run < RUN and froms[place] < 0 then
			run += 1
			passes = 1
		elseif filter ~= nil then
			run = 0
			local from = froms[place]
			local has
			has, pause, after = filter(item, roused, if from < 0 then 0 else clock - delta - from)
			if not has then
				if from < 0 then
					froms[place] = clock - delta
				end
				if pause ~= nil then
					idle.holds[place] = clock + pause
				end
				self.indexField += 1
				continue
			end
			-- One that has fewer updates with more time in each is asked as often: if its turn was in any pass since its last one.
			-- By this pass alone, one that is updated in every other might never be.
			passes = math.round(Time.delta / delta)
			froms[place] = -1
		end
		item:update()
		if only ~= nil and array.items[place] ~= item then
			-- It has left, and whoever has its place now is still to come, as in update().
			turn -= 1
		end
		-- none, if it was the last and removed itself
		local mark = untils[place]
		if
			Idle.on
			and mark ~= nil
			and mark <= 0
			and (mark < 0 or (asks and (pass + place) % every < passes))
			and array.items[place] == item
		then
			if self.indexField == place - 1 then
				Idle.ask(idle, item, place)
			else
				-- One before it left, and it has another turn.
				untils[place] = 0
			end
		end
		-- One that has come to rest has nobody to wait for.
		if pause ~= nil and (untils[place] or 1) <= 0 and array.items[place] == item then
			froms[place], idle.holds[place] = clock, clock + if after ~= nil then after(item, pause) else pause
		end
		self.indexField += 1
	end
	if filter ~= nil then
		Time.delta = delta
	end
	idle.at = nil
end

-- update() and update(filter). In Groups.build a filter may say as well for how many ticks more it will say no: then one that is awake
-- isn't asked for until that is over, or until Idle.release.
function EntityGroup.update(self: EntityGroup, filter: Filter?)
	local idle = self.idle
	if idle ~= nil then
		if not Idle.on then
			Idle.wakeAll()
		end
		if Idle.on or filter ~= nil then
			updateAwake(self, idle, filter)
			return
		end
	end
	local fly = self.fly
	if fly ~= nil and filter == nil then
		fly(self)
		return
	end
	local array = self.array
	self.indexField = 0
	while self.indexField < array.size do
		local item = array.items[self.indexField + 1]
		if filter == nil then
			item:update()
		elseif filter(item) then
			-- Java reads the array again, and the filter may have changed it
			array.items[self.indexField + 1]:update()
		end
		self.indexField += 1
	end
end

-- Updates this entity group at a fixed rate and delta time, regardless of framerate.
-- If updates per frame exceed maxUpdatesPerFrame (10 if left out), they will be skipped - visually, the game will look
-- like it is slowing down. For example, a value of 60 targetUps and 10 maxUpdatesPerFrame will mean that the game only
-- starts slowing down below (60 / 10) = 6 FPS.
function EntityGroup.fixedUpdate(self: EntityGroup, targetUps: number, maxUpdatesPerFrame: number?)
	local most = maxUpdatesPerFrame or 10
	local graphics: any = Core.graphics
	--if fixedUpdate isn't called, e.g. when the game is paused or map is reloaded, the time counter needs to 'sync' with
	--the actual proper time
	if self.lastTimeAccess ~= graphics:getFrameId() then
		self.timeCounter = Time.getInternalTime()
	end

	local targetDelta = 1 / targetUps
	local timeDelta = f32(f32(targetDelta) * 60)
	local prevDelta = Time.delta
	local prevTime = Time.getInternalTime()
	local oldRuns = Time.getRuns()

	--since some logic (incorrectly!) relies on Time.time, it has to be passed like this across several variables.
	Time.delta = timeDelta
	Time.setInternalTime(self.timeCounter)
	Time.setRuns(self.timeRuns)
	local updates = 0

	self.fixedCounter += graphics:getDeltaTime()

	while self.fixedCounter >= targetDelta do
		updates += 1
		if updates > most then
			break
		end
		--this executes any pending tasks (manually reassigned), and increments internal time, which is local to this group
		Time.update()
		self:update()
		self.fixedCounter -= targetDelta
	end

	self.timeCounter = Time.getInternalTime()

	Time.delta = prevDelta
	Time.setInternalTime(prevTime)
	Time.setRuns(oldRuns)

	self.lastTimeAccess = graphics:getFrameId()
end

-- copy() and copy(arr).
function EntityGroup.copy(self: EntityGroup, arr: Seq.Seq?): Seq.Seq
	local out: Seq.Seq = if arr ~= nil then arr else Seq.new()
	out:addAll(self.array)
	return out
end

-- each(cons) and each(filter, cons).
function EntityGroup.each(self: EntityGroup, a: (any) -> ...any, b: ((any) -> ())?)
	local array = self.array
	self.indexField = 0
	while self.indexField < array.size do
		local item = array.items[self.indexField + 1]
		if b == nil then
			a(item)
		elseif a(item) then
			-- Java reads the array again, and the filter may have changed it
			b(array.items[self.indexField + 1])
		end
		self.indexField += 1
	end
end

function EntityGroup.draw(self: EntityGroup, cons: (any) -> ())
	local viewport = self.viewport
	Core.camera:bounds(viewport)

	local array = self.array
	self.indexField = 0
	while self.indexField < array.size do
		local item = array.items[self.indexField + 1]
		local clip = item:clipSize()
		if viewport:overlaps(f32(item.x - f32(clip / 2)), f32(item.y - f32(clip / 2)), clip, clip) then
			cons(item)
		end
		self.indexField += 1
	end
end

function EntityGroup.useTree(self: EntityGroup): boolean
	return self.treeField ~= nil
end

function EntityGroup.mappingEnabled(self: EntityGroup): boolean
	return self.map ~= nil
end

local function mapOf(self: EntityGroup, id: number): IntMap.IntMap
	local map = self.map
	if map == nil then
		error(`Mapping is not enabled for group {id}!`, 3)
	end
	return map
end

function EntityGroup.getByID(self: EntityGroup, id: number): any?
	return mapOf(self, id):get(id)
end

function EntityGroup.removeByID(self: EntityGroup, id: number)
	local t = mapOf(self, id):get(id)
	if t ~= nil then --remove if present in map already
		t:remove()
	end
end

-- intersect(x, y, width, height, out) and intersect(x, y, width, height), which returns a list the next call reuses.
function EntityGroup.intersect(
	self: EntityGroup,
	x: number,
	y: number,
	width: number,
	height: number,
	out: ((any) -> ())?
): Seq.Seq
	if out ~= nil then
		-- don't waste time for empty groups
		if not self:isEmpty() then
			self:tree():intersect(x, y, width, height, out)
		end
		return self.intersectArray
	end
	self.intersectArray:clear()
	-- don't waste time for empty groups
	if self:isEmpty() then
		return self.intersectArray
	end
	self:tree():intersect(self.intersectRect:set(x, y, width, height), self.intersectArray)
	return self.intersectArray
end

-- intersect(x - radius, y - radius, radius * 2, radius * 2, consumer) for a shield and its consumer (LateTree.shield). Only for Groups.bullet.
function EntityGroup.intersectShield(
	self: EntityGroup,
	team: any,
	sides: number,
	x: number,
	y: number,
	radius: number,
	rotation: number,
	consumer: (any) -> ()
)
	-- as intersect does: those that have left it since are in the tree still, but not asked for
	if not self:isEmpty() then
		LateTree.shield(self.late, self, team, sides, x, y, radius, rotation, consumer)
	end
end

function EntityGroup.intersectBoolf(
	self: EntityGroup,
	x: number,
	y: number,
	width: number,
	height: number,
	out: (any) -> boolean
): boolean
	-- don't waste time for empty groups
	if self:isEmpty() then
		return false
	end
	return self:tree():intersectBoolf(x, y, width, height, out)
end

function EntityGroup.tree(self: EntityGroup): QuadTree.QuadTree
	local tree = self.treeField
	if tree == nil then
		error("This group does not support quadtrees! Enable quadtrees when creating it.", 2)
	end
	if self.late.waits then
		LateTree.fill(self.late, tree)
	end
	return tree
end

-- tree().fill(rawSeq()), by the next that asks for the tree.
function EntityGroup.fillTree(self: EntityGroup)
	local tree = self.treeField
	if tree == nil then
		self:tree()
	else
		LateTree.note(self.late, tree, self.array)
	end
end

function EntityGroup.rawSeq(self: EntityGroup): Seq.Seq
	return self.array
end

-- Resizes the internal quadtree, if it is enabled.
function EntityGroup.resize(self: EntityGroup, x: number, y: number, w: number, h: number)
	if self.treeField ~= nil then
		self.treeField = QuadTree.new(Rect.new(x, y, w, h))
		self.late = LateTree.new()
	end
end

function EntityGroup.isEmpty(self: EntityGroup): boolean
	return self.array.size == 0
end

function EntityGroup.index(self: EntityGroup, i: number): any
	return self.array:get(i)
end

function EntityGroup.size(self: EntityGroup): number
	return self.array.size
end

function EntityGroup.contains(self: EntityGroup, pred: (any) -> boolean): boolean
	return self.array:containsBoolf(pred)
end

function EntityGroup.count(self: EntityGroup, pred: (any) -> boolean): number
	return self.array:count(pred)
end

function EntityGroup.add(self: EntityGroup, type_: any)
	if type_ == nil then
		error("Cannot add a null entity!", 2)
	end
	self.array:add(type_)
	local idle = self.idle
	if idle ~= nil then
		idle.untils[self.array.size], idle.since[self.array.size], idle.holds[self.array.size] = 0, 0, 0
		idle.froms[self.array.size], idle.owns[self.array.size], idle.paces[self.array.size] = -1, 0, 0
		Idle.came(idle, type_, self.array.size)
	end

	if self.map ~= nil then
		self.map:put(type_.id, type_)
	end
end

function EntityGroup.addIndex(self: EntityGroup, type_: any): number
	local index = self.array.size
	self:add(type_)
	return index
end

-- The one at this place leaves, and the last takes its place. Neither rests after that.
function EntityGroup.wakeMoved(self: EntityGroup, place: number)
	local idle = self.idle
	if idle ~= nil then
		local array = self.array
		Idle.wakeAt(idle, array.items[place], place)
		local last = array.items[array.size]
		Idle.wakeAt(idle, last, array.size)
		if last ~= nil and last.wakeLinked ~= nil then
			-- its turn is elsewhere now
			last:wakeLinked()
		end
		idle.forever[array.size], idle.owns[array.size], idle.paces[array.size] = nil :: any, nil :: any, nil :: any
		idle.sure[array.size] = nil :: any
		idle.holds[place], idle.froms[place] = idle.holds[array.size], idle.froms[array.size]
		idle.holds[array.size], idle.froms[array.size] = nil :: any, nil :: any
		idle.untils[array.size], idle.since[array.size], idle.draws[array.size], idle.boosts[array.size] =
			nil, nil, nil, nil
		Idle.gone(idle, array.items[place], place, array.size)
	end
end

-- Fixes the iteration index when removing. Each that leaves within one update takes the loop a place further back, and all from there on
-- have another update in this pass, also one that rested through its first.
local function stepBack(self: EntityGroup)
	self.indexField -= 1
	local idle, place = self.idle, self.indexField + 2
	if idle ~= nil and idle.at ~= nil and place < idle.at then
		Idle.wakeAt(idle, self.array.items[place], place)
	end
end

function EntityGroup.remove(self: EntityGroup, type_: any)
	if self.clearing then
		return
	end
	if type_ == nil then
		error("Cannot remove a null entity!", 2)
	end
	local array = self.array
	local idx = array:indexOf(type_, true)
	if idx ~= -1 then
		self:wakeMoved(idx + 1)
		array:removeInt(idx)

		-- fix incorrect HEAD index since it was swapped
		if array.size > 0 and idx ~= array.size then
			local swapped = array.items[idx + 1]
			if self.indexer ~= nil then
				self.indexer(swapped, idx)
			end
		end

		if self.map ~= nil then
			self.map:remove(type_.id)
		end

		if self.indexField >= idx then
			stepBack(self)
		end
	end
end

function EntityGroup.removeIndex(self: EntityGroup, type_: any, position: number)
	if self.clearing then
		return
	end
	if type_ == nil then
		error("Cannot remove a null entity!", 2)
	end
	local array = self.array
	if position ~= -1 and position < array.size then
		-- rarely the entity index is wrong; fallback to slow implementation
		if array.items[position + 1] ~= type_ then
			self:remove(type_)
			return
		end

		self:wakeMoved(position + 1)

		-- swap head with current
		if array.size > 1 then
			local head = array.items[array.size]
			if self.indexer ~= nil then
				self.indexer(head, position)
			end
			array.items[position + 1] = head
		end

		array.size -= 1
		array.items[array.size + 1] = nil

		if self.map ~= nil then
			self.map:remove(type_.id)
		end

		if self.indexField >= position then
			stepBack(self)
		end
	end
end

function EntityGroup.clear(self: EntityGroup)
	self.clearing = true

	self.array:each(function(entity: any)
		entity:remove()
	end)
	self.array:clear()
	if self.idle ~= nil then
		self.idle = Idle.new()
	end
	if self.map ~= nil then
		self.map:clear()
	end
	table.clear(self.timeRuns)

	self.clearing = false
end

function EntityGroup.find(self: EntityGroup, pred: (any) -> boolean): any?
	return self.array:find(pred)
end

function EntityGroup.first(self: EntityGroup): any
	return self.array:first()
end

function EntityGroup.iterator(self: EntityGroup): any
	return self.array:iterator()
end

function EntityGroup.toString(self: EntityGroup): string
	return self.array:toString()
end

-- An Iterable yields the item second (CLAUDE.md, rule 3), as Seq does.
function EntityGroup.__iter(self: EntityGroup): any
	return (Seq :: any).__iter(self.array)
end

return EntityGroup
