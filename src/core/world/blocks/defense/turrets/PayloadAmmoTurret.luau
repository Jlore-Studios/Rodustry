--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/PayloadAmmoTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the building's bar.

-- A turret fed payloads -- whole blocks or units -- each accepted one firing its own
-- bullet type; upstream marks the class do-not-use, and no base block uses it. init adds
-- the payload filter consumer that takes them: upstream's anonymous ConsumePayloadFilter
-- subclass, here one instance carrying its overrides (an efficiency that reads the
-- building's held payloads, an empty display, and a build that waits for the UI tables
-- like the base class's), and records the ammo contents in key order as ammoKeys.
--
-- The translation:
--   - ammo takes its content, bullet pairs as one Luau array, as a Java varargs
--     parameter does (CLAUDE.md rule 3), and hands them to ObjectMap.of.
--   - limitRange() and limitRange(margin) are one method, the margin optional at
--     upstream's 1; unlike Turret's it writes each bullet's lifetime directly.
--   - init first puts a dumped ammoTypes back in its ObjectMap (adoptAmmoTypes,
--     port-only, as ItemTurret's does), and ammoKeys comes from the map when upstream
--     copies its keys to an array there, so a hand-made turret holds nil until init.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: the building's displayBars.
local ConsumePayloadFilter = require("../../../consumers/ConsumePayloadFilter")
local Num = require("../../../../java/Num")
local ObjectMap = require("../../../../arc/struct/ObjectMap")
local PayloadSeq = require("../../../../type/PayloadSeq")
local Stat = require("../../../meta/Stat")
local StatValues = require("../../../meta/StatValues")
local Turret = require("./Turret")

local f32 = Num.f32

local function notPorted(what: string): never
	error(`PayloadAmmoTurret: not yet ported ({what})`, 3)
end

local PayloadAmmoTurret = setmetatable({}, Turret)
PayloadAmmoTurret.__index = PayloadAmmoTurret

export type PayloadAmmoTurret = any

-- A dumped ammoTypes (a plain table of pairs) back in its ObjectMap.
local function adoptAmmoTypes(self: PayloadAmmoTurret)
	local value = self.ammoTypes
	if type(value) == "table" and getmetatable(value) == nil and value["$map"] ~= nil then
		local map = ObjectMap.new()
		for _, pair in value["$map"] do
			map:put(pair[1], pair[2])
		end
		self.ammoTypes = map
	end
end

function PayloadAmmoTurret.construct(self: PayloadAmmoTurret, name: string)
	Turret.construct(self, name)
	self.ammoTypes = ObjectMap.new()
	self.ammoKeys = nil

	self.maxAmmo = 3
	self.acceptsPayload = true
end

function PayloadAmmoTurret.new(name: string): PayloadAmmoTurret
	local self = setmetatable({}, PayloadAmmoTurret)
	PayloadAmmoTurret.construct(self, name)
	return self
end

-- Sets the accepted ammo, as block, bullet, block, bullet.
function PayloadAmmoTurret.ammo(self: PayloadAmmoTurret, objects: { any })
	self.ammoTypes = ObjectMap.of(table.unpack(objects))
end

-- Trims every ammo bullet's life to this turret's range.
function PayloadAmmoTurret.limitRange(self: PayloadAmmoTurret, margin: number?)
	local m = if margin ~= nil then margin else 1
	for _, entry in self.ammoTypes:copy():entries() do
		entry.value.lifetime = f32(f32(self.range + m) / entry.value.speed)
	end
end

function PayloadAmmoTurret.setStats(self: PayloadAmmoTurret)
	Turret.setStats(self)

	self.stats:remove(Stat.itemCapacity)
	self.stats:add(Stat.ammo, StatValues.ammo(self.ammoTypes, true))
end

function PayloadAmmoTurret.init(self: PayloadAmmoTurret)
	adoptAmmoTypes(self)

	local consumer = ConsumePayloadFilter.new(function(i: any): boolean
		return self.ammoTypes:containsKey(i)
	end)
	consumer.efficiency = function(_consumer: any, build: any): number
		return if build.payloads ~= nil and build.payloads:any() then 1 else 0
	end
	consumer.display = function(_consumer: any, _stats: any) end
	self:consume(consumer)

	self.ammoKeys = self.ammoTypes:keys():toSeq():toArray()

	Turret.init(self)
end

-- Upstream's inner class PayloadTurretBuild.
local TurretBuild: any = Turret.TurretBuild
local PayloadTurretBuild: any = setmetatable({}, TurretBuild)
PayloadTurretBuild.__index = PayloadTurretBuild
PayloadAmmoTurret.PayloadTurretBuild = PayloadTurretBuild
PayloadAmmoTurret.buildClass = PayloadTurretBuild

function PayloadTurretBuild.construct(self: any, block: any)
	TurretBuild.construct(self, block)
	self.payloads = PayloadSeq.new()
end

function PayloadTurretBuild.currentAmmo(self: any): any
	for _, content in self.block.ammoKeys do
		if self.payloads:contains(content) then
			return content
		end
	end
	return nil
end

function PayloadTurretBuild.acceptPayload(self: any, _source: any, payload: any): boolean
	return self.payloads:total() < self.block.maxAmmo and self.block.ammoTypes:containsKey(payload:content())
end

function PayloadTurretBuild.handlePayload(self: any, _source: any, payload: any)
	self.payloads:add(payload:content())
end

function PayloadTurretBuild.hasAmmo(self: any): boolean
	return self.payloads:total() > 0
end

function PayloadTurretBuild.useAmmo(self: any): any
	for _, content in self.block.ammoKeys do
		if self.payloads:contains(content) then
			self.payloads:remove(content)
			return self.block.ammoTypes:get(content)
		end
	end
	return nil
end

function PayloadTurretBuild.peekAmmo(self: any): any
	for _, content in self.block.ammoKeys do
		if self.payloads:contains(content) then
			return self.block.ammoTypes:get(content)
		end
	end
	return nil
end

function PayloadTurretBuild.getPayloads(self: any): any
	return self.payloads
end

function PayloadTurretBuild.getAmmoContent(self: any): any
	if not self.payloads:isEmpty() then
		for _, content in self.block.ammoKeys do
			if self.payloads:contains(content) then
				return content
			end
		end
	end
	return nil
end

function PayloadTurretBuild.getAmmoFraction(self: any): number
	return f32(self.totalAmmo / self.block.maxAmmo)
end

function PayloadTurretBuild.updateTile(self: any)
	self.totalAmmo = self.payloads:total()
	TurretBuild.updateTile(self)
end

function PayloadTurretBuild.displayBars(_self: any, _bars: any)
	notPorted("UI")
end

function PayloadTurretBuild.write(self: any, write: any)
	TurretBuild.write(self, write)
	self.payloads:write(write)
end

function PayloadTurretBuild.read(self: any, read: any, revision: number)
	TurretBuild.read(self, read, revision)
	self.payloads:read(read)
	self.payloads:removeAll(function(u: any): boolean
		return not self.block.ammoTypes:containsKey(u)
	end)
end

-- Whether x is a PayloadAmmoTurret: its class, or a superclass of its class, is
-- PayloadAmmoTurret.
function PayloadAmmoTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadAmmoTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadAmmoTurret
