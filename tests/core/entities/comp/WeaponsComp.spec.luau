--!strict
-- Rodustry: original file (GPL-3.0).
-- WeaponsComp (src/core/entities/comp/WeaponsComp.luau): for every unit type with weapons, random sequences of aiming,
-- controlling, turning, disarming and removing, each held to Java's bit for bit (tools/extract/VectorsUnits.java). Then
-- its update and a client's sounds, which Java's run leaves out.

local assert = require("../../../assert")
local units = require("../../../units")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local Num = require("../../../../src/core/java/Num")
local Rand = require("../../../../src/core/arc/math/Rand")
local RepairBeamWeapon = require("../../../../src/core/type/weapons/RepairBeamWeapon")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local WeaponsComp = require("../../../../src/core/entities/comp/WeaponsComp")

local f32 = Num.f32
local bits, row = units.bits, units.row

-- What a row is: its first value.
local CREATE, MOUNT, UNIT, DRAWS = 1, 4, 5, 9

-- What StatusComp leaves to another component, MechComp's kin in the game.
local GroundComp = {
	component = { name = "GroundComp" },
	fields = {},
	isGrounded = function(_entity: any): boolean
		return true
	end,
}

local Armed: any =
	EntityProcess.define({ name = "Armed", value = { WeaponsComp, GroundComp }, excludeGroups = { "all" } })

local function content()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- Runs a case as VectorsUnits.mounts does, and returns what is wrong with it, if anything.
local function run(case: any, steps: number): string?
	local rand = Rand.new(case.seed)
	local log = units.startLog(case.log)
	local unitType = Vars.content:unit(case.unit)
	local u, other = Armed.create(), {}
	u.type = unitType
	u:setupWeapons(unitType)
	row(CREATE, #u.mounts)
	for i, mount in u.mounts do
		row(
			CREATE,
			bits(mount.weapon == unitType.weapons:get(i - 1)),
			bits(getmetatable(mount) == RepairBeamWeapon.HealBeamMount)
		)
	end
	for step = 1, steps do
		if rand:randomInt(2) == 0 then
			u.x = rand:random(400)
			u.y = rand:random(400)
		end
		for _, mount in u.mounts do
			if rand:randomInt(2) == 0 then
				mount.target = other
			end
			if rand:randomInt(2) == 0 then
				mount.bullet = { owner = if rand:randomInt(2) == 0 then other else u, time = 0 }
				mount.bullet.lifetime = rand:random(1, if rand:randomInt(1) == 0 then 4 else 90)
			end
		end
		local reach = if rand:randomInt(4) == 0 then 0 elseif rand:randomInt(1) == 0 then 6 else 300
		local x = f32(u.x + rand:range(reach))
		local y = f32(u.y + rand:range(reach))
		local rotation = rand:random(360)
		local first = rand:randomInt(1) == 0
		local second = rand:randomInt(1) == 0
		local bullets = {}
		for i, mount in u.mounts do
			bullets[i] = mount.bullet or false
		end
		local action = rand:randomInt(8)
		if action == 0 then
			u:aim(x, y)
		elseif action == 1 then
			u:aim(x, y, first)
		elseif action == 2 then
			u:aim(Vec2.new(x, y))
		elseif action == 3 then
			u:controlWeapons(first)
		elseif action == 4 then
			u:controlWeapons(first, second)
		elseif action == 5 then
			u:setWeaponRotation(rotation)
		elseif action == 6 then
			u.disarmed = first
		else
			u.added = true
			u:remove()
		end
		row(
			UNIT,
			bits(u.x),
			bits(u.y),
			bits(u.aimX),
			bits(u.aimY),
			bits(u.isRotate),
			bits(u.isShooting),
			bits(u:canShoot())
		)
		for i, m in u.mounts do
			row(
				MOUNT,
				bits(m.rotation),
				bits(m.rotate),
				bits(m.shoot),
				bits(m.aimX),
				bits(m.aimY),
				bits(m.target ~= nil),
				bits(m.bullet ~= nil),
				bits(if bullets[i] then bullets[i].time else 0)
			)
		end
		if log.bad ~= nil then
			return `step {step}, {log.bad}`
		end
	end
	row(DRAWS, rand:nextInt())
	return units.endLog(case.log)
end

return {
	["every armed unit type's mounts are made, aimed, controlled and removed as Java's are"] = function()
		local before = Vars.content
		content()
		local data = units.read("mounts")
		local armed = 0
		for _, unitType in Vars.content:units() do
			armed += if unitType.weapons.size > 0 then 1 else 0
		end
		assert.equal(#data.cases, armed)
		for _, case in data.cases do
			assert.equal(run(case, data.steps), nil, case.unit)
		end
		Vars.content = before
	end,

	["update runs each mount's weapon, in order, and a removed unit's sounds stop"] = function()
		content()
		local log: { any } = {}
		local function weapon(name: string): any
			return {
				continuous = false,
				mountType = function(self: any): any
					return {
						weapon = self,
						sound = {
							stop = function()
								table.insert(log, `{name} stops`)
							end,
						},
					}
				end,
				update = function(_self: any, unit: any, mount: any)
					table.insert(log, { unit, mount })
				end,
			}
		end
		local u = Armed.create()
		assert.equal(#u.mounts, 0, "none until setupWeapons")
		u:setupWeapons({ weapons = Seq.with(weapon("left"), weapon("right")) })
		WeaponsComp.update(u)
		assert.equal(#log, 2)
		for i = 1, 2 do
			assert.equal(log[i][1], u)
			assert.equal(log[i][2], u.mounts[i])
		end
		table.clear(log)
		u:remove()
		assert.equal(#log, 0, "it wasn't added")
		u.added = true
		u:remove()
		assert.equal(log, { "left stops", "right stops" })
	end,
}
