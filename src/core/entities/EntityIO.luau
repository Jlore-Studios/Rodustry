--!strict
-- Rodustry: original file (GPL-3.0).
-- The methods upstream's annotation processor writes for an entity's state (annotations/src/main/java/mindustry/
-- annotations/entity/EntityIO.java; docs/ENTITY_COMPONENTS.md): EntityProcess gives them to every entity that has
-- SyncComp or is saved.
--
-- A synced field (@SyncField) has three values: the field itself, which the entity uses, and the last and target states
-- it moves between, x_LAST_ and x_TARGET_. Each is Mathf.lerp's or, for an angle, Mathf.slerp's.
--
-- Java times the moves by the clock (Time.millis()). The core reads no clock (CLAUDE.md, rule 2), so millis() is the
-- game's own time, which passes while a game is paused too. It starts at 1, since Java takes 0 for "never updated".
--
-- leastSpacing is not upstream's: the fewest milliseconds that a client takes for the way from one state to the next. A
-- host sets it to what the server has between two snapshots. Upstream takes the time between their arrivals, so of two that
-- come at once an entity jumps to the second, and of two that come close together it goes past it by as much again.
-- While a host has `hurried` on, what is read is the newest of several states that came at once, after a while without any. An entity
-- takes no longer for that way than for its last one.
--
-- short is not upstream's either: while a host has it on, writeSync rounds where a thing is, goes and turns to what no one can tell
-- from it (SHORT). A float that is a multiple of 1/16 ends in bytes that are 0, which src/net/EntityDeltas needn't send.
--
-- speedX and speedY are how fast the unit that is being written really goes, in world units a tick, where a host's server knows (src/net/Steady): its
-- snapshot has that in place of `vel`. A client whose host sets `spacing`, the milliseconds that such a server has between two snapshots, takes that long for the way to
-- where a unit was, and then goes on at that speed until it hears of it again, for GOES such times at most. So it needn't hear of each in each snapshot.
--
-- A client hears of every unit some five times a second, and most of what it hears is numbers. So a snapshot that lies whole in a buffer is
-- read from there (`quick`), and what holds anything rare (a status, plans, another team) by its own reader, as ever. Most units' come in
-- one form, which UnitSync reads in one go.
--
-- Java generates read, write, readSync and writeSync as source. Here each entity's saved fields, revision by revision, are
-- gen/EntityRevisions.luau's, and a revision becomes a list of steps when it is first read or written. A step knows how
-- its field's Java type goes through a stream, as io() in the Java file does: a primitive by its own method, content by its
-- ID, a type TypeIO handles by TypeIO's method, and any other Seq or Queue as its size and its items.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local lazy = require("../java/lazy")
local Time = require("../arc/util/Time")
local UnitSync = require("./UnitSync")

local f32 = Num.f32

local EntityIO = {
	speedX = nil :: number?,
	speedY = nil :: number?,
}

export type SyncField = {
	name: string,
	-- An angle in degrees moves by slerp.
	angle: boolean,
}

export type Fields = {
	-- The entity's save ID, which its revisions are kept by.
	classId: number?,
	-- Its synced fields in name order.
	synced: { SyncField },
	syncLocal: { [string]: boolean },
	noSync: { [string]: boolean },
	noSerialize: { [string]: boolean },
	-- Every field the entity has.
	owned: { [string]: any }?,
}

type Read = (read: any, prev: any) -> any
type Write = (write: any, value: any) -> ()
-- How a type is read, given the field's value, or false to read past it; and how it is written.
type Kind = { read: Read, write: Write }

type Step = { field: string, kind: Kind, present: boolean, short: Write?, code: number }

local revisions = lazy(function(): any
	return (require :: any)("../gen/EntityRevisions")
end)
local typeIO = lazy(function(): any
	return (require :: any)("../io/TypeIO")
end)
local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)
local contentType = lazy(function(): any
	return (require :: any)("../ctype/ContentType")
end)

-- A primitive by the stream's own method.
local function primitive(method: string): Kind
	return {
		read = function(read)
			return read[method](read)
		end,
		write = function(write, value)
			write[method](write, value)
		end,
	}
end

-- Content by its ID, or -1.
local function content(kind: string): Kind
	return {
		read = function(read)
			return vars().content:getByID(contentType()[kind], read:s())
		end,
		write = function(write, value)
			write:s(if value == nil then -1 else value.id)
		end,
	}
end

-- A type by TypeIO's methods. mutates says its reader takes the field's value.
local function typed(reader: string, writer: string, mutates: boolean?): Kind
	return {
		read = if mutates
			then function(read, prev)
				return typeIO()[reader](read, prev)
			end
			else function(read)
				return typeIO()[reader](read)
			end,
		write = function(write, value)
			typeIO()[writer](write, value)
		end,
	}
end

-- A Seq or a Queue: its size, then its items. Read, it is cleared and filled, and an item that is null is left out.
local function many(item: Kind): Kind
	return {
		read = function(read, prev)
			local length = read:i()
			if prev ~= nil then
				prev:clear()
			end
			for _ = 1, length do
				local value = item.read(read, nil)
				if prev ~= nil and value ~= nil then
					prev:add(value)
				end
			end
			return prev
		end,
		write = function(write, value)
			write:i(value.size)
			for i = 0, value.size - 1 do
				item.write(write, value:get(i))
			end
		end,
	}
end

local plans = many(typed("readPlan", "writePlan"))

-- The types saved entities have, without their packages.
local KINDS: { [string]: Kind } = {
	float = primitive("f"),
	double = primitive("d"),
	boolean = primitive("bool"),
	byte = primitive("b"),
	int = primitive("i"),
	Block = content("block"),
	Liquid = content("liquid"),
	UnitType = content("unit"),
	Weather = content("weather"),
	["Ability[]"] = typed("readAbilities", "writeAbilities", true),
	Building = typed("readBuilding", "writeBuilding"),
	Color = typed("readColor", "writeColor", true),
	ItemStack = typed("readItems", "writeItems", true),
	Payload = typed("readPayload", "writePayload"),
	Posc = typed("readPosEntity", "writePosEntity"),
	["Queue<BuildPlan>"] = { read = typed("readPlansQueue", "").read, write = plans.write },
	["Seq<ItemStack>"] = many(typed("readItems", "writeItems")),
	["Seq<Payload>"] = many(typed("readPayload", "writePayload")),
	["Seq<StatusEntry>"] = many(typed("readStatus", "writeStatus")),
	String = typed("readString", "writeString"),
	Team = typed("readTeam", "writeTeam"),
	Tile = typed("readTile", "writeTile"),
	Unit = typed("readUnit", "writeUnit"),
	UnitCommand = typed("readCommand", "writeCommand"),
	UnitController = typed("readController", "writeController", true),
	Vec2 = typed("readVec2", "writeVec2", true),
	["WeaponMount[]"] = typed("readMounts", "writeMounts", true),
}

-- The types a snapshot has a form of its own for.
local NET_KINDS: { [string]: Kind } = {
	["Queue<BuildPlan>"] = typed("readPlansQueueNet", "writePlansQueueNet"),
}

-- A number as the nearest of so many steps to 1. Never -0, which has other bytes than 0.
local function nearest(value: number, steps: number): number
	return math.round(value * steps) / steps + 0
end

local function rounded(steps: number): Write
	return function(write, value)
		write:f(nearest(value, steps))
	end
end

-- World units, of which a tile has 8: at the closest zoom, 1/16 is a third of a pixel. An angle in degrees: 1/64 is less than that for whatever is up to
-- 1,000 pixels long. World units a tick: 1/128 is a pixel in six ticks, and a client's game moves no other unit by them.
local PLACE, ANGLE, SPEED = 16, 64, 128
local SHORT: { [string]: Write } = {
	x = rounded(PLACE),
	y = rounded(PLACE),
	aimX = rounded(PLACE),
	aimY = rounded(PLACE),
	mouseX = rounded(PLACE),
	mouseY = rounded(PLACE),
	rotation = rounded(ANGLE),
	baseRotation = rounded(ANGLE),
	-- a Vec2, as TypeIO.writeVec2
	vel = function(write, value)
		local speedX = EntityIO.speedX
		if speedX ~= nil then
			write:f(speedX)
			write:f(EntityIO.speedY :: number)
			return
		end
		write:f(nearest(value.x, SPEED))
		write:f(nearest(value.y, SPEED))
	end,
	-- as TypeIO.writeMounts
	mounts = function(write, value)
		write:b(#value)
		for _, mount in value do
			write:b((if mount.shoot then 1 else 0) + (if mount.rotate then 2 else 0))
			write:f(nearest(mount.aimX, PLACE))
			write:f(nearest(mount.aimY, PLACE))
		end
	end,
}

-- How `quick` reads a type. RARE: by its own reader.
local RARE, FLOAT, BOOLEAN, DOUBLE, TILE, TYPE, TEAM, VEC, MOUNTS, ABILITIES, PLANS, STATUSES, STACK, CONTROLLER =
	0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13
local CODES: { [string]: number } = {
	float = FLOAT,
	boolean = BOOLEAN,
	double = DOUBLE,
	Tile = TILE,
	UnitType = TYPE,
	Team = TEAM,
	Vec2 = VEC,
	["WeaponMount[]"] = MOUNTS,
	["Ability[]"] = ABILITIES,
	["Queue<BuildPlan>"] = PLANS,
	["Seq<StatusEntry>"] = STATUSES,
	ItemStack = STACK,
	UnitController = CONTROLLER,
}

-- A revision's fields as steps, without those in `without`. A field the entity no longer has is read past.
local function stepsOf(
	revision: string,
	present: { [string]: boolean },
	without: { [string]: boolean },
	net: boolean
): { Step }
	local steps = {}
	for name: any, type_: any in string.gmatch(revision, "([^ :]+):([^ ]+)") do
		if without[name] then
			continue
		end
		local kind = (if net then NET_KINDS[type_] else nil) or KINDS[type_]
		if kind == nil then
			error(`EntityIO: not yet ported ({name}, a {type_})`)
		end
		table.insert(steps, {
			field = name,
			kind = kind,
			present = present[name] == true,
			short = if net then SHORT[name] else nil,
			code = if net then CODES[type_] or RARE else RARE,
		})
	end
	return steps
end

-- What an entity takes at most without what is rare, but for its mounts and abilities.
local MOST = 160

local dataInputStream = lazy(function(): any
	return (require :: any)("../java/DataInputStream")
end)
local bytesRead = require("../java/ByteArrayInputStream").read

-- By class: whether a controller stays when a snapshot says that some AI has the unit (TypeIO.readController). Classes only.
local stays: { [any]: boolean } = {}
local function staysAI(controller: any): boolean
	local class = getmetatable(controller)
	if class == nil then
		return false
	end
	local does = stays[class]
	if does == nil then
		local AIController = (require :: any)("./units/AIController")
		local LogicAI = (require :: any)("../ai/types/LogicAI")
		does = AIController.instanceOf(controller) and not LogicAI.instanceOf(controller)
		stays[class] = does
	end
	return does
end

local readu8, readu32, byteswap = buffer.readu8, buffer.readu32, bit32.byteswap
local scratch = buffer.create(4)
local function floatAt(bytes: buffer, at: number): number
	buffer.writeu32(scratch, 0, byteswap(readu32(bytes, at)))
	return buffer.readf32(scratch, 0)
end

-- The stream with the bytes that `read` reads from, if they are all there.
local function plainOf(read: any): any
	local input = read.input
	if type(input) ~= "table" or getmetatable(input) ~= dataInputStream() then
		return nil
	end
	local bytes = input.in_
	return if bytes.read == bytesRead and bytes.count == buffer.len(bytes.buf) then bytes else nil
end

EntityIO.leastSpacing = 0
EntityIO.hurried = false
EntityIO.short = false
-- One more than between two snapshots that each unit is in (Steady.EVERY).
EntityIO.GOES = 6
EntityIO.spacing = nil :: number?

function EntityIO.millis(): number
	return 1 + math.floor(Time.globalTime * 1000 / 60)
end

-- Where a unit that goes on by itself is, so many milliseconds after its last snapshot, which are more than its spacing.
function EntityIO.beyond(unit: any, since: number): (number, number)
	local spacing = unit.updateSpacing
	local ticks = (math.min(since, spacing * EntityIO.GOES) - spacing) * 60 / 1000
	return f32(unit.x_TARGET_ + unit.goesX * ticks), f32(unit.y_TARGET_ + unit.goesY * ticks)
end

local function goesOn(unit: any, goes: boolean)
	if goes then
		unit.goesOn, unit.goesX, unit.goesY = true, unit.vel.x, unit.vel.y
	elseif unit.goesOn then
		unit.goesOn = nil
	end
end

-- Adds the generated methods to a class. Any body the components gave a method runs after the generated one, as Java's
-- does: afterRead's after read's, and afterSync's after readSync's. The others are empty.
function EntityIO.define(class: any, entity: Fields)
	local fields = entity.synced
	local names: { string } = {}
	local targets: { string } = {}
	local lasts: { string } = {}
	for i, field in fields do
		names[i] = field.name
		targets[i] = `{field.name}_TARGET_`
		lasts[i] = `{field.name}_LAST_`
	end

	local target: { [string]: string } = {}
	local last: { [string]: string } = {}
	for i, name in names do
		target[name], last[name] = targets[i], lasts[i]
	end

	-- What is saved, made on first use: a class loads before TypeIO can.
	local saved = lazy(function(): any
		local entry = if entity.classId == nil then nil else revisions()[entity.classId]
		if entry == nil then
			error(`EntityIO: {class.className} has no revisions`)
		end
		local present: { [string]: boolean } = {}
		local newest = entry.revisions[#entry.revisions]
		for name in string.gmatch(newest, "([^ :]+):[^ ]+") do
			if (entity.owned :: any)[name] == nil then
				error(`EntityIO: {class.className} has no field {name}`)
			end
			present[name] = true
		end
		return {
			name = entry.name,
			texts = entry.revisions,
			present = present,
			steps = {} :: { [number]: { Step } },
			sync = lazy(function(): any
				return stepsOf(newest, present, entity.noSync, true)
			end),
			-- "unit", "mech" or "other" (UnitSync.fits)
			form = lazy(function(): any
				local held: { { name: string, type: string } } = {}
				for name, type_ in string.gmatch(newest, "([^ :]+):([^ ]+)") do
					if not entity.noSync[name] then
						table.insert(held, { name = name :: string, type = type_ :: string })
					end
				end
				return UnitSync.fits(held, target) or "other"
			end),
		}
	end)

	-- The steps of a revision, from 0, or nil.
	local function stepsAt(revision: number): { Step }?
		local all = saved()
		if all.steps[revision] == nil and all.texts[revision + 1] ~= nil then
			all.steps[revision] = stepsOf(all.texts[revision + 1], all.present, entity.noSerialize, false)
		end
		return all.steps[revision]
	end

	function class.read(self: any, read: any)
		local revision = read:s()
		local steps = stepsAt(revision)
		if steps == nil then
			error(`IllegalArgumentException: Unknown revision '{revision}' for entity type '{saved().name}'`, 0)
		end
		for _, step in steps :: { Step } do
			if step.present then
				self[step.field] = step.kind.read(read, self[step.field])
			else
				step.kind.read(read, nil)
			end
		end
		self:afterRead()
	end

	function class.write(self: any, write: any)
		local revision = #saved().texts - 1
		write:s(revision)
		for _, step in stepsAt(revision) :: { Step } do
			step.kind.write(write, self[step.field])
		end
	end

	if class.interpolate == nil then
		return
	end

	-- The form of its snapshots: "unit", "mech" or "other" (UnitSync.fits).
	function class.syncForm(): string
		return saved().form()
	end

	-- Whether it is a unit whose snapshots UnitSync reads and writes, once there was one.
	local form: string? = nil

	-- The same as readSync's loop below, of an entity that isn't the player's own, and of a snapshot that lies in `bytes`.
	local function quick(self: any, read: any, bytes: any)
		local buf, at = bytes.buf, bytes.pos
		local size = bytes.count
		if form == nil then
			form = saved().form()
		end
		if form ~= "other" and UnitSync.on then
			local ends = UnitSync.read(self, buf, at, size, form == "mech", staysAI)
			if ends ~= nil then
				bytes.pos = ends
				return
			end
		end
		for _, step in saved().sync() :: { Step } do
			local name, code = step.field, step.code
			local value: any = nil
			if at + MOST > size then
				code = RARE
			end
			if code == FLOAT then
				value = floatAt(buf, at)
				at += 4
			elseif code == BOOLEAN then
				value = readu8(buf, at) ~= 0
				at += 1
			elseif code == TILE and readu32(buf, at) == 0xffffffff then
				at += 4
			elseif
				code == TYPE
				and self[name] ~= nil
				and readu8(buf, at) * 256 + readu8(buf, at + 1) == self[name].id
			then
				value = self[name]
				at += 2
			elseif
				code == TEAM and self[name] ~= nil and readu8(buf, at) == self[name].id
				-- the AI it has goes on
				or code == CONTROLLER and readu8(buf, at) == 2 and staysAI(self[name])
			then
				value = self[name]
				at += 1
			elseif code == DOUBLE and readu32(buf, at) == 0 and readu32(buf, at + 4) == 0 then
				value = 0
				at += 8
			elseif code == VEC and self[name] ~= nil then
				value = self[name]:set(floatAt(buf, at), floatAt(buf, at + 4))
				at += 8
			elseif code == MOUNTS and self[name] ~= nil and readu8(buf, at) == #self[name] and #self[name] <= 16 then
				value = self[name]
				at += 1
				for i = 1, #value do
					local mount, state = value[i], readu8(buf, at)
					mount.aimX, mount.aimY = floatAt(buf, at + 1), floatAt(buf, at + 5)
					mount.shoot, mount.rotate = bit32.btest(state, 1), bit32.btest(state, 2)
					at += 9
				end
			elseif code == ABILITIES and self[name] ~= nil and readu8(buf, at) == #self[name] and #self[name] <= 16 then
				value = self[name]
				at += 1
				for i = 1, #value do
					value[i].data = floatAt(buf, at)
					at += 4
				end
			elseif code == PLANS and self[name] ~= nil and self[name].size == 0 and readu32(buf, at) == 0 then
				value = self[name]
				at += 4
			elseif code == STATUSES and self[name] ~= nil and readu32(buf, at) == 0 then
				value = self[name]
				if value.size > 0 then
					value:clear()
				end
				at += 4
			elseif
				code == STACK
				and self[name] ~= nil
				and self[name].item ~= nil
				and readu8(buf, at) * 256 + readu8(buf, at + 1) == self[name].item.id
			then
				value = self[name]
				value.amount = Num.int32(byteswap(readu32(buf, at + 2)))
				at += 6
			else
				bytes.pos = at
				value = step.kind.read(read, if target[name] ~= nil then nil else self[name])
				at = bytes.pos
			end
			local to = target[name]
			if to ~= nil then
				self[last[name]] = self[name]
				self[to] = value
			else
				self[name] = value
			end
		end
		bytes.pos = at
	end

	function class.readSync(self: any, read: any)
		local now = EntityIO.millis()
		if self.lastUpdated ~= 0 then
			-- One that goes on by itself was passed over since, and is where it was expected.
			local since = if self.goesOn then 1 else now - self.lastUpdated
			if EntityIO.hurried then
				since = math.min(since, self.updateSpacing)
			end
			self.updateSpacing = EntityIO.spacing or math.max(since, EntityIO.leastSpacing)
		end
		self.lastUpdated = now
		local islocal = self:isLocal()
		-- vel is read below, and slows down by itself from then on (VelComp).
		local goes = EntityIO.spacing ~= nil and self.vel ~= nil and not islocal
		local bytes = if islocal then nil else plainOf(read)
		if bytes ~= nil then
			quick(self, read, bytes)
			goesOn(self, goes)
			self:afterSync()
			return
		end
		for _, step in saved().sync() :: { Step } do
			local name = step.field
			local to = target[name]
			if islocal and entity.syncLocal[name] then
				step.kind.read(read, nil)
				-- just assign the two values so jumping does not occur on de-possession
				if to ~= nil then
					self[last[name]] = self[name]
					self[to] = self[name]
				end
			elseif to ~= nil then
				self[last[name]] = self[name]
				self[to] = step.kind.read(read, nil)
			else
				self[name] = step.kind.read(read, self[name])
			end
		end
		goesOn(self, goes)
		self:afterSync()
	end

	function class.writeSync(self: any, write: any)
		local short = EntityIO.short
		if form == nil then
			form = saved().form()
		end
		if form ~= "other" and UnitSync.on then
			local place = if short then PLACE else nil
			if UnitSync.write(self, write, form == "mech", place, ANGLE, SPEED, EntityIO.speedX, EntityIO.speedY) then
				return
			end
		end
		for _, step in saved().sync() :: { Step } do
			local writes = if short and step.short ~= nil then step.short else step.kind.write
			writes(write, self[step.field])
		end
	end

	function class.readSyncManual(self: any, buf: any)
		if self.lastUpdated ~= 0 then
			self.updateSpacing = EntityIO.millis() - self.lastUpdated
		end
		self.lastUpdated = EntityIO.millis()
		for i, name in names do
			self[lasts[i]] = self[name]
			self[targets[i]] = buf:get()
		end
	end

	function class.writeSyncManual(self: any, buf: any)
		for _, name in names do
			buf:put(self[name])
		end
	end

	function class.interpolate(self: any)
		if self.lastUpdated ~= 0 and self.updateSpacing ~= 0 then
			local timeSinceUpdate = f32(EntityIO.millis() - self.lastUpdated)
			if self.goesOn and timeSinceUpdate > self.updateSpacing then
				-- as at the end of the way, and on
				for i, name in names do
					self[name] = self[targets[i]]
				end
				self.x, self.y = EntityIO.beyond(self, timeSinceUpdate)
				return
			end
			local alpha = Num.min(f32(timeSinceUpdate / f32(self.updateSpacing)), 2)
			for i, field in fields do
				local move: any = if field.angle then Mathf.slerp else Mathf.lerp
				self[field.name] = move(self[lasts[i]], self[targets[i]], alpha)
			end
		elseif self.lastUpdated ~= 0 then
			-- no meaningful data has arrived yet
			for i, name in names do
				self[name] = self[targets[i]]
			end
		end
	end

	-- Snaps to the target position after being read for the first time.
	function class.snapSync(self: any)
		self.updateSpacing = 16
		self.lastUpdated = EntityIO.millis()
		for i, name in names do
			self[lasts[i]] = self[targets[i]]
			self[name] = self[targets[i]]
		end
	end

	-- Snaps to the current position so interpolation doesn't go wild.
	function class.snapInterpolation(self: any)
		self.updateSpacing = 16
		self.lastUpdated = EntityIO.millis()
		for i, name in names do
			self[lasts[i]] = self[name]
			self[targets[i]] = self[name]
		end
	end
end

return EntityIO
