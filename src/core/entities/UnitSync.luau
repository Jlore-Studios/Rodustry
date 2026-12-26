--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A unit's snapshot, read and written in one go. A client hears of every unit some five times a second, and nearly every time in the same form: numbers, and
-- whatever else the unit has just as the client has it. EntityIO goes through a snapshot field by field, as upstream's readSync does, and asks of each
-- what it is. Here the fields stand at their places, for the two forms that nearly all units have: that of most, and that of mechs, which have
-- a baseRotation too. Whoever holds anything else (a status, plans, another team, a player in it) is left to EntityIO, as it was.
--
-- The fields come in the order of their names, as Java's reflection gives them to upstream's generator. fits() holds what an entity has against the form
-- here, so one that gets another field in a later version is read by EntityIO alone.
--
-- A server writes as many, and there each number took three calls. write() has the same bytes in some ten. What is rare in a unit (a status, plans, orders
-- of more than one place) goes through its own writer at its place, so nothing is left to EntityIO there.
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")

local UnitSync = {}

-- For the tests, and to compare while a game runs: whether snapshots are read and written here at all.
UnitSync.on = true

-- The form: each field and its Java type, in turn. baseRotation is a mech's alone.
local FORM = {
	{ "abilities", "Ability[]" },
	{ "aimX", "float" },
	{ "aimY", "float" },
	{ "baseRotation", "float" },
	{ "controller", "UnitController" },
	{ "elevation", "float" },
	{ "flag", "double" },
	{ "health", "float" },
	{ "isShooting", "boolean" },
	{ "mineTile", "Tile" },
	{ "mounts", "WeaponMount[]" },
	{ "plans", "Queue<BuildPlan>" },
	{ "rotation", "float" },
	{ "shield", "float" },
	{ "spawnedByCore", "boolean" },
	{ "stack", "ItemStack" },
	{ "statuses", "Seq<StatusEntry>" },
	{ "team", "Team" },
	{ "type", "UnitType" },
	{ "updateBuilding", "boolean" },
	{ "vel", "Vec2" },
	{ "x", "float" },
	{ "y", "float" },
}
local MECH = "baseRotation"
-- Those that a unit goes to from where it is, instead of having them at once.
local GLIDES: { [string]: boolean } = { baseRotation = true, rotation = true, x = true, y = true }

-- The most abilities and mounts that a unit may have here.
local MOST = 16
-- The form for string.unpack, which takes a whole row of Java's numbers in one call: what stands between the abilities and the mounts, one mount, and
-- the rest. How many bytes each has.
local UNIT, MECH_UNIT, MOUNT, REST = ">ffBfdfBi4B", ">fffBfdfBi4B", ">Bff", ">i4ffBI2i4i4BI2Bffff"
local UNIT_BYTES, MECH_BYTES, MOUNT_BYTES, REST_BYTES = 31, 35, 9, 43

local pack, unpack = string.pack, string.unpack
local round = math.round
local bytesWrite, room = ByteArrayOutputStream.write, ByteArrayOutputStream.room

-- Whether an entity with these fields, of these types in a snapshot, has the form: "unit", "mech" or nil. glides: those that it goes to.
function UnitSync.fits(fields: { { name: string, type: string } }, glides: { [string]: any }): string?
	local i = 0
	local mech = false
	for _, one in FORM do
		local field = fields[i + 1]
		if field ~= nil and field.name == one[1] and field.type == one[2] then
			if (glides[field.name] ~= nil) ~= (GLIDES[field.name] == true) then
				return nil
			end
			mech = mech or field.name == MECH
			i += 1
		elseif one[1] ~= MECH then
			return nil
		end
	end
	return if i ~= #fields then nil elseif mech then "mech" else "unit"
end

-- The unit takes what stands in `bytes` from `at` on. Returns where that ends, or nil if it holds something else: then nothing was read.
-- stays: whether a controller goes on when the snapshot says that some AI has the unit.
function UnitSync.read(
	unit: any,
	bytes: buffer,
	at: number,
	size: number,
	mech: boolean,
	stays: (any) -> boolean
): number?
	local abilities, mounts, stack = unit.abilities, unit.mounts, unit.stack
	local team, type_ = unit.team, unit.type
	if abilities == nil or mounts == nil or stack == nil or stack.item == nil or team == nil or type_ == nil then
		return nil
	end
	local numbers, count = #abilities, #mounts
	local first = 1 + numbers * 4
	local second = first + if mech then MECH_BYTES else UNIT_BYTES
	local third = second + count * MOUNT_BYTES
	local all = third + REST_BYTES
	if numbers > MOST or count > MOST or at + all > size then
		return nil
	end
	local text = buffer.readstring(bytes, at, all)
	local aimX, aimY, base, controller, elevation, flag, health, shooting, mine, armed
	if mech then
		aimX, aimY, base, controller, elevation, flag, health, shooting, mine, armed =
			unpack(MECH_UNIT, text, first + 1)
	else
		aimX, aimY, controller, elevation, flag, health, shooting, mine, armed = unpack(UNIT, text, first + 1)
	end
	-- Where the mounts end is only known by their number.
	if armed ~= count or controller ~= 2 or flag ~= 0 or mine ~= -1 or string.byte(text) ~= numbers then
		return nil
	end
	local plans, rotation, shield, byCore, item, amount, statuses, side, kind, building, velX, velY, x, y =
		unpack(REST, text, third + 1)
	if
		plans ~= 0
		or statuses ~= 0
		or item ~= stack.item.id
		or side ~= team.id
		or kind ~= type_.id
		or unit.plans.size ~= 0
		or not stays(unit.controller)
	then
		return nil
	end

	for i = 1, numbers do
		abilities[i].data = unpack(">f", text, i * 4 - 2)
	end
	unit.aimX, unit.aimY = aimX, aimY
	if mech then
		unit.baseRotation_LAST_, unit.baseRotation_TARGET_ = unit.baseRotation, base
	end
	unit.elevation, unit.flag, unit.health, unit.isShooting, unit.mineTile = elevation, 0, health, shooting ~= 0, nil
	for i, mount in mounts do
		local state
		state, mount.aimX, mount.aimY = unpack(MOUNT, text, second + (i - 1) * MOUNT_BYTES + 1)
		mount.shoot, mount.rotate = state % 2 == 1, state // 2 % 2 == 1
	end
	unit.rotation_LAST_, unit.x_LAST_, unit.y_LAST_ = unit.rotation, unit.x, unit.y
	unit.rotation_TARGET_, unit.x_TARGET_, unit.y_TARGET_ = rotation, x, y
	unit.shield, unit.spawnedByCore, stack.amount, unit.updateBuilding = shield, byCore ~= 0, amount, building ~= 0
	if unit.statuses.size > 0 then
		unit.statuses:clear()
	end
	local vel = unit.vel
	vel.x, vel.y = velX, velY
	return at + all
end

-- What a snapshot says of a controller, by its class: nothing but that some AI has the unit (AI), the orders of a CommandAI (COMMAND), or something else,
-- as whose player's it is (OTHER). Classes only.
UnitSync.OTHER, UnitSync.AI, UnitSync.COMMAND = 0, 1, 2
local OTHER, AI, COMMAND = UnitSync.OTHER, UnitSync.AI, UnitSync.COMMAND
local minds: { [any]: number } = {}

function UnitSync.mind(controller: any): number
	local class = getmetatable(controller)
	local mind = minds[class]
	if mind == nil then
		local from = require :: any
		if from("../ai/types/CommandAI").instanceOf(controller) then
			mind = COMMAND
		elseif
			not from("./units/AIController").instanceOf(controller)
			or from("../ai/types/LogicAI").instanceOf(controller)
			or from("../ai/types/AssemblerAI").instanceOf(controller)
		then
			mind = OTHER
		else
			mind = AI
		end
		minds[class] = mind
	end
	return mind
end

local function add(out: any, text: string)
	local at = room(out, #text)
	buffer.writestring(out.buf, at, text)
end

-- As TypeIO.writeController, of one that isn't AI. Most CommandAIs have one place to go to at most, and nothing else.
local function writeController(out: any, write: any, control: any, mind: number)
	if mind == COMMAND and control.attackTarget == nil and control.commandQueueField.size == 0 then
		local at, command = control.targetPos, control.commandField
		local none = at == nil or at.x + at.y == at.x + at.y
		for _, word in control.stances.bits do
			none = none and word == 0
		end
		if none then
			local id = if command == nil then 255 else command.id
			if at == nil then
				add(out, string.char(9, 0, 0, id, 0, 0))
			else
				add(out, pack(">BBBffBBB", 9, 0, 1, at.x, at.y, id, 0, 0))
			end
			return
		end
	end
	(require :: any)("../io/TypeIO").writeController(write, control)
end

-- Writes what EntityIO.writeSync writes of a unit that has the form. The steps to 1 of its places, angles and speed, or nil: as they are.
-- speedX and speedY stand in place of its vel if they are there. Returns false if this can't: then nothing was written.
function UnitSync.write(
	unit: any,
	write: any,
	mech: boolean,
	place: number?,
	angle: number,
	speed: number,
	speedX: number?,
	speedY: number?
): boolean
	local output = write.output
	local out = output.out
	if type(out) ~= "table" or out.write ~= bytesWrite or unit.controller == nil then
		return false
	end
	local aimX, aimY, base, rotation, x, y =
		unit.aimX, unit.aimY, if mech then unit.baseRotation else 0, unit.rotation, unit.x, unit.y
	local vel, elevation, health, shield, flag = unit.vel, unit.elevation, unit.health, unit.shield, unit.flag
	local velX, velY = vel.x, vel.y
	local any = aimX + aimY + base + rotation + x + y + velX + velY + elevation + health + shield + flag
	if any ~= any then
		-- Java has one NaN, and C many.
		return false
	end
	if place ~= nil then
		-- Never -0, which has other bytes than 0.
		aimX, aimY = round(aimX * place) / place + 0, round(aimY * place) / place + 0
		x, y = round(x * place) / place + 0, round(y * place) / place + 0
		base, rotation = round(base * angle) / angle + 0, round(rotation * angle) / angle + 0
		if speedX ~= nil then
			velX, velY = speedX, speedY :: number
		else
			velX, velY = round(velX * speed) / speed + 0, round(velY * speed) / speed + 0
		end
	end

	local before, own = out.count, output.written
	local abilities, controller, tile, mounts = unit.abilities, unit.controller, unit.mineTile, unit.mounts
	if #abilities == 0 then
		add(out, "\0")
	else
		add(out, string.char(#abilities))
		for _, ability in abilities do
			output:writeFloat(ability.data)
		end
	end
	local mind = UnitSync.mind(controller)
	local mine = if tile == nil then -1 else tile:pos()
	local shooting = if unit.isShooting then 1 else 0
	if mind == AI then
		if mech then
			add(out, pack(MECH_UNIT, aimX, aimY, base, 2, elevation, flag, health, shooting, mine, #mounts))
		else
			add(out, pack(UNIT, aimX, aimY, 2, elevation, flag, health, shooting, mine, #mounts))
		end
	else
		add(out, if mech then pack(">fff", aimX, aimY, base) else pack(">ff", aimX, aimY))
		writeController(out, write, controller, mind)
		add(out, pack(">fdfBi4B", elevation, flag, health, shooting, mine, #mounts))
	end
	for _, mount in mounts do
		local toX, toY = mount.aimX, mount.aimY
		local does = (if mount.shoot then 1 else 0) + (if mount.rotate then 2 else 0)
		if toX ~= toX or toY ~= toY then
			output:writeByte(does)
			output:writeFloat(if place ~= nil then round(toX * place) / place + 0 else toX)
			output:writeFloat(if place ~= nil then round(toY * place) / place + 0 else toY)
		elseif place ~= nil then
			add(out, pack(MOUNT, does, round(toX * place) / place + 0, round(toY * place) / place + 0))
		else
			add(out, pack(MOUNT, does, toX, toY))
		end
	end
	local stack, item, statuses, team = unit.stack, unit.stack.item, unit.statuses, unit.team
	local itemId, teamId = if item == nil then 65535 else item.id, if team == nil then 0 else team.id
	local byCore, building = if unit.spawnedByCore then 1 else 0, if unit.updateBuilding then 1 else 0
	if unit.plans.size == 0 and statuses.size == 0 then
		add(
			out,
			pack(
				REST,
				0,
				rotation,
				shield,
				byCore,
				itemId,
				stack.amount,
				0,
				teamId,
				unit.type.id,
				building,
				velX,
				velY,
				x,
				y
			)
		)
	else
		local typeIO = (require :: any)("../io/TypeIO")
		typeIO.writePlansQueueNet(write, unit.plans)
		add(out, pack(">ffBI2i4i4", rotation, shield, byCore, itemId, stack.amount, statuses.size))
		for i = 0, statuses.size - 1 do
			typeIO.writeStatus(write, statuses:get(i))
		end
		add(out, pack(">BI2Bffff", teamId, unit.type.id, building, velX, velY, x, y))
	end
	output.written = own + out.count - before
	return true
end

return UnitSync
