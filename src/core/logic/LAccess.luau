--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LAccess.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: plain-table constants, and Luau arrays built by loops in place of Seq.select.

-- Setter/getter enum for logic-controlled objects.
local JavaEnum = require("../java/JavaEnum")

export type LAccess = {
	name: string,
	ordinal: number,
	params: { string },
	isObj: boolean,
	privileged: boolean,
}

local function access(name: string, ordinal: number, obj: boolean, params: { string }): LAccess
	return { name = name, ordinal = ordinal, params = table.freeze(params), isObj = obj, privileged = false }
end

local LAccess = {
	totalItems = access("totalItems", 0, false, {}),
	firstItem = access("firstItem", 1, false, {}),
	totalLiquids = access("totalLiquids", 2, false, {}),
	totalPower = access("totalPower", 3, false, {}),
	itemCapacity = access("itemCapacity", 4, false, {}),
	liquidCapacity = access("liquidCapacity", 5, false, {}),
	powerCapacity = access("powerCapacity", 6, false, {}),
	powerNetStored = access("powerNetStored", 7, false, {}),
	powerNetCapacity = access("powerNetCapacity", 8, false, {}),
	powerNetIn = access("powerNetIn", 9, false, {}),
	powerNetOut = access("powerNetOut", 10, false, {}),
	ammo = access("ammo", 11, false, {}),
	ammoCapacity = access("ammoCapacity", 12, false, {}),
	currentAmmoType = access("currentAmmoType", 13, false, {}),
	memoryCapacity = access("memoryCapacity", 14, false, {}),
	health = access("health", 15, false, {}),
	maxHealth = access("maxHealth", 16, false, {}),
	heat = access("heat", 17, false, {}),
	shield = access("shield", 18, false, {}),
	armor = access("armor", 19, false, {}),
	efficiency = access("efficiency", 20, false, {}),
	progress = access("progress", 21, false, {}),
	timescale = access("timescale", 22, false, {}),
	rotation = access("rotation", 23, false, {}),
	x = access("x", 24, false, {}),
	y = access("y", 25, false, {}),
	velocityX = access("velocityX", 26, false, {}),
	velocityY = access("velocityY", 27, false, {}),
	shootX = access("shootX", 28, false, {}),
	shootY = access("shootY", 29, false, {}),
	cameraX = access("cameraX", 30, false, {}),
	cameraY = access("cameraY", 31, false, {}),
	cameraWidth = access("cameraWidth", 32, false, {}),
	cameraHeight = access("cameraHeight", 33, false, {}),
	displayWidth = access("displayWidth", 34, false, {}),
	displayHeight = access("displayHeight", 35, false, {}),
	bufferSize = access("bufferSize", 36, false, {}),
	operations = access("operations", 37, false, {}),
	size = access("size", 38, false, {}),
	solid = access("solid", 39, false, {}),
	dead = access("dead", 40, false, {}),
	range = access("range", 41, false, {}),
	shooting = access("shooting", 42, false, {}),
	boosting = access("boosting", 43, false, {}),
	mineX = access("mineX", 44, false, {}),
	mineY = access("mineY", 45, false, {}),
	mining = access("mining", 46, false, {}),
	buildX = access("buildX", 47, false, {}),
	buildY = access("buildY", 48, false, {}),
	pingX = access("pingX", 49, false, {}),
	pingY = access("pingY", 50, false, {}),
	pingText = access("pingText", 51, false, {}),
	building = access("building", 52, false, {}),
	breaking = access("breaking", 53, false, {}),
	speed = access("speed", 54, false, {}),
	team = access("team", 55, false, {}),
	type = access("type", 56, false, {}),
	flag = access("flag", 57, false, {}),
	flying = access("flying", 58, false, {}),
	controlled = access("controlled", 59, false, {}),
	controller = access("controller", 60, false, {}),
	name = access("name", 61, false, {}),
	payloadCount = access("payloadCount", 62, false, {}),
	payloadType = access("payloadType", 63, false, {}),
	totalPayload = access("totalPayload", 64, false, {}),
	payloadCapacity = access("payloadCapacity", 65, false, {}),
	maxUnits = access("maxUnits", 66, false, {}),
	id = access("id", 67, false, {}),
	selectedBlock = access("selectedBlock", 68, false, {}),
	selectedRotation = access("selectedRotation", 69, false, {}),
	bulletLifetime = access("bulletLifetime", 70, false, {}),
	bulletTime = access("bulletTime", 71, false, {}),
	enabled = access("enabled", 72, false, { "to" }),
	shoot = access("shoot", 73, false, { "x", "y", "shoot" }),
	shootp = access("shootp", 74, true, { "unit", "shoot" }),
	config = access("config", 75, true, { "to" }),
	color = access("color", 76, false, { "to" }),
}

local privilegedAccess: { [LAccess]: boolean } = {
	[LAccess.cameraX] = true,
	[LAccess.cameraY] = true,
	[LAccess.cameraWidth] = true,
	[LAccess.cameraHeight] = true,
}

local all: { LAccess } = JavaEnum.values(LAccess :: any) :: any
local senseable: { LAccess } = {}
local senseablePrivileged: { LAccess } = {}
local controls: { LAccess } = {}
for _, t in all do
	if #t.params <= 1 and not privilegedAccess[t] then
		table.insert(senseable, t)
	end
	if #t.params <= 1 then
		table.insert(senseablePrivileged, t)
	end
	if #t.params > 0 then
		table.insert(controls, t)
	end
end

LAccess.all = table.freeze(all)
LAccess.senseable = table.freeze(senseable)
LAccess.senseablePrivileged = table.freeze(senseablePrivileged)
LAccess.controls = table.freeze(controls)
LAccess.settable = table.freeze({
	LAccess.x,
	LAccess.y,
	LAccess.velocityX,
	LAccess.velocityY,
	LAccess.rotation,
	LAccess.speed,
	LAccess.armor,
	LAccess.health,
	LAccess.shield,
	LAccess.team,
	LAccess.flag,
	LAccess.totalPower,
	LAccess.payloadType,
	LAccess.bulletTime,
	LAccess.bulletLifetime,
})

for l in privilegedAccess do
	l.privileged = privilegedAccess[l] == true
end

return LAccess
