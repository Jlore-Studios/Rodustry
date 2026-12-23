--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LogicFx.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: EffectEntry's fields take a Field suffix where a builder method has the name.

-- The effects the effect instruction can make, by the names programs use.
--
-- The translation: an EffectEntry's name, size, rotate, color, data and bounds are nameField, sizeField and so on, as
-- the methods that set them have those names. data(Class) takes the class's table.
local Block = require("../world/Block")
local Fx = require("../content/Fx")
local Num = require("../java/Num")
local OrderedMap = require("../arc/struct/OrderedMap")

local EffectEntry = {}
EffectEntry.__index = EffectEntry

type Fields = {
	nameField: string,
	effect: any,
	sizeField: boolean,
	rotateField: boolean,
	colorField: boolean,
	dataField: any,
	-- cached bounds for this effect, negative if unset
	boundsField: number,
}

export type EffectEntry = typeof(setmetatable({} :: Fields, EffectEntry))

function EffectEntry.new(effect: any): EffectEntry
	return setmetatable(
		{
			nameField = "",
			effect = effect,
			sizeField = false,
			rotateField = false,
			colorField = false,
			dataField = nil,
			boundsField = -1,
		} :: Fields,
		EffectEntry
	)
end

function EffectEntry.bounds(self: EffectEntry, bounds: number): EffectEntry
	self.boundsField = Num.f32(bounds)
	return self
end

function EffectEntry.name(self: EffectEntry, name: string): EffectEntry
	self.nameField = name
	return self
end

function EffectEntry.size(self: EffectEntry): EffectEntry
	self.sizeField = true
	return self
end

function EffectEntry.rotate(self: EffectEntry): EffectEntry
	self.rotateField = true
	return self
end

function EffectEntry.color(self: EffectEntry): EffectEntry
	self.colorField = true
	return self
end

function EffectEntry.data(self: EffectEntry, data: any): EffectEntry
	self.dataField = data
	return self
end

local LogicFx = { EffectEntry = EffectEntry }

local map = OrderedMap.new()

-- Adds an effect entry to the map.
function LogicFx.add(name: string, entry: EffectEntry)
	entry.nameField = name
	map:put(name, entry)
end

LogicFx.add("warn", EffectEntry.new(Fx.unitCapKill))
LogicFx.add("cross", EffectEntry.new(Fx.unitEnvKill))
LogicFx.add("blockFall", EffectEntry.new(Fx.blockCrash):data(Block):bounds(100))
LogicFx.add("placeBlock", EffectEntry.new(Fx.placeBlock):size())
LogicFx.add("placeBlockSpark", EffectEntry.new(Fx.coreLaunchConstruct):size())
LogicFx.add("breakBlock", EffectEntry.new(Fx.breakBlock):size())
LogicFx.add("spawn", EffectEntry.new(Fx.spawn))
LogicFx.add("trail", EffectEntry.new(Fx.colorTrail):size():color())
LogicFx.add("breakProp", EffectEntry.new(Fx.breakProp):size():color())
LogicFx.add("smokeCloud", EffectEntry.new(Fx.missileTrailSmoke):color())
LogicFx.add("vapor", EffectEntry.new(Fx.vapor):color())
LogicFx.add("hit", EffectEntry.new(Fx.hitBulletColor):color())
LogicFx.add("hitSquare", EffectEntry.new(Fx.hitSquaresColor):color())
LogicFx.add("shootSmall", EffectEntry.new(Fx.shootSmall):color():rotate())
LogicFx.add("shootBig", EffectEntry.new(Fx.shootTitan):color():rotate())
LogicFx.add("smokeSmall", EffectEntry.new(Fx.shootSmallSmoke):rotate())
LogicFx.add("smokeBig", EffectEntry.new(Fx.shootBigSmoke):rotate())
LogicFx.add("smokeColor", EffectEntry.new(Fx.shootSmokeTitan):rotate():color())
LogicFx.add("smokeSquare", EffectEntry.new(Fx.shootSmokeSquare):rotate():color())
LogicFx.add("smokeSquareBig", EffectEntry.new(Fx.shootSmokeSquareBig):rotate():color())
LogicFx.add("spark", EffectEntry.new(Fx.hitLaserBlast):color())
LogicFx.add("sparkBig", EffectEntry.new(Fx.circleColorSpark):color())
LogicFx.add("sparkShoot", EffectEntry.new(Fx.colorSpark):rotate():color())
LogicFx.add("sparkShootBig", EffectEntry.new(Fx.randLifeSpark):rotate():color())
LogicFx.add("drill", EffectEntry.new(Fx.mine):color())
LogicFx.add("drillBig", EffectEntry.new(Fx.mineHuge):color())
LogicFx.add("lightBlock", EffectEntry.new(Fx.lightBlock):size():color())
LogicFx.add("explosion", EffectEntry.new(Fx.dynamicExplosion):size())
LogicFx.add("smokePuff", EffectEntry.new(Fx.smokePuff):color())
LogicFx.add("sparkExplosion", EffectEntry.new(Fx.titanExplosion):color())
LogicFx.add("crossExplosion", EffectEntry.new(Fx.dynamicSpikes):size():color())
LogicFx.add("wave", EffectEntry.new(Fx.dynamicWave):size():color())
LogicFx.add("bubble", EffectEntry.new(Fx.airBubble))

-- Every entry, in the order they were added.
function LogicFx.entries(): any
	return map:orderedKeys():map(function(s)
		return map:get(s)
	end)
end

function LogicFx.get(name: string): EffectEntry?
	return map:get(name)
end

function LogicFx.all(): { string }
	return map:orderedKeys():toArray()
end

return LogicFx
