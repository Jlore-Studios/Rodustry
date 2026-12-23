--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/BeamDrill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bar's contents, the booster stat and the loading of its regions.

-- A drill that mines walls ahead of it with beams, one per tile of its facing side, up to
-- range tiles away: its building gathers each facing wall's drop every getDrillTime ticks.
--
-- The translation: init first puts a dumped drillMultipliers and blockedItems back in their
-- classes (port-only, as Drill's init does). rand starts where Java's new Rand(0) does
-- (Rand's header); a content build's dump keeps the constructor's (the $rand marker).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BeamDrillBuild is whole.
--     tests/productionreplay.luau holds it to Java, update by update.
--   - Rendering: the @Load regions are Block.load's to fill, which isn't ported. What is drawn with
--     them is whole, and tests/productiondraws.luau holds it to Java.
--   - Stats: setStats' booster line reads the bundle text, as Drill's does.
--     UI: setBars' drill-speed bar is stored under its name, its contents
--     error, as every bar's do. The sounds are nil, as every block's are.
local Angles = require("../../../arc/math/Angles")
local Blending = require("../../../arc/graphics/Blending")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Floor = require("../environment/Floor")
local Geometry = require("../../../arc/math/geom/Geometry")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Lod = require("../../../graphics/Lod")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Rand = require("../../../arc/math/Rand")
local Seq = require("../../../arc/struct/Seq")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StaticWall = require("../environment/StaticWall")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BeamDrill = setmetatable({}, Block)
BeamDrill.__index = BeamDrill

export type BeamDrill = any

local function notPorted(what: string): never
	error(`BeamDrill: not yet ported ({what})`, 3)
end

-- A dumped drillMultipliers (a plain table of pairs) back in its map, and a dumped
-- blockedItems list back in a Seq.
local function adoptCollections(self: BeamDrill)
	local multipliers = self.drillMultipliers
	if type(multipliers) == "table" and getmetatable(multipliers) == nil and multipliers["$map"] ~= nil then
		local map = ObjectFloatMap.new()
		for _, pair in multipliers["$map"] do
			map:put(pair[1], pair[2])
		end
		self.drillMultipliers = map
	end
	local blocked = self.blockedItems
	if type(blocked) == "table" and getmetatable(blocked) == nil and blocked["$class"] == nil then
		self.blockedItems = Seq.with(table.unpack(blocked))
	end
end

function BeamDrill.construct(self: BeamDrill, name: string)
	Block.construct(self, name)
	self.rand = Rand.new()

	self.laser = nil
	self.laserEnd = nil
	self.laserCenter = nil

	self.laserBoost = nil
	self.laserEndBoost = nil
	self.laserCenterBoost = nil

	self.topRegion = nil
	self.glowRegion = nil

	self.drillTime = f32(200)
	self.range = 5
	self.tier = 1
	self.laserWidth = f32(0.65)
	-- How many times faster the drill will progress when boosted by an optional consumer.
	self.optionalBoostIntensity = f32(2.5)

	-- Multipliers of drill speed for each item. Defaults to 1.
	self.drillMultipliers = ObjectFloatMap.new()
	-- Special exemption item that this drill can't mine.
	self.blockedItem = nil
	-- Special exemption items that this drill can't mine.
	self.blockedItems = nil

	self.sparkColor = Color.valueOf("fd9e81")
	self.glowColor = Color.white
	self.glowIntensity = f32(0.2)
	self.pulseIntensity = f32(0.07)
	self.glowScl = f32(3)
	self.sparks = 7
	self.sparkRange = f32(10)
	self.sparkLife = f32(27)
	self.sparkRecurrence = f32(4)
	self.sparkSpread = f32(45)
	self.sparkSize = f32(3.5)

	self.boostHeatColor = Color.sky:cpy():mul(f32(0.87))
	self.heatColor = Color.new(1, f32(0.35), f32(0.35), f32(0.9))
	self.heatPulse = f32(0.3)
	self.heatPulseScl = f32(7)

	self.hasItems = true
	self.rotate = true
	self.update = true
	self.solid = true
	self.drawArrow = false
	self.regionRotated1 = 1
	self.ignoreLineRotation = true
	self.ambientSoundVolume = f32(0.05)
	self.ambientSound = Sounds.loopMineBeam

	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.flags = EnumSet.of(BlockFlag.drill)
end

function BeamDrill.new(name: string): BeamDrill
	local self = setmetatable({}, BeamDrill)
	BeamDrill.construct(self, name)
	return self
end

function BeamDrill.init(self: BeamDrill)
	adoptCollections(self)
	self:updateClipRadius((self.range + 2) * Vars.tilesize)
	Block.init(self)
	if self.blockedItems == nil and self.blockedItem ~= nil then
		self.blockedItems = Seq.with(self.blockedItem)
	end
end

function BeamDrill.setBars(self: BeamDrill)
	Block.setBars(self)

	self:addBar("drillspeed", function(_entity: any): any
		return notPorted("UI")
	end)
end

function BeamDrill.outputsItems(_self: BeamDrill): boolean
	return true
end

function BeamDrill.rotatedOutput(_self: BeamDrill, _x: number, _y: number, _destination: any?): boolean
	return false
end

function BeamDrill.icons(self: BeamDrill): { any }
	return { self.region, self.topRegion }
end

function BeamDrill.drawPlanRegion(self: BeamDrill, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

-- Whether a wall's drop is one the drill can take: upstream writes this out in canPlaceOn and in updateFacing.
local function canDrill(self: BeamDrill, drop: any): boolean
	return drop ~= nil
		and drop.hardness <= self.tier
		and (self.blockedItems == nil or not self.blockedItems:contains(drop))
end

function BeamDrill.setStats(self: BeamDrill)
	Block.setStats(self)

	self.stats:add(
		Stat.drillTier,
		StatValues.drillables(self.drillTime, 0, self.size, self.drillMultipliers, function(b: any): boolean
			return (Floor.instanceOf(b) and b.wallOre and canDrill(self, b.itemDrop))
				or (StaticWall.instanceOf(b) and canDrill(self, b.itemDrop))
		end)
	)

	self.stats:add(Stat.drillSpeed, f32(60 / self.drillTime * self.size), StatUnit.itemsSecond)

	if self.optionalBoostIntensity ~= 1 then
		local consBase = self:findConsumer(function(f: any): boolean
			return ConsumeLiquidBase.instanceOf(f) and f.booster
		end)
		if consBase ~= nil then
			self.stats:replace(
				Stat.booster,
				StatValues.speedBoosters(
					"{0}" .. StatUnit.timesSpeed:localized(),
					consBase.amount,
					self.optionalBoostIntensity,
					false,
					function(liquid: any): boolean
						return consBase:consumes(liquid)
					end
				)
			)
		end
	end
end

function BeamDrill.drawPlace(self: BeamDrill, x: number, y: number, rotation: number, valid: boolean)
	local tilesize = Vars.tilesize
	local item: any, invalidItem: any = nil, nil
	local multiple = false
	local count = 0

	for i = 0, self.size - 1 do
		self:nearbySide(x, y, rotation, i, Tmp.p1)

		local j = 0
		local found: any = nil
		while j < self.range do
			local rx = Tmp.p1.x + Geometry.d4x(rotation) * j
			local ry = Tmp.p1.y + Geometry.d4y(rotation) * j
			local other = (Vars.world :: any):tile(rx, ry)
			if other ~= nil and other:solid() then
				local drop = other:wallDrop()
				if drop ~= nil then
					if
						drop.hardness <= self.tier
						and (self.blockedItems == nil or not self.blockedItems:contains(drop))
					then
						found = drop
						count += 1
					else
						invalidItem = drop
					end
				end
				break
			end
			j += 1
		end

		if found ~= nil then
			--check if multiple items will be drilled
			if item ~= found and item ~= nil then
				multiple = true
			end
			item = found
		end

		local len = math.min(j, self.range - 1)
		Drawf.dashLine(
			if found == nil then Pal.remove else Pal.placing,
			Tmp.p1.x * tilesize,
			Tmp.p1.y * tilesize,
			(Tmp.p1.x + Geometry.d4x(rotation) * len) * tilesize,
			(Tmp.p1.y + Geometry.d4y(rotation) * len) * tilesize
		)
	end

	if item ~= nil then
		local width = self:drawPlaceText(
			Core.bundle:formatFloat("bar.drillspeed", f32(f32(60 / self:getDrillTime(item)) * count), 2),
			x,
			y,
			valid
		)
		if not multiple then
			local dx = x * tilesize + self.offset - width / 2 - 4
			local dy = y * tilesize + self.offset + self.size * tilesize / 2 + 5
			local s = Vars.iconSmall / 4
			Draw.mixcol(Color.darkGray, 1)
			Draw.rect(item.fullIcon, dx, dy - 1, s, s)
			Draw.reset()
			Draw.rect(item.fullIcon, dx, dy, s, s)
		end
	elseif invalidItem ~= nil then
		self:drawPlaceText(Core.bundle:get("bar.drilltierreq"), x, y, false)
	end
end

-- Upstream's Tmp.p1.
local tmpPoint = Point2.new()

function BeamDrill.canPlaceOn(self: BeamDrill, tile: any, _team: any, rotation: number): boolean
	for i = 0, self.size - 1 do
		self:nearbySide(tile.x, tile.y, rotation, i, tmpPoint)
		for j = 0, self.range - 1 do
			local other = (Vars.world :: any):tile(
				tmpPoint.x + Geometry.d4x(rotation) * j,
				tmpPoint.y + Geometry.d4y(rotation) * j
			)
			if other ~= nil and other:solid() then
				if canDrill(self, other:wallDrop()) then
					return true
				end
				break
			end
		end
	end

	return false
end

function BeamDrill.getDrillTime(self: BeamDrill, item: any): number
	return f32(self.drillTime / self.drillMultipliers:get(item, 1))
end

-- Java's BeamDrill.BeamDrillBuild. Its field warmup shares its name with a method, so it is warmupField. facing holds
-- a tile or nil per tile of the drill's side, from 1.
local BeamDrillBuild: any = setmetatable({}, Building)
BeamDrillBuild.__index = BeamDrillBuild
BeamDrill.BeamDrillBuild = BeamDrillBuild
BeamDrill.buildClass = BeamDrillBuild

function BeamDrillBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.facing = table.create(block.size)
	self.lasers = table.create(block.size)
	self.lastItem = nil

	self.time = 0
	self.warmupField = 0
	self.boostWarmup = 0
	self.lastDrillSpeed = 0
	self.facingAmount = 0
end

function BeamDrillBuild.drawSelect(self: any)
	self:drawItemSelection(self.lastItem)
end

function BeamDrillBuild.updateTile(self: any)
	local block = self.block
	Building.updateTile(self)

	if self.lasers[1] == nil then
		self:updateLasers()
	end

	self.warmupField = Mathf.approachDelta(self.warmupField, Mathf.num(self.efficiency > 0), f32(1 / 60))

	self:updateFacing()

	local multiplier = Mathf.lerp(1, block.optionalBoostIntensity, self.optionalEfficiency)
	local drillTime = block:getDrillTime(self.lastItem)
	self.boostWarmup = Mathf.lerpDelta(self.boostWarmup, self.optionalEfficiency, f32(0.1))
	self.lastDrillSpeed =
		f32(f32(f32(f32(self.facingAmount * multiplier) * self.timeScale) / drillTime) * self.efficiency)

	self.time = f32(self.time + f32(self:edelta() * multiplier))

	if self.time >= drillTime then
		for i = 1, block.size do
			local tile = self.facing[i]
			local drop = if tile == nil then nil else tile:wallDrop()
			if self.items:total() < block.itemCapacity and drop ~= nil then
				self.items:add(drop, 1)
				self:produced(drop)
			end
		end
		self.time = math.fmod(self.time, drillTime)
	end

	if self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		self:dump()
	end
end

function BeamDrillBuild.shouldConsume(self: any): boolean
	return self.items:total() < self.block.itemCapacity and self.facingAmount > 0 and self.enabled
end

function BeamDrillBuild.draw(self: any)
	local block = self.block
	local tilesize = Vars.tilesize
	local now = f32(Time.time)
	Draw.rect(block.region, self.x, self.y)
	Draw.rect(block.topRegion, self.x, self.y, self:rotdeg())

	if self:isPayload() then
		return
	end

	local dir = Geometry.d4(self.rotation)
	local ddx, ddy = Geometry.d4x(self.rotation + 1), Geometry.d4y(self.rotation + 1)
	local warmup, boostWarmup = self.warmupField, self.boostWarmup

	for i = 0, block.size - 1 do
		local face = self.facing[i + 1]
		if face ~= nil then
			local drop = face:wallDrop()

			if drop == nil then
				continue
			end
			local p = self.lasers[i + 1]
			local lx = face:worldx() - (dir.x / 2) * tilesize
			local ly = face:worldy() - (dir.y / 2) * tilesize

			local at = f32(now + i * 5)
			local width = f32(
				f32(
					block.laserWidth
						+ Mathf.absin(f32(at + Num.imod(self.id, 9) * 9), block.glowScl, block.pulseIntensity)
				) * warmup
			)

			Draw.z(Layer.power - 1)
			Draw.mixcol(
				block.glowColor,
				Mathf.absin(f32(at + Num.int32(self.id * 9)), block.glowScl, block.glowIntensity)
			)
			if math.abs(p.x - face.x) + math.abs(p.y - face.y) == 0 then
				Draw.scl(width)

				if boostWarmup < f32(0.99) then
					Draw.alpha(f32(1 - boostWarmup))
					Draw.rect(block.laserCenter, lx, ly)
				end

				if boostWarmup > f32(0.01) then
					Draw.alpha(boostWarmup)
					Draw.rect(block.laserCenterBoost, lx, ly)
				end

				Draw.scl()
			else
				local lsx, lsy = (p.x - dir.x / 2) * tilesize, (p.y - dir.y / 2) * tilesize

				if boostWarmup < f32(0.99) then
					Draw.alpha(f32(1 - boostWarmup))
					Drawf.laser(block.laser, block.laserEnd, lsx, lsy, lx, ly, width)
				end

				if boostWarmup > f32(0.001) then
					Draw.alpha(boostWarmup)
					Drawf.laser(block.laserBoost, block.laserEndBoost, lsx, lsy, lx, ly, width)
				end
			end
			Draw.color()
			Draw.mixcol()

			if Lod.l2 then
				Draw.z(Layer.effect)
				Lines.stroke(warmup)
				local rand = block.rand
				rand:setState(0, i, if self.id < 0 then 0xffffffff else 0, bit32.band(self.id, 0xffffffff))
				local col = drop.color
				local spark = Tmp.c3:set(block.sparkColor):lerp(block.boostHeatColor, boostWarmup)
				for _ = 0, block.sparks - 1 do
					local fin = math.fmod(
						f32(f32(now / block.sparkLife) + rand:random(f32(block.sparkRecurrence + 1))),
						block.sparkRecurrence
					)
					local off = rand:range(2)
					Tmp.v1
						:set(f32(block.sparkRange * fin), 0)
						:rotate(f32(self:rotdeg() + rand:range(block.sparkSpread)))

					local result = Tmp.c1:set(spark):lerp(col, fin)
					Draw.color(result.r, result.g, result.b, f32(result.a * Lod.alpha2))
					local px, py = Tmp.v1.x, Tmp.v1.y
					if fin <= 1 then
						Lines.lineAngle(
							lx + px + off * ddx,
							ly + py + off * ddy,
							Angles.angle(px, py),
							Mathf.slope(fin) * block.sparkSize
						)
					end
				end
				Draw.reset()
			end
		end
	end

	if block.glowRegion:found() then
		Draw.z(Layer.blockAdditive)
		Draw.blend(Blending.additive)
		local pulse = f32(f32(1 - block.heatPulse) + Mathf.absin(block.heatPulseScl, block.heatPulse))
		Draw.color(
			Tmp.c1:set(block.heatColor):lerp(block.boostHeatColor, boostWarmup),
			f32(warmup * f32(block.heatColor.a * pulse))
		)
		Draw.rect(block.glowRegion, self.x, self.y, self:rotdeg())
		Draw.blend()
		Draw.color()
	end

	Draw.blend()
	Draw.reset()
end

function BeamDrillBuild.onProximityUpdate(self: any)
	--when rotated.
	self:updateLasers()
	self:updateFacing()
end

function BeamDrillBuild.updateLasers(self: any)
	for i = 1, self.block.size do
		if self.lasers[i] == nil then
			self.lasers[i] = Point2.new()
		end
		self.block:nearbySide(self:tileX(), self:tileY(), self.rotation, i - 1, self.lasers[i])
	end
end

function BeamDrillBuild.updateFacing(self: any)
	local block = self.block
	self.lastItem = nil
	local multiple = false
	local dx, dy = Geometry.d4x(self.rotation), Geometry.d4y(self.rotation)
	self.facingAmount = 0

	--update facing tiles
	for p = 1, block.size do
		local l = self.lasers[p]
		local dest = nil
		for i = 0, block.range - 1 do
			local rx, ry = l.x + dx * i, l.y + dy * i
			local other = (Vars.world :: any):tile(rx, ry)
			if other ~= nil then
				if other:solid() then
					local drop = other:wallDrop()
					if canDrill(block, drop) then
						self.facingAmount += 1
						if self.lastItem ~= drop and self.lastItem ~= nil then
							multiple = true
						end
						self.lastItem = drop
						dest = other
					end
					break
				end
			end
		end

		self.facing[p] = dest
	end

	--when multiple items are present, count that as no item
	if multiple then
		self.lastItem = nil
	end
end

function BeamDrillBuild.version(_self: any): number
	return 1
end

function BeamDrillBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.time)
	write:f(self.warmupField)
end

function BeamDrillBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.time = read:f()
		self.warmupField = read:f()
	end
end

-- Whether x is a BeamDrill: its class, or a superclass of its class, is BeamDrill.
function BeamDrill.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BeamDrill then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BeamDrill
