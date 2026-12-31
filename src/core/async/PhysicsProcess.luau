--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/async/PhysicsProcess.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: end() is end_(); each layer's world updates in begin(), without threads, from a fixed seed; a client keeps up only the bodies that its own unit can meet, and in a crowd looks only at those near it.

-- Pushes units that overlap apart. Every unit has a circle in the world of its collision layer; layers never interact.
--
-- The translation:
--   - Java updates each layer's world on its own thread after begin(), and the next begin() waits for it before it
--     touches a body. Here begin() updates them itself, last. The bodies are the same either way.
--   - Two bodies on the same spot part in a random direction. Java's Rand there has no seed; a core that must repeat
--     itself (CLAUDE.md, rule 2) needs one, so each layer's is its number, set when the world loads.
--   - PerfCounter.nanos is the clock that times the bodies' update, as it is PerfCounter's.
--   - PhysicsBody's `local`, a Luau keyword, is local_.
--   - On a client begin() does nothing while no unit is near enough to its own to push it, which is nearly always (untouched).
--     If one is, only the bodies of its own unit's layer go where their units are.
--   - With a crowd in a client's view (LateTree.live) it is looked at every NEAR ticks who could reach its own unit in that time, and only they are
--     looked at in between.
--   - A layer's bodies are in a grid that is kept from tick to tick, and not in a quad tree that is made in each. It answers as that
--     tree would (BodyGrid), but only with those that a body can push.
--   - PhysicRef, PhysicsWorld and PhysicsBody are Java's nested classes, as fields of this module.
local AsyncProcess = require("./AsyncProcess")
local BodyGrid = require("./BodyGrid")
local HitboxComp = require("../entities/comp/HitboxComp")
local LateTree = require("../entities/LateTree") :: any
local Mathf = require("../arc/math/Mathf")
local PerfCounter = require("../core/PerfCounter")
local Rand = require("../arc/math/Rand")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time") :: any
local Vec2 = require("../arc/math/geom/Vec2")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local PhysicsProcess = {}
PhysicsProcess.__index = PhysicsProcess

local mobileIterations, desktopIterations = 1, 1

local layers = 4
PhysicsProcess.layers = layers
PhysicsProcess.layerGround = 0
PhysicsProcess.layerLegs = 1
PhysicsProcess.layerFlying = 2
PhysicsProcess.layerUnderwater = 3
local GROUND, LEGS, FLYING = 0, 1, 2
-- UnitComp.isGrounded's 0.001f
local GROUNDED = f32(0.001)
-- UnitComp.collisionLayer, once it is loaded
local plainLayer: any = nil

local maxPhysicsTime = 0

local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local PhysicsBody = {}
PhysicsBody.__index = PhysicsBody
PhysicsProcess.PhysicsBody = PhysicsBody

-- hitSize is twice the radius (setRadius). What isn't Java's is BodyGrid's.
export type PhysicsBody = typeof(setmetatable({} :: BodyGrid.Body, PhysicsBody))

function PhysicsBody.new(): PhysicsBody
	return setmetatable(
		{
			x = 0,
			y = 0,
			radius = 0,
			hitSize = 0,
			mass = 0,
			collided = false,
			local_ = true,
			startX = 0,
			startY = 0,
			square = nil :: number?,
			slot = 0,
			index = 0,
			column = 0,
			row = 0,
			level = 0,
			placedX = nil :: number?,
			placedY = nil :: number?,
		} :: BodyGrid.Body,
		PhysicsBody
	)
end

-- Upstream's is the square of radius * 2 around it. That is a unit's hitbox, if the body has a hitSize: a tree works that one out
-- itself (QuadTree.sized.hitbox).
PhysicsBody.hitbox = HitboxComp.hitbox

function PhysicsBody.setRadius(self: PhysicsBody, radius: number)
	self.radius = radius
	self.hitSize = f32(radius * 2)
end

local PhysicRef = {}
PhysicRef.__index = PhysicRef
PhysicsProcess.PhysicRef = PhysicRef

export type PhysicRef = typeof(setmetatable(
	{} :: {
		entity: any,
		body: PhysicsBody,
		-- position before simulation start
		startX: number,
		startY: number,
		lastLayer: number,
	},
	PhysicRef
))

function PhysicRef.new(entity: any, body: PhysicsBody): PhysicRef
	return setmetatable({
		entity = entity,
		body = body,
		lastLayer = entity:collisionLayer(),
		startX = entity.x,
		startY = entity.y,
	}, PhysicRef)
end

-- world for simulating a single collision layer's physics
local PhysicsWorld = {}
PhysicsWorld.__index = PhysicsWorld
PhysicsProcess.PhysicsWorld = PhysicsWorld

-- how much to soften movement by
local scl = 1.25

export type PhysicsWorld = typeof(setmetatable(
	{} :: {
		tree: BodyGrid.BodyGrid,
		bodies: Seq.Seq,
		seq: Seq.Seq,
		vec: any,
		rand: Rand.Rand,
	},
	PhysicsWorld
))

function PhysicsWorld.new(bounds: Rect.Rect, seed: number): PhysicsWorld
	return setmetatable({
		tree = BodyGrid.new(Rect.new(bounds.x, bounds.y, bounds.width, bounds.height)),
		bodies = Seq.new(false, 16),
		seq = Seq.new(),
		vec = Vec2.new() :: any,
		rand = Rand.new(seed),
	}, PhysicsWorld)
end

function PhysicsWorld.add(self: PhysicsWorld, body: PhysicsBody)
	self.bodies:add(body)
end

function PhysicsWorld.remove(self: PhysicsWorld, body: PhysicsBody)
	self.bodies:remove(body)
	self.tree:remove(body :: any)
end

local function hasLocal(bodies: Seq.Seq): boolean
	for i = 1, bodies.size do
		if bodies.items[i].local_ then
			return true
		end
	end
	return false
end

function PhysicsWorld.update(self: PhysicsWorld)
	local begin = PerfCounter.nanos()
	local client = vars().net:client()

	local bodyItems = self.bodies.items
	local bodySize = self.bodies.size

	-- The port's: on a client only its own unit's body collides, so in most layers nothing asks the tree.
	if client and not hasLocal(self.bodies) then
		return
	end

	local tree, seq, vec = self.tree, self.seq, self.vec

	local iterations = if client then mobileIterations else desktopIterations

	for _ = 1, iterations do
		tree:fill(self.bodies)

		for i = 1, bodySize do
			bodyItems[i].collided = false
		end

		for i = 1, bodySize do
			local body = bodyItems[i]
			-- for clients, the only body that collides is the local one; all other physics simulations are handled by the
			-- server.
			if not body.local_ then
				continue
			end

			local radius = body.radius
			seq:clear()
			tree:intersect(body, seq)
			local items = seq.items

			for j = 1, seq.size do
				local other = items[j]

				if other == body or other.collided then
					continue
				end

				local rs = f32(radius + other.radius)
				local dx, dy = f32(body.x - other.x), f32(body.y - other.y)
				local dst2 = f32(f32(dx * dx) + f32(dy * dy))

				-- skip the sqrt entirely for non-colliding pairs
				if dst2 < f32(rs * rs) then
					local dst = Mathf.sqrt(dst2)
					vec:set(dx, dy)

					if vec:isZero() then -- exact stacked bodies will move in random directions away from each other
						vec:trns(self.rand:random(360), f32(rs - dst))
					else
						vec:setLength(f32(rs - dst))
					end

					local ms = f32(body.mass + other.mass)
					local m1, m2 = f32(other.mass / ms), f32(body.mass / ms)

					-- first body is always local due to guard check above
					body.x = f32(body.x + f32(f32(vec.x * m1) / scl))
					body.y = f32(body.y + f32(f32(vec.y * m1) / scl))

					if other.local_ then
						other.x = f32(other.x - f32(f32(vec.x * m2) / scl))
						other.y = f32(other.y - f32(f32(vec.y * m2) / scl))
						tree:moved(other)
					end
				end
			end
			body.collided = true
		end
	end

	maxPhysicsTime = math.max(maxPhysicsTime, PerfCounter.nanos() - begin)
end

type Fields = {
	-- one independent world per layer, from layer 0 at index 1
	physics: { PhysicsWorld }?,
	refs: Seq.Seq,
	pendingAdds: Seq.Seq,
	-- On a client: the largest radius of a body, and how often begin() did nothing since it last did something.
	largest: number,
	idled: number,
	-- And where the ref of its own unit was last.
	own: number,
	-- In a crowd: that ref and those of the units near it, or nil, for how long they have been that, and of how many refs.
	near: { PhysicRef }?,
	since: number,
	of: number,
	-- How many units were looked at in all, for a spec.
	looked: number,
}

export type PhysicsProcess = typeof(setmetatable({} :: Fields, PhysicsProcess))

PhysicsProcess.process = AsyncProcess.process
PhysicsProcess.end_ = AsyncProcess.end_

function PhysicsProcess.new(): PhysicsProcess
	return setmetatable(
		{
			physics = nil,
			refs = Seq.new(false, 20),
			pendingAdds = Seq.new(false, 20),
			largest = 0,
			idled = 0,
			own = 0,
			near = nil,
			since = 0,
			of = 0,
			looked = 0,
		} :: Fields,
		PhysicsProcess
	)
end

function PhysicsProcess.add(self: PhysicsProcess, unit: any)
	if unit == nil or unit.type == nil or not unit.type.physics or unit.hasPhysicsRef then
		return
	end

	if self.physics == nil then
		self:init()
	end

	unit.hasPhysicsRef = true

	local body = PhysicsBody.new()
	body.x = unit.x
	body.y = unit.y
	body.mass = unit:mass()
	body:setRadius(f32(unit.hitSize * vars().unitCollisionRadiusScale))

	self.largest = math.max(self.largest, body.radius)

	local ref = PhysicRef.new(unit, body)
	self.refs:add(ref)

	-- defer adds until physics update is done
	self.pendingAdds:add(ref)
end

-- For how many ticks it is known who is near a client's own unit in a crowd, and how fast two units come together at most, in world units a tick: no
-- type flies at half of that. One that is put next to it pushes it so much later.
local NEAR, MEET = 4, 9

-- The refs of the units that may reach the one at `place` before they are looked for anew, itself first.
local function nearby(self: PhysicsProcess, place: number): { PhysicRef }
	local items, size = self.refs.items, self.refs.size
	local own = items[place]
	local near = self.near
	self.since += Time.delta
	if near ~= nil and near[1] == own and self.of == size and self.since < NEAR then
		return near
	end
	local found = { own }
	local x, y, reach = own.entity.x, own.entity.y, own.body.radius + self.largest + 1 + (NEAR + Time.delta) * MEET
	for i = 1, size do
		local ref = items[i]
		local entity = ref.entity
		local dx = entity.x - x
		if dx < reach and dx > -reach and math.abs(entity.y - y) < reach and i ~= place then
			table.insert(found, ref)
		end
	end
	self.looked += size
	self.near, self.since, self.of = found, 0, size
	return found
end

-- How many times a client's begin() may do nothing in a row: then it lets go of the units that are gone.
local IDLE = 60

-- Where the ref of the player's own unit is, or 0 if it has none. It is mostly where it was.
local function ownPlace(self: PhysicsProcess): number
	local items, size, own = self.refs.items, self.refs.size, self.own
	if own > 0 and own <= size then
		local entity = items[own].entity
		if entity:isLocal() and entity:isAdded() then
			return own
		end
	end
	local player = vars().player
	for i = 1, size do
		local entity = items[i].entity
		-- EntityComp.isLocal, which costs more to ask of each
		if entity.controller == player and entity:isLocal() and entity:isAdded() then
			self.own = i
			return i
		end
	end
	return 0
end

-- Whether begin() would change nothing on a client: only a body of its own moves there, and only if another one of its layer overlaps it.
local function untouched(self: PhysicsProcess): boolean
	if self.idled >= IDLE then
		self.near = nil
		return false
	end
	local place = ownPlace(self)
	if place == 0 then
		self.near = nil
		return true
	end
	local items = self.refs.items
	local ref = items[place]
	local own, body = ref.entity, ref.body
	-- pushed in the last step, which moves it in this one
	if body.x ~= ref.startX or body.y ~= ref.startY then
		return false
	end
	local layer = own:collisionLayer()
	-- a little more than two bodies that touch are apart
	local x, y, reach = own.x, own.y, body.radius + self.largest + 1
	local count = self.refs.size
	if LateTree.live then
		items, place = nearby(self, place), 1
		count = #items
	else
		self.near = nil
	end
	self.looked += count
	for k = 1, count do
		local other = items[k].entity
		local dx = other.x - x
		if
			dx < reach
			and dx > -reach
			and math.abs(other.y - y) < reach
			and k ~= place
			and other:collisionLayer() == layer
		then
			return false
		end
	end
	return true
end

function PhysicsProcess.begin(self: PhysicsProcess)
	local physics = self.physics
	if physics == nil then
		return
	end
	local isLocal = not vars().net:client()
	if not isLocal and untouched(self) then
		self.idled += 1
		return
	end
	self.idled = 0
	local refs, pendingAdds = self.refs, self.pendingAdds

	-- Java waits here for its threads.
	PerfCounter.unitPhysicsWait:begin()
	PerfCounter.unitPhysicsWait:end_()
	PerfCounter.unitPhysicsAsync:add(maxPhysicsTime)
	maxPhysicsTime = 0

	-- flush newly added entities
	for i = 1, pendingAdds.size do
		local ref = pendingAdds.items[i]
		if ref.lastLayer >= 0 then
			physics[ref.lastLayer + 1]:add(ref.body)
		end
	end
	pendingAdds:clear()

	-- Whether one is gone or in another layer. If not, all that the second loop does is done in the first: nobody's move moves another.
	local changed = false
	local items = refs.items
	if plainLayer == nil then
		plainLayer = (require :: any)("../entities/comp/UnitComp").collisionLayer
	end
	-- A client's own is the only body that anything moves, and only those of its layer are asked who is near it. The others stay where they were noted.
	local place = if isLocal then 0 else ownPlace(self)
	local count, near = refs.size, self.near
	if near ~= nil and place > 0 and near[1] == items[place] then
		-- Nobody else can be next to it.
		items, count, place = near, #near, 1
	end
	local ownLayer = if place > 0 then items[place].entity:collisionLayer() else -1
	self.looked += count
	-- move entities
	for i = 1, count do
		local ref = items[i]
		-- move by delta
		local body, entity = ref.body, ref.entity
		if place > 0 and i ~= place and entity.collisionLayer == plainLayer then
			local type_ = entity.type
			local layer = if type_.allowLegStep and type_.legPhysicsLayer
				then LEGS
				elseif entity.elevation < GROUNDED then GROUND
				else FLYING
			if changed or layer ~= ref.lastLayer or not entity.added then
				changed = true
			elseif layer == ownLayer then
				local x, y = entity.x, entity.y
				body.x, ref.startX, body.y, ref.startY = x, x, y, y
			end
			body.local_ = false
			continue
		end
		local dx, dy = body.x - ref.startX, body.y - ref.startY
		-- Those that nobody pushed don't move. On a server that would still make a float of a place, and 0 of -0.
		if dx ~= 0 or dy ~= 0 then
			entity:move(f32(dx), f32(dy))
		elseif isLocal then
			local x, y = entity.x, entity.y
			if x == 0 or y == 0 or f32(x) ~= x or f32(y) ~= y then
				entity:move(dx, dy)
			end
		end
		local layer
		if entity.collisionLayer == plainLayer then
			-- UnitComp's, in place
			local type_ = entity.type
			layer = if type_.allowLegStep and type_.legPhysicsLayer
				then LEGS
				elseif entity.elevation < GROUNDED then GROUND
				else FLYING
		else
			layer = entity:collisionLayer()
		end
		if changed or layer ~= ref.lastLayer or not entity:isAdded() then
			changed = true
		else
			local x, y = entity.x, entity.y
			body.x, ref.startX, body.y, ref.startY = x, x, y, y
			body.local_ = isLocal or entity:isLocal()
		end
	end

	if changed then
		self.near = nil
	end
	local i = if changed then 0 else refs.size
	while i < refs.size do
		local ref = refs.items[i + 1]
		local entity, body = ref.entity, ref.body

		-- stale entity, remove it
		if not entity:isAdded() then
			entity.hasPhysicsRef = false
			refs:removeInt(i)
			i -= 1

			if ref.lastLayer >= 0 then
				physics[ref.lastLayer + 1]:remove(body)
			end
		else
			-- check if layer changed
			local newLayer = entity:collisionLayer()
			if newLayer ~= ref.lastLayer then
				if ref.lastLayer >= 0 then
					physics[ref.lastLayer + 1]:remove(body)
				end

				ref.lastLayer = newLayer
				if newLayer >= 0 then
					physics[newLayer + 1]:add(body)
				end
			end

			body.x = entity.x
			ref.startX = entity.x
			body.y = entity.y
			ref.startY = entity.y
			body.local_ = isLocal or entity:isLocal()
		end
		i += 1
	end

	-- one task per world
	for layer = 1, layers do
		physics[layer]:update()
	end
end

function PhysicsProcess.shouldProcess(_self: PhysicsProcess): boolean
	return false
end

function PhysicsProcess.reset(self: PhysicsProcess)
	if self.physics ~= nil then
		self.refs:clear()
		self.physics, self.near = nil, nil
	end
end

function PhysicsProcess.init(self: PhysicsProcess)
	self:reset()

	local bounds = vars().world:getQuadBounds(Rect.new())

	local physics = {}
	for i = 0, layers - 1 do
		physics[i + 1] = PhysicsWorld.new(bounds, i)
	end
	self.physics = physics
end

return PhysicsProcess
