--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A unit's snapshot, read in one go. A client hears of every unit some five times a second, and nearly every time in the same form: numbers, and
-- whatever else the unit has just as the client has it. EntityIO goes through a snapshot field by field, as upstream's readSync does, and asks of each
-- what it is. Here the fields stand at their places, for the two forms that nearly all units have: that of most, and that of mechs, which have
-- a baseRotation too. Whoever holds anything else (a status, plans, another team, a player in it) is left to EntityIO, as it was.
--
-- The fields come in the order of their names, as Java's reflection gives them to upstream's generator. fits() holds what an entity has against the form
-- here, so one that gets another field in a later version is read by EntityIO alone.
local UnitSync = {}

-- For the tests, and to compare while a game runs: whether snapshots are read here at all.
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

local unpack = string.unpack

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

return UnitSync
