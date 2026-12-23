--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/FireComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the client's sound; the comp as a mixin.

-- A fire on a tile: it burns out on its own, faster on what doesn't burn, spreads and throws fireballs on what does, and
-- hurts what it stands on.
--
-- Partial (port/status.json), erroring "not yet ported": the looping sound of a client.
local Attribute = require("../../world/meta/Attribute")
local Core = require("../../arc/Core")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Drawf = require("../../graphics/Drawf")
local Fires = require("../Fires")
local Fx = require("../../content/Fx")
local Geometry = require("../../arc/math/geom/Geometry")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local PosComp = require("./PosComp")
local Puddles = require("../Puddles")
local StatusEffects = require("../../content/StatusEffects")
local SyncComp = require("./SyncComp")
local Team = require("../../game/Team")
local Time = require("../../arc/util/Time")
local TimedComp = require("./TimedComp")

local f32 = Num.f32

local FireComp = {}

local frames, duration = 40, 90
FireComp.frames = frames
FireComp.duration = duration

local spreadDelay, fireballDelay = 22, 40
-- The atlas's, found on first use.
local regions: { any } = {}
local warmupDuration = 20
local ticksPerFrame = f32(duration / frames)
local damageDelay = 40
local tileDamage, unitDamage = f32(1.8), 3

export type Fields = {
	tile: any,
	puddleFlammability: number,
	damageTimer: number,
	spreadTimer: number,
	fireballTimer: number,
	warmup: number,
	animation: number,
}

FireComp.fields = {
	puddleFlammability = 0,
	warmup = 0,
}

FireComp.component = {
	name = "FireComp",
	base = true,
	depends = { TimedComp, PosComp, SyncComp, DrawComp } :: { any },
	nulls = { "tile" },
	fresh = {
		-- in the generated class's order, which is by name
		{
			name = "animation",
			primitive = true,
			make = function(): any
				return Mathf.randomInt(frames - 1)
			end,
		},
		{
			name = "damageTimer",
			primitive = true,
			make = function(): any
				return Mathf.random(40)
			end,
		},
		{
			name = "fireballTimer",
			primitive = true,
			make = function(): any
				return Mathf.random(fireballDelay)
			end,
		},
		{
			name = "spreadTimer",
			primitive = true,
			make = function(): any
				return Mathf.random(spreadDelay)
			end,
		},
	},
	replace = { clipSize = true },
}

local function notPorted(what: string): never
	error(`FireComp: not yet ported ({what})`, 3)
end

-- Vars and Bullets need the content, which needs this module's users, so they are required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

local function burns(unit: any): boolean
	return not unit:isFlying() and not unit:isImmune(StatusEffects.burning)
end

local function burn(unit: any)
	unit:apply(StatusEffects.burning, 60 * 5)
end

function FireComp.update(entity: any)
	local Vars = vars()
	local delta = Time.delta
	entity.animation = f32(entity.animation + f32(delta / ticksPerFrame))
	entity.warmup = f32(entity.warmup + delta)
	-- Java's float %, exact on doubles that hold floats; neither side is negative
	entity.animation = entity.animation % frames

	if not Vars.headless then
		notPorted("sounds")
	end

	--faster updates -> disappears more quickly
	local speedMultiplier = f32(1 + Num.max(f32(Vars.state.envAttrs:get(Attribute.water) * 10), 0))
	entity.time = Mathf.clamp(f32(entity.time + f32(delta * speedMultiplier)), 0, entity.lifetime)

	if Vars.net:client() then
		return
	end

	local tile = entity.tile
	if entity.time >= entity.lifetime or tile == nil or entity.lifetime ~= entity.lifetime then
		entity:remove()
		return
	end

	local build = tile.build
	local damage = build ~= nil

	local flammability = f32(tile:getFlammability() + entity.puddleFlammability)

	if not damage and flammability <= 0 then
		entity.time = f32(entity.time + f32(delta * 8))
	end

	if damage then
		entity.lifetime = f32(entity.lifetime + f32(Mathf.clamp(f32(flammability / 8), 0, f32(0.6)) * delta))
	end

	if flammability > 1 then
		entity.spreadTimer = f32(entity.spreadTimer + f32(delta * Mathf.clamp(f32(flammability / 5), f32(0.3), 2)))
		if entity.spreadTimer >= spreadDelay then
			entity.spreadTimer = 0
			local p = Geometry.d4Field[Mathf.randomInt(3) + 1]
			local other = Vars.world:tile(tile.x + p.x, tile.y + p.y)
			Fires.create(other)
		end
	end

	if flammability > 0 then
		entity.fireballTimer = f32(entity.fireballTimer + f32(delta * Mathf.clamp(f32(flammability / 10), 0, 0.5)))
		if entity.fireballTimer >= fireballDelay then
			entity.fireballTimer = 0
			((require :: any)("../../content/Bullets")).fireball:createNet(
				Team.derelict,
				entity.x,
				entity.y,
				Mathf.random(360),
				-1,
				1,
				1
			)
		end
	end

	--apply damage to nearby units & building
	entity.damageTimer = f32(entity.damageTimer + delta)
	if entity.damageTimer >= damageDelay then
		entity.damageTimer = 0
		local p = Puddles.get(tile)
		entity.puddleFlammability = if p ~= nil then f32(p:getFlammability() / 3) else 0

		if damage then
			build:damage(tileDamage)
		end
		Damage.damageUnits(nil, tile:worldx(), tile:worldy(), Vars.tilesize, unitDamage, burns, burn)
	end
end

function FireComp.draw(entity: any)
	if regions[1] == nil then
		for i = 0, frames - 1 do
			regions[i + 1] = Core.atlas:find("fire" .. i)
		end
	end

	local alpha = Mathf.clamp(entity.warmup / warmupDuration)
	Draw.color(1, 1, 1, alpha)
	Draw.z(Layer.effect)
	Draw.rect(
		regions[math.min(Num.toInt(entity.animation), #regions - 1) + 1],
		entity.x + Mathf.randomSeedRange(Num.toInt(entity.y), 2),
		entity.y + Mathf.randomSeedRange(Num.toInt(entity.x), 2)
	)
	Draw.reset()

	Drawf.light(entity.x, entity.y, 50 + Mathf.absin(5, 5), Pal.lightFlame, f32(0.6) * alpha)
end

function FireComp.clipSize(_entity: any): number
	return 25
end

function FireComp.remove(entity: any)
	Fx.fireRemove:at(entity.x, entity.y, entity.animation)
	Fires.remove(entity.tile)
end

function FireComp.afterRead(entity: any)
	Fires.register(entity)
end

function FireComp.afterSync(entity: any)
	Fires.register(entity)
end

return FireComp
