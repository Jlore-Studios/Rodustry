--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/CellLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- Liquid that draws cells in its puddle.
local Color = require("../arc/graphics/Color")
local Draw = require("../arc/graphics/g2d/Draw")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fill = require("../arc/graphics/g2d/Fill")
local Geometry = require("../arc/math/geom/Geometry")
local Layer = require("../graphics/Layer")
local Liquid = require("./Liquid")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")

local f32 = Num.f32

local CellLiquid = setmetatable({}, Liquid)
CellLiquid.__index = CellLiquid

export type CellLiquid = any

-- Vars needs the content loader, which needs this class (ContentData's MODULES), so it is required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

-- Puddles and Liquids need the content too.
local puddlesModule: any = nil
local function puddles(): any
	if puddlesModule == nil then
		puddlesModule = (require :: any)("../entities/Puddles")
	end
	return puddlesModule
end

local liquidsModule: any = nil
local function liquids(): any
	if liquidsModule == nil then
		liquidsModule = (require :: any)("../content/Liquids")
	end
	return liquidsModule
end

-- CellLiquid(name, color), and CellLiquid(name), whose color is black, as on Liquid.
function CellLiquid.construct(self: CellLiquid, name: string, color: any?)
	Liquid.construct(self, name, color)
	self.colorFrom = Color.white:cpy()
	self.colorTo = Color.white:cpy()
	self.cells = 6
	self.spreadTarget = nil
	self.maxSpread = f32(0.75)
	self.spreadConversion = f32(1.2)
	self.spreadDamage = f32(0.11)
	self.removeScaling = f32(0.25)
end

function CellLiquid.new(name: string, color: any?): CellLiquid
	local self = setmetatable({}, CellLiquid)
	CellLiquid.construct(self, name, color)
	return self
end

function CellLiquid.update(self: CellLiquid, puddle: any)
	if not vars().state.rules.fire then
		return
	end

	local target = self.spreadTarget
	if target ~= nil then
		local Puddles = puddles()
		local maxLiquid = Puddles.maxLiquid
		local scaling = Mathf.pow(Mathf.clamp(f32(puddle.amount / maxLiquid)), 2)
		local reacted = false

		for _, point in Geometry.d4c do
			local tile = puddle.tile:nearby(point)
			if
				tile ~= nil
				and tile.build ~= nil
				and tile.build.liquids ~= nil
				and tile.build.liquids:get(target) > f32(0.0001)
			then
				local amount = Num.min(tile.build.liquids:get(target), f32(f32(self.maxSpread * Time.delta) * scaling))
				tile.build.liquids:remove(target, f32(amount * self.removeScaling))
				Puddles.deposit(tile, self, f32(amount * self.spreadConversion))
				reacted = true
			end
		end

		--damage thing it is on
		local build = puddle.tile.build
		if
			self.spreadDamage > 0
			and build ~= nil
			and build.liquids ~= nil
			and build.liquids:get(target) > f32(0.0001)
		then
			reacted = true

			--spread in 4 adjacent directions around thing it is on
			local amountSpread = f32(
				Num.min(f32(build.liquids:get(target) * self.spreadConversion), f32(self.maxSpread * Time.delta)) / 2
			)
			for _, dir in Geometry.d4Field do
				local other = puddle.tile:nearby(dir)
				if other ~= nil then
					Puddles.deposit(puddle.tile, other, puddle.liquid, amountSpread)
				end
			end

			build:damage(f32(f32(self.spreadDamage * Time.delta) * scaling))
		end

		--spread to nearby puddles
		for _, point in Geometry.d4Field do
			local tile = puddle.tile:nearby(point)
			if tile ~= nil then
				local other = Puddles.get(tile)
				if other ~= nil and other.liquid == target then
					local amount = Num.min(
						other.amount,
						Num.max(
							f32(f32(self.maxSpread * Time.delta) * scaling),
							f32(f32(other.amount * f32(0.25)) * scaling)
						)
					)
					other.amount = f32(other.amount - amount)
					puddle.amount = f32(puddle.amount + amount)
					reacted = true
					if other.amount <= f32(maxLiquid / 3) then
						other:remove()
						Puddles.deposit(tile, puddle.tile, self, Num.max(amount, f32(maxLiquid / 3)))
					end
				end
			end
		end

		if reacted and self == liquids().neoplasm then
			Events.fire(EventType.Trigger.neoplasmReact)
		end
	end
end

function CellLiquid.react(self: CellLiquid, other: any, amount: number, _tile: any, _x: number, _y: number): number
	if other == self.spreadTarget then
		return amount
	end
	return 0
end

function CellLiquid.drawPuddle(self: CellLiquid, puddle: any)
	Liquid.drawPuddle(self, puddle)

	local tile = puddle.tile
	local baseLayer = if tile ~= nil and tile:block().solid or tile.build ~= nil
		then Layer.blockOver
		else f32(Layer.debris - 0.5)

	local rand = Liquid.rand
	local id = puddle.id
	local x, y = puddle.x, puddle.y
	local f = Mathf.clamp(puddle.amount / (puddles().maxLiquid / 1.5))
	local smag = if tile:floor().isLiquid then f32(0.8) else 0
	local sscl = 25
	local length = f32(math.max(f, f32(0.3)) * 9)

	rand:setSeed(id)
	for i = 0, self.cells - 1 do
		Draw.z(f32(f32(baseLayer + f32(i / 1000)) + f32(Num.imod(id, 100) / 10000)))
		local angle = rand:random(360)
		Tmp.v1:trns(angle, rand:random(length))
		local vx = x + Tmp.v1.x
		local vy = y + Tmp.v1.y

		Draw.color(self.colorFrom, self.colorTo, rand:random(1))

		local radius = f * 3.8 * rand:random(f32(0.35), 1)
		local period = f32(75 * rand:random(1, 2))
		Fill.circle(
			vx + Mathf.sin(f32(Time.time + i * 532), sscl, smag),
			vy + Mathf.sin(f32(Time.time + i * 53), sscl, smag),
			radius * Mathf.absin(f32(Time.time + Num.imod(i + id, 60) * 54), period, 1)
		)
	end

	Draw.color()
end

function CellLiquid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == CellLiquid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return CellLiquid
