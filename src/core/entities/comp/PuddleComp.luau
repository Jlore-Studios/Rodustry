--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PuddleComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A puddle of a liquid on a tile: it dries up on its own, spreads to the tiles around it when it is full, and gives the
-- grounded units in it its liquid's effect.
--
-- A puddle that is no longer its tile's leaves the all and draw groups but stays in sync's, as upstream's does.
local Blocks = require("../../content/Blocks")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Fires = require("../Fires")
local Fx = require("../../content/Fx")
local Geometry = require("../../arc/math/geom/Geometry")
local Groups = require("../../gen/Groups")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Puddles = require("../Puddles")
local Rect = require("../../arc/math/geom/Rect")
local SyncComp = require("./SyncComp")
local Time = require("../../arc/util/Time")
local Units = require("../Units")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local PuddleComp = {}

local maxLiquid = Puddles.maxLiquid
-- maxLiquid / 1.5f, which upstream writes out each time.
local spreadAt = f32(maxLiquid / 1.5)

local rect, rect2 = Rect.new(), Rect.new()

local paramPuddle: any = nil
local function unitCons(unit: any)
	if unit:isGrounded() and not unit.type.hovering then
		unit:hitbox(rect2)
		if rect:overlaps(rect2) then
			unit:apply(paramPuddle.liquid.effect, 60 * 2)

			if unit.vel:len2() > f32(f32(0.1) * f32(0.1)) then
				Fx.ripple:at(unit.x, unit.y, unit.type.rippleScale, paramPuddle.liquid.color)
			end
		end
	end
end

export type Fields = {
	accepting: number,
	updateTime: number,
	lastRipple: number,
	effectTime: number,
	amount: number,
	tile: any,
	liquid: any,
}

PuddleComp.fields = {
	accepting = 0,
	updateTime = 0,
	amount = 0,
}

PuddleComp.component = {
	name = "PuddleComp",
	base = true,
	depends = { PosComp, DrawComp, SyncComp } :: { any },
	nulls = { "tile", "liquid" },
	fresh = {
		-- in the generated class's order, which is by name
		{
			name = "effectTime",
			primitive = true,
			make = function(): any
				return Mathf.random(50)
			end,
		},
		{
			name = "lastRipple",
			primitive = true,
			make = function(): any
				return f32(Time.time + Mathf.random(40))
			end,
		},
	},
	replace = { clipSize = true },
}

-- Vars needs the content, which needs this module's users, so it is required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

function PuddleComp.getFlammability(entity: any): number
	return f32(entity.liquid.flammability * entity.amount)
end

function PuddleComp.update(entity: any)
	local liquid, tile = entity.liquid, entity.tile
	if liquid == nil or tile == nil then
		entity:remove()
		return
	end

	local Vars = vars()
	local delta = Time.delta
	local addSpeed = if entity.accepting > 0 then 3 else 0

	entity.amount = f32(entity.amount - f32(f32(delta * f32(1 - liquid.viscosity)) / (5 + addSpeed)))
	entity.amount = f32(entity.amount + entity.accepting)
	entity.amount = Num.min(entity.amount, maxLiquid)
	entity.accepting = 0

	if entity.amount >= spreadAt then
		local deposited = Num.min(f32(f32(entity.amount - spreadAt) / 4), f32(f32(0.3) * delta))
		local targets = 0
		for _, point in Geometry.d4Field do
			local other = Vars.world:tile(tile.x + point.x, tile.y + point.y)
			if other ~= nil and (other:block() == Blocks.air or liquid.moveThroughBlocks) then
				targets += 1
				Puddles.deposit(other, tile, liquid, deposited, false)
			end
		end
		entity.amount = f32(entity.amount - f32(deposited * targets))
	end

	if liquid.capPuddles then
		entity.amount = Mathf.clamp(entity.amount, 0, maxLiquid)
	end

	if entity.amount <= 0 then
		entity:remove()
		return
	end

	if Puddles.get(tile) ~= entity and entity.added then
		--force removal without pool free
		Groups.all:remove(entity)
		Groups.draw:remove(entity)
		entity.added = false
		return
	end

	--effects-only code
	if entity.amount >= f32(maxLiquid / 2) and entity.updateTime <= 0 then
		paramPuddle = entity

		Units.nearby(
			rect:setSize(f32(Mathf.clamp(f32(entity.amount / spreadAt)) * 10)):setCenter(entity.x, entity.y),
			unitCons
		)

		if liquid.temperature > f32(0.7) and tile.build ~= nil and Mathf.chance(0.5) then
			Fires.create(tile)
		end

		entity.updateTime = 40

		if tile.build ~= nil then
			tile.build:puddleOn(entity)
		end
	end

	if not Vars.headless and liquid.particleEffect ~= Fx.none then
		entity.effectTime = f32(entity.effectTime + delta)
		if entity.effectTime >= liquid.particleSpacing then
			local size = f32(Mathf.clamp(f32(entity.amount / spreadAt)) * 4)
			local x = f32(entity.x + Mathf.range(size))
			liquid.particleEffect:at(x, f32(entity.y + Mathf.range(size)))
			entity.effectTime = 0
		end
	end

	entity.updateTime = f32(entity.updateTime - delta)

	liquid:update(entity)
end

function PuddleComp.draw(entity: any)
	Draw.z(Layer.debris - 1)

	entity.liquid:drawPuddle(entity)
end

function PuddleComp.clipSize(_entity: any): number
	return 50 --high for light drawing
end

function PuddleComp.remove(entity: any)
	Puddles.remove(entity.tile)
end

function PuddleComp.afterRead(entity: any)
	Puddles.register(entity)
end

function PuddleComp.afterSync(entity: any)
	if entity.liquid ~= nil then
		Puddles.register(entity)
	end
end

return PuddleComp
