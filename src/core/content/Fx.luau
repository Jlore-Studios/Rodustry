--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Fx.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the effects' values are data; the renderers are functions by name.

-- The base game's visual effects. Upstream's static initializer constructs each, with its renderer; here ContentData
-- builds them from the content dump (./data/effect.luau) when this module loads, and sets these fields, upstream's
-- names (Fx.none). The renderers, the lambdas that draw them, are Fx.renderers' functions, under the same names: Fx.load
-- gives each effect its own.
--
-- The translation:
--   - rand and v, the generator and the vector the renderers share, are fields, as Java's statics are: effects outside
--     Fx use them too.
--   - Java's data tests: `instanceof Position` is having getX, `instanceof Unit` is having UnitComp, and a Vec2[] is a
--     Luau array.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": unitCapKill and unitEnvKill (their icons are
-- the icon font's glyphs, Icon) and fireRemove (FireComp's regions).
local Angles = require("../arc/math/Angles")
local Color = require("../arc/graphics/Color")
local ContentData = require("./ContentData")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("../graphics/Drawf")
local EntityProcess = require("../entities/EntityProcess")
local Fill = require("../arc/graphics/g2d/Fill")
local Interp = require("../arc/math/Interp")
local Layer = require("../graphics/Layer")
local LegDestroyData = require("../entities/LegDestroyData")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Rand = require("../arc/math/Rand")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Structs = require("../arc/util/Structs")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local Tmp = require("../arc/util/Tmp")
local Trail = require("../graphics/Trail")
local Vec2 = require("../arc/math/geom/Vec2")

local Fx: { [string]: any } = {}

local f32 = Num.f32

local rand = Rand.new()
local v = Vec2.new()
Fx.rand = rand
Fx.v = v

local tilesize = 8

local function notPorted(what: string): never
	error(`Fx: not yet ported ({what})`, 3)
end

-- mindustry.gen.Icon's region of this name.
local function icon(_name: string): any
	return notPorted("Icon")
end

-- The classes the renderers test their data against. They use Fx themselves, so they load when a renderer first needs
-- one (CLAUDE.md, rule 3).
local loadedClasses: any

local function classes(): any
	if loadedClasses == nil then
		loadedClasses = {
			Block = (require :: any)("../world/Block"),
			UnitType = (require :: any)("../type/UnitType"),
			Vars = (require :: any)("../Vars"),
			ForceProjector = (require :: any)("../world/blocks/defense/ForceProjector"),
			ForceFieldAbility = (require :: any)("../entities/abilities/ForceFieldAbility"),
			ShieldArcAbility = (require :: any)("../entities/abilities/ShieldArcAbility"),
			Liquids = (require :: any)("./Liquids"),
			Item = (require :: any)("../type/Item"),
			UnitAssembler = (require :: any)("../world/blocks/units/UnitAssembler"),
		}
	end
	return loadedClasses
end

local function isPosition(x: any): boolean
	return type(x) == "table" and x.getX ~= nil
end

local renderers: { [string]: (any) -> () } = {}
Fx.renderers = renderers

function renderers.none(_e: any) end

function renderers.blockCrash(e: any)
	local block = e.data
	if not (classes().Block.instanceOf(block)) then
		return
	end
	Draw.alpha(e:fin() + 0.5)
	local offset = Mathf.lerp(0, 180, e:fout())
	Draw.color(0, 0, 0, 0.44)
	Draw.rect(block.fullIcon, e.x - offset * 4, e.y, block.size * 8, block.size * 8)
	Draw.color(Color.white)
	Draw.rect(block.fullIcon, e.x + offset, e.y + offset * 5, block.size * 8, block.size * 8)
end

function renderers.trailFade(e: any)
	local trail = e.data
	if not (Trail.instanceOf(trail)) then
		return
	end
	-- lifetime is how many frames it takes to fade out the trail
	e.lifetime = trail.length * 1.4
	if not classes().Vars.state:isPaused() then
		trail:shorten()
	end
	trail:drawCap(e.color, e.rotation)
	trail:draw(e.color, e.rotation)
end

function renderers.unitSpawn(e: any)
	local unit = e.data
	if not (classes().UnitType.instanceOf(unit)) then
		return
	end
	local region = unit.fullIcon
	local scl = (1 + e:fout() * 2) * region:scl()
	Draw.alpha(e:fout())
	Draw.mixcol(Color.white, e:fin())
	Draw.rect(region, e.x, e.y, 180)
	Draw.reset()
	Draw.alpha(e:fin())
	Draw.rect(region, e.x, e.y, region.width * scl, region.height * scl, e.rotation - 90)
end

function renderers.unitCapKill(e: any)
	Draw.color(Color.scarlet)
	Draw.alpha(e:foutInterp(Interp.pow4Out))
	local size = 10 + e:foutInterp(Interp.pow10In) * 25
	Draw.rect(icon("warning"), e.x, e.y, size, size)
end

function renderers.unitEnvKill(e: any)
	Draw.color(Color.scarlet)
	Draw.alpha(e:foutInterp(Interp.pow4Out))
	local size = 10 + e:foutInterp(Interp.pow10In) * 25
	Draw.rect(icon("cancel"), e.x, e.y, size, size)
end

function renderers.unitControl(e: any)
	local selected = e.data
	if not (EntityProcess.is(selected, "UnitComp")) then
		return
	end
	local block = EntityProcess.is(selected, "BlockUnitComp")
	Draw.mixcol(Pal.accent, 1)
	Draw.alpha(e:fout())
	Draw.rect(
		if block then selected:tile().block.fullIcon else selected.type.fullIcon,
		selected.x,
		selected.y,
		if block then 0 else selected.rotation - 90
	)
	Draw.alpha(1)
	Lines.stroke(e:fslope())
	Lines.square(selected.x, selected.y, e:fout() * selected.hitSize * 2, 45)
	Lines.stroke(e:fslope() * 2)
	Lines.square(selected.x, selected.y, e:fout() * selected.hitSize * 3, 45)
	Draw.reset()
end

function renderers.unitDespawn(e: any)
	local selected = e.data
	if not (EntityProcess.is(selected, "UnitComp")) or selected.type == nil then
		return
	end
	local scl = e:foutInterp(Interp.pow2Out)
	local p = Draw.sclField
	Draw.sclField *= scl
	Draw.mixcol(Pal.accent, 1)
	Draw.rect(selected.type.fullIcon, selected.x, selected.y, selected.rotation - 90)
	Draw.reset()
	Draw.sclField = p
end

function renderers.unitSpirit(e: any)
	local to = e.data
	if not (isPosition(to)) then
		return
	end
	Draw.color(Pal.accent)
	Tmp.v1:set(e.x, e.y):interpolate(Tmp.v2:set(to), e:fin(), Interp.pow2In)
	local x = Tmp.v1.x
	local y = Tmp.v1.y
	local size = 2.5 * e:fin()
	Fill.square(x, y, 1.5 * size, 45)
	Tmp.v1:set(e.x, e.y):interpolate(Tmp.v2:set(to), e:fin(), Interp.pow5In)
	x = Tmp.v1.x
	y = Tmp.v1.y
	Fill.square(x, y, size, 45)
end

function renderers.itemTransfer(e: any)
	local to = e.data
	if not (isPosition(to)) then
		return
	end
	Tmp.v1
		:set(e.x, e.y)
		:interpolate(Tmp.v2:set(to), e:fin(), Interp.pow3)
		:add(Tmp.v2:sub(e.x, e.y):nor():rotate90(1):scl(Mathf.randomSeedRange(e.id, 1) * e:fslope() * 10))
	local x = Tmp.v1.x
	local y = Tmp.v1.y
	local size = 1
	Draw.color(Pal.accent)
	Fill.circle(x, y, e:fslope() * 3 * size)
	Draw.color(e.color)
	Fill.circle(x, y, e:fslope() * 1.5 * size)
end

function renderers.pointBeam(e: any)
	local pos = e.data
	if not (isPosition(pos)) then
		return
	end
	Draw.color(e.color, e:fout())
	Lines.stroke(1.5)
	Lines.line(e.x, e.y, pos:getX(), pos:getY())
	Drawf.light(e.x, e.y, pos:getX(), pos:getY(), 20, e.color, 0.6 * e:fout())
end

function renderers.pointHit(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(e:fout() + 0.2)
	Lines.circle(e.x, e.y, e:fin() * 6)
end

function renderers.hitScepterSecondary(e: any)
	rand:setSeed(e.id)
	for _, i in Mathf.signs do
		Draw.color(Pal.bulletYellow, Pal.bulletYellowBack, e:fout() * 1.2)
		Drawf.tri(e.x, e.y, e:fout() * 0.2 + 2, 5 + 30 * e:fout(), e.rotation + 155 * i)
	end
	local s = 0
	while s < rand:randomInt(1, 5) do
		local stroke = rand:random(0.5 * e:fin(), e:fin())
		local angle = rand:random(e.rotation - 20, e.rotation + 20)
		Tmp.v1:trns(angle, rand:random(2, 40) * e:fin())
		Draw.alpha(e:fout() * rand:random(0.4, 2))
		Draw.color(Pal.surge, Color.white, e:fin() * 0.8)
		Lines.stroke(stroke * 1.5 * e:fin() + 0.2)
		Lines.lineAngle(e.x + Tmp.v1.x, e.y + Tmp.v1.y, angle, rand:random(3, 9) + 1.5 * e:fin())
		s += 1
	end
end

function renderers.lightning(e: any)
	if not (Seq.instanceOf(e.data)) then
		return
	end
	local lines = e:getData()
	Lines.stroke(3 * e:fout())
	Draw.color(e.color, Color.white, e:fin())
	for i = 0, lines.size - 2 do
		local cur = lines:get(i)
		local nextValue = lines:get(i + 1)
		Lines.line(cur.x, cur.y, nextValue.x, nextValue.y, false)
	end
	for _, p in lines do
		Fill.circle(p.x, p.y, Lines.getStroke() / 2)
	end
end

function renderers.coreBuildShockwave(e: any)
	e.lifetime = e.rotation
	Draw.color(Pal.command)
	Lines.stroke(e:foutInterp(Interp.pow5Out) * 4)
	Lines.circle(e.x, e.y, e:fin() * e.rotation * 2)
end

function renderers.coreBuildBlock(e: any)
	local block = e.data
	if not (classes().Block.instanceOf(block)) then
		return
	end
	Draw.mixcol(Pal.accent, 1)
	Draw.alpha(e:fout())
	Draw.rect(block.fullIcon, e.x, e.y)
end

function renderers.pointShockwave(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, e:finpow() * e.rotation)
	Angles.randLenVectors(e.id + 1, 8, 1 + 23 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
end

function renderers.moveCommand(e: any)
	Draw.color(Pal.command)
	Lines.stroke(e:fout() * 5)
	Lines.circle(e.x, e.y, 6 + e:fin() * 2)
end

function renderers.attackCommand(e: any)
	Draw.color(Pal.remove)
	Lines.stroke(e:fout() * 5)
	Lines.poly(e.x, e.y, 4, 7 + e:fin() * 2)
end

function renderers.commandSend(e: any)
	Draw.color(Pal.command)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * e.rotation)
end

function renderers.upgradeCore(e: any)
	local block = e.data
	if not (classes().Block.instanceOf(block)) then
		return
	end
	Draw.mixcol(Tmp.c1:set(Color.white):lerp(Pal.accent, e:fin()), 1)
	Draw.alpha(e:fout())
	Draw.rect(block.fullIcon, e.x, e.y)
end

function renderers.upgradeCoreBloom(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(4 * e:fout())
	Lines.square(e.x, e.y, tilesize / 2 * e.rotation + 2)
end

function renderers.placeBlock(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(3 - e:fin() * 2)
	Lines.square(e.x, e.y, tilesize / 2 * e.rotation + e:fin() * 3)
end

function renderers.coreLaunchConstruct(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(4 - e:fin() * 3)
	Lines.square(e.x, e.y, tilesize / 2 * e.rotation * 1.2 + e:fin() * 5)
	Angles.randLenVectors(
		e.id,
		5 + Num.toInt(e.rotation * 5),
		e.rotation * 3 + (tilesize * e.rotation) * e:finpow() * 1.5,
		function(x: number, y: number)
			Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * (4 + e.rotation))
		end
	)
end

function renderers.tapBlock(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(3 - e:fin() * 2)
	Lines.circle(e.x, e.y, 4 + (tilesize / 1.5 * e.rotation) * e:fin())
end

function renderers.breakBlock(e: any)
	Draw.color(Pal.remove)
	Lines.stroke(3 - e:fin() * 2)
	Lines.square(e.x, e.y, tilesize / 2 * e.rotation + e:fin() * 3)
	Angles.randLenVectors(
		e.id,
		3 + Num.toInt(e.rotation * 3),
		e.rotation * 2 + (tilesize * e.rotation) * e:finpow(),
		function(x: number, y: number)
			Fill.square(e.x + x, e.y + y, 1 + e:fout() * (3 + e.rotation))
		end
	)
end

function renderers.payloadDeposit(e: any)
	local data = e.data
	if not (getmetatable(data) == classes().UnitAssembler.YeetData) then
		return
	end
	Tmp.v1:set(e.x, e.y):lerp(data.target, e:finpow())
	local x = Tmp.v1.x
	local y = Tmp.v1.y
	Draw.scl(e:foutInterp(Interp.pow3Out) * 1.05)
	if classes().Block.instanceOf(data.item) then
		local block = data.item
		Drawf.squareShadow(x, y, block.size * tilesize * 1.85, 1)
	elseif classes().UnitType.instanceOf(data.item) then
		local unit = data.item
		classes().UnitType.drawUnitSoftShadow(unit, e.x, e.y, e.rotation, 1)
	end
	Draw.mixcol(Pal.accent, e:fin())
	Draw.rect(data.item.fullIcon, x, y, if classes().Block.instanceOf(data.item) then 0 else e.rotation - 90)
end

function renderers.select(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(e:fout() * 3)
	Lines.circle(e.x, e.y, 3 + e:fin() * 14)
end

function renderers.smoke(e: any)
	Draw.color(Color.gray, Pal.darkishGray, e:fin())
	Fill.circle(e.x, e.y, (7 - e:fin() * 7) / 2)
end

function renderers.fallSmoke(e: any)
	Draw.color(Color.gray, Color.darkGray, e.rotation)
	Fill.circle(e.x, e.y, e:fout() * 3.5)
end

function renderers.unitWreck(e: any)
	local reg = e.data
	if not (TextureRegion.instanceOf(reg)) then
		return
	end
	Draw.mixcol(Pal.rubble, 1)
	local vel = e:finInterp(Interp.pow5Out) * 2 * Mathf.randomSeed(e.id, 1)
	local totalRot = Mathf.randomSeed(e.id + 1, 10)
	Tmp.v1:trns(Mathf.randomSeed(e.id + 2, 360), vel)
	Draw.z(Mathf.lerp(Layer.flyingUnitLow, Layer.debris, e:fin()))
	Draw.alpha(e:foutInterp(Interp.pow5Out))
	Draw.rect(reg, e.x + Tmp.v1.x, e.y + Tmp.v1.y, e.rotation - 90 + totalRot * e:finInterp(Interp.pow5Out))
end

function renderers.rocketSmoke(e: any)
	Draw.color(Color.gray)
	Draw.alpha(Mathf.clamp(e:fout() * 1.6 - Interp.pow3In(e.rotation) * 1.2))
	Fill.circle(e.x, e.y, (1 + 6 * e.rotation) - e:fin() * 2)
end

function renderers.rocketSmokeLarge(e: any)
	Draw.color(Color.gray)
	Draw.alpha(Mathf.clamp(e:fout() * 1.6 - Interp.pow3In(e.rotation) * 1.2))
	Fill.circle(e.x, e.y, (1 + 6 * e.rotation * 1.3) - e:fin() * 2)
end

function renderers.magmasmoke(e: any)
	Draw.color(Color.gray)
	Fill.circle(e.x, e.y, e:fslope() * 6)
end

function renderers.spawn(e: any)
	Lines.stroke(2 * e:fout())
	Draw.color(Pal.accent)
	Lines.poly(e.x, e.y, 4, 5 + e:fin() * 12)
end

function renderers.unitAssemble(e: any)
	local typeOf = e.data
	if not (classes().UnitType.instanceOf(typeOf)) then
		return
	end
	Draw.alpha(e:fout())
	Draw.mixcol(Pal.accent, e:fout())
	Draw.rect(typeOf.fullIcon, e.x, e.y, e.rotation)
end

function renderers.padlaunch(e: any)
	Lines.stroke(4 * e:fout())
	Draw.color(Pal.accent)
	Lines.poly(e.x, e.y, 4, 5 + e:fin() * 60)
end

function renderers.breakProp(e: any)
	local scl = Num.max(e.rotation, 1)
	Draw.color(Tmp.c1:set(e.color):mul(1.1))
	Angles.randLenVectors(e.id, 6, 19 * e:finpow() * scl, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3.5 * scl + 0.3)
	end)
end

function renderers.unitDrop(e: any)
	Draw.color(Pal.lightishGray)
	Angles.randLenVectors(e.id, 9, 3 + 20 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.4)
	end)
end

function renderers.unitLand(e: any)
	Draw.color(Tmp.c1:set(e.color):mul(1.1))
	-- TODO doesn't respect rotation / size
	Angles.randLenVectors(e.id, 6, 17 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.3)
	end)
end

function renderers.unitDust(e: any)
	Draw.color(Tmp.c1:set(e.color):mul(1.3))
	Angles.randLenVectors(e.id, 3, 8 * e:finpow(), e.rotation, 30, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3 + 0.3)
	end)
end

function renderers.unitLandSmall(e: any)
	Draw.color(Tmp.c1:set(e.color):mul(1.1))
	Angles.randLenVectors(e.id, Num.toInt(6 * e.rotation), 12 * e:finpow() * e.rotation, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3 + 0.1)
	end)
end

function renderers.unitPickup(e: any)
	Draw.color(Pal.lightishGray)
	Lines.stroke(e:fin() * 2)
	Lines.poly(e.x, e.y, 4, 13 * e:fout())
end

function renderers.crawlDust(e: any)
	Draw.color(Tmp.c1:set(e.color):mul(1.6))
	Angles.randLenVectors(e.id, 2, 10 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fslope() * 4 + 0.3)
	end)
end

function renderers.landShock(e: any)
	Draw.color(Pal.lancerLaser)
	Lines.stroke(e:fout() * 3)
	Lines.poly(e.x, e.y, 12, 20 * e:fout())
end

function renderers.pickup(e: any)
	Draw.color(Pal.lightishGray)
	Lines.stroke(e:fout() * 2)
	Lines.spikes(e.x, e.y, 1 + e:fin() * 6, e:fout() * 4, 6)
end

function renderers.sparkExplosion(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 3)
	local circleRad = 6 + e:finpow() * e.rotation
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 15 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Lines.lineAngle(
			e.x,
			e.y,
			angle,
			e:foutpow() * e.rotation * 0.8 * rand:random(1, 0.6) + 2,
			e:finpow() * e.rotation * 1.2 * lenRand + 6
		)
	end
end

function renderers.titanExplosion(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 3)
	local circleRad = 6 + e:finpow() * 60
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 15 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Lines.lineAngle(e.x, e.y, angle, e:foutpow() * 50 * rand:random(1, 0.6) + 2, e:finpow() * 70 * lenRand + 6)
	end
end

function renderers.titanExplosionLarge(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 3)
	local circleRad = 6 + e:finpow() * 110
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 20 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Lines.lineAngle(e.x, e.y, angle, e:foutpow() * 50 * rand:random(1, 0.6) + 2, e:finpow() * 100 * lenRand + 6)
	end
end

function renderers.titanExplosionSmall(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 3)
	local circleRad = 6 + e:finpow() * 45
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 11 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Lines.lineAngle(e.x, e.y, angle, e:foutpow() * 50 * rand:random(1, 0.6) + 2, e:finpow() * 50 * lenRand + 6)
	end
end

function renderers.titanExplosionFrag(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 2)
	local circleRad = 6 + e:finpow() * 20
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 7 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Tmp.v1:trns(angle, circleRad)
		for _, s in Mathf.signs do
			Drawf.tri(
				e.x + Tmp.v1.x,
				e.y + Tmp.v1.y,
				e:foutpow() * 15,
				e:fout() * 20 * lenRand + 6,
				angle + 90 + s * 90
			)
		end
	end
end

function renderers.titanSmoke(b: any)
	local intensity = 3
	Draw.color(b.color, 0.7)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.5, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.9 * intensity),
				22 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, b.color, 0.5)
				end
			)
		end)
	end
end

function renderers.titanSmokeLarge(b: any)
	local intensity = 4
	Draw.color(b.color, 0.65)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.5, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.9 * intensity),
				26 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, b.color, 0.5)
				end
			)
		end)
	end
end

function renderers.titanSmokeSmall(b: any)
	local intensity = 2.5
	Draw.color(b.color, 0.7)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.5, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.9 * intensity),
				18 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, b.color, 0.5)
				end
			)
		end)
	end
end

function renderers.coreExplosion(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 4)
	local circleRad = 6 + e:finpow() * 120
	Lines.circle(e.x, e.y, circleRad)
	Lines.stroke(e:fout() * 2.5)
	rand:setSeed(e.id)
	for _ = 0, 29 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Lines.lineAngle(e.x, e.y, angle, e:foutpow() * 50 * rand:random(1, 0.6) + 2, e:finpow() * 100 * lenRand + 6)
	end
	Lines.stroke(e:fout() * 2)
	for _ = 0, 29 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		local speed = rand:random(1, 0.6)
		local fin = e:finpow() / rand:random(0.3, 1)
		local fout = 1 - fin
		if fin < 1 then
			Lines.stroke(fout * 2)
			Lines.lineAngle(e.x, e.y, angle, Interp.pow3Out(fin) * 80 * speed + 2, fin * 100 * lenRand + 6)
		end
	end
end

function renderers.smokeAoeCloud(e: any)
	Draw.color(e.color, 0.65)
	Angles.randLenVectors(e.id, 80, 90, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 6 * Mathf.clamp(e:fin() / 0.1) * Mathf.clamp(e:fout() / 0.1))
	end)
end

function renderers.missileTrailSmoke(b: any)
	local intensity = 2
	Draw.color(b.color, 0.7)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.5, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.9 * intensity),
				13 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, b.color, 0.5)
				end
			)
		end)
	end
end

function renderers.missileTrailSmokeSmall(b: any)
	local intensity = 1.3
	Draw.color(b.color, 0.7)
	for i = 0, 2 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.5, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.9 * intensity),
				13 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, b.color, 0.5)
				end
			)
		end)
	end
end

function renderers.neoplasmSplat(b: any)
	local intensity = 3
	Draw.color(Pal.neoplasm1)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.5, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(5 * intensity),
				22 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 1.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, b.color, 0.5)
				end
			)
		end)
	end
end

function renderers.scatheExplosion(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 5)
	local circleRad = 6 + e:finpow() * 60
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 15 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Tmp.v1:trns(angle, circleRad)
		for _, s in Mathf.signs do
			Drawf.tri(
				e.x + Tmp.v1.x,
				e.y + Tmp.v1.y,
				e:foutpow() * 40,
				e:fout() * 30 * lenRand + 6,
				angle + 90 + s * 90
			)
		end
	end
end

function renderers.scatheExplosionSmall(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 4)
	local circleRad = 6 + e:finpow() * 40
	Lines.circle(e.x, e.y, circleRad)
	rand:setSeed(e.id)
	for _ = 0, 15 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1)
		Tmp.v1:trns(angle, circleRad)
		for _, s in Mathf.signs do
			Drawf.tri(
				e.x + Tmp.v1.x,
				e.y + Tmp.v1.y,
				e:foutpow() * 30,
				e:fout() * 25 * lenRand + 6,
				angle + 90 + s * 90
			)
		end
	end
end

function renderers.scatheLight(e: any)
	local circleRad = 6 + e:finpow() * 60
	Draw.color(e.color, e:foutpow())
	Fill.circle(e.x, e.y, circleRad)
end

function renderers.scatheLightSmall(e: any)
	local circleRad = 6 + e:finpow() * 40
	Draw.color(e.color, e:foutpow())
	Fill.circle(e.x, e.y, circleRad)
end

function renderers.titanLightSmall(e: any)
	local circleRad = 6 + e:finpow() * 20
	Draw.color(e.color, e:foutpow())
	Fill.circle(e.x, e.y, circleRad)
end

function renderers.scatheSlash(e: any)
	Draw.color(e.color)
	for _, s in Mathf.signs do
		Drawf.tri(e.x, e.y, e:fout() * 25, e:foutpow() * 66 + 6, e.rotation + s * 90)
	end
end

function renderers.dynamicSpikes(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 2)
	local circleRad = 4 + e:finpow() * e.rotation
	Lines.circle(e.x, e.y, circleRad)
	for i = 0, 3 do
		Drawf.tri(e.x, e.y, 6, e.rotation * 1.5 * e:fout(), i * 90)
	end
	Draw.color()
	for i = 0, 3 do
		Drawf.tri(e.x, e.y, 3, e.rotation * 1.45 / 3 * e:fout(), i * 90)
	end
	Drawf.light(e.x, e.y, circleRad * 1.6, Pal.heal, e:fout())
end

function renderers.greenBomb(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fout() * 2)
	local circleRad = 4 + e:finpow() * 65
	Lines.circle(e.x, e.y, circleRad)
	Draw.color(Pal.heal)
	for i = 0, 3 do
		Drawf.tri(e.x, e.y, 6, 100 * e:fout(), i * 90)
	end
	Draw.color()
	for i = 0, 3 do
		Drawf.tri(e.x, e.y, 3, 35 * e:fout(), i * 90)
	end
	Drawf.light(e.x, e.y, circleRad * 1.6, Pal.heal, e:fout())
end

function renderers.greenLaserCharge(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fin() * 2)
	Lines.circle(e.x, e.y, 4 + e:fout() * 100)
	Fill.circle(e.x, e.y, e:fin() * 20)
	Angles.randLenVectors(e.id, 20, 40 * e:fout(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fin() * 5)
		Drawf.light(e.x + x, e.y + y, e:fin() * 15, Pal.heal, 0.7)
	end)
	Draw.color()
	Fill.circle(e.x, e.y, e:fin() * 10)
	Drawf.light(e.x, e.y, e:fin() * 20, Pal.heal, 0.7)
end

function renderers.greenLaserChargeSmall(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fin() * 2)
	Lines.circle(e.x, e.y, e:fout() * 50)
end

function renderers.greenCloud(e: any)
	Draw.color(Pal.heal)
	Angles.randLenVectorsParticle(e.id, e:fin(), 7, 9, function(x: number, y: number, _fin: number, fout: number)
		Fill.circle(e.x + x, e.y + y, 5 * fout)
	end)
end

function renderers.healWaveDynamic(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * e.rotation)
end

function renderers.healWave(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * 60)
end

function renderers.heal(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 2 + e:finpow() * 7)
end

function renderers.dynamicWave(e: any)
	Draw.color(e.color, 0.7)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * e.rotation)
end

function renderers.shieldWave(e: any)
	Draw.color(e.color, 0.7)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * 60)
end

function renderers.shieldApply(e: any)
	Draw.color(e.color, 0.7)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 2 + e:finpow() * 7)
end

function renderers.disperseTrail(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(0.6 + e:fout() * 1.7)
	rand:setSeed(e.id)
	for _ = 0, 1 do
		local rot = e.rotation + rand:range(15) + 180
		v:trns(rot, rand:random(e:fin() * 27))
		Lines.lineAngle(e.x + v.x, e.y + v.y, rot, e:fout() * rand:random(2, 7) + 1.5)
	end
end

function renderers.hitBulletSmall(e: any)
	Draw.color(Color.white, Pal.lightOrange, e:fin())
	e:scaled(7, function(s: any)
		Lines.stroke(0.5 + s:fout())
		Lines.circle(e.x, e.y, s:fin() * 5)
	end)
	Lines.stroke(0.5 + e:fout())
	Angles.randLenVectors(e.id, 5, e:fin() * 15, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 3 + 1)
	end)
	Drawf.light(e.x, e.y, 20, Pal.lightOrange, 0.6 * e:fout())
end

function renderers.hitBulletColor(e: any)
	Draw.color(Color.white, e.color, e:fin())
	e:scaled(7, function(s: any)
		Lines.stroke(0.5 + s:fout())
		Lines.circle(e.x, e.y, s:fin() * 5)
	end)
	Lines.stroke(0.5 + e:fout())
	Angles.randLenVectors(e.id, 5, e:fin() * 15, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 3 + 1)
	end)
	Drawf.light(e.x, e.y, 20, e.color, 0.6 * e:fout())
end

function renderers.hitSquaresColor(e: any)
	Draw.color(Color.white, e.color, e:fin())
	e:scaled(7, function(s: any)
		Lines.stroke(0.5 + s:fout())
		Lines.circle(e.x, e.y, s:fin() * 5)
	end)
	Lines.stroke(0.5 + e:fout())
	Angles.randLenVectors(e.id, 5, e:fin() * 17, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Fill.square(e.x + x, e.y + y, e:fout() * 3.2, ang)
	end)
	Drawf.light(e.x, e.y, 20, e.color, 0.6 * e:fout())
end

function renderers.squareWaveEffect(e: any)
	rand:setSeed(e.id)
	Draw.color(Color.white, e.color, rand:random(0.8, 1.5) * e:fin())
	Lines.stroke(rand:random(0.4, 0.8) + e:fout() * 2)
	local rot = rand:random(45, 180) * e:fin()
	local rotation = if rand:randomInt(0, 1) > 0.5 then rot else -rot
	Lines.square(e.x, e.y, e:fin() * rand:random(4, 11) + 4, e.rotation + rand:random(360) + rotation)
	Drawf.light(e.x, e.y, 23, e.color, e:fout() * 0.7)
end

function renderers.hitFuse(e: any)
	Draw.color(Color.white, Pal.surge, e:fin())
	e:scaled(7, function(s: any)
		Lines.stroke(0.5 + s:fout())
		Lines.circle(e.x, e.y, s:fin() * 7)
	end)
	Lines.stroke(0.5 + e:fout())
	Angles.randLenVectors(e.id, 6, e:fin() * 15, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 3 + 1)
	end)
end

function renderers.hitBulletBig(e: any)
	Draw.color(Color.white, Pal.lightOrange, e:fin())
	Lines.stroke(0.5 + e:fout() * 1.5)
	Angles.randLenVectors(e.id, 8, e:finpow() * 30, e.rotation, 50, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1.5)
	end)
end

function renderers.hitFlameSmall(e: any)
	Draw.color(Pal.lightFlame, Pal.darkFlame, e:fin())
	Lines.stroke(0.5 + e:fout())
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 15, e.rotation, 50, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 3 + 1)
	end)
end

function renderers.hitFlamePlasma(e: any)
	Draw.color(Color.white, Pal.heal, e:fin())
	Lines.stroke(0.5 + e:fout())
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 15, e.rotation, 50, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 3 + 1)
	end)
end

function renderers.hitLiquid(e: any)
	Draw.color(e.color)
	Angles.randLenVectors(e.id, 5, 1 + e:fin() * 15, e.rotation, 60, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 2)
	end)
end

function renderers.hitLaserBlast(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 1.5)
	Angles.randLenVectors(e.id, 8, e:finpow() * 17, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.hitEmpSpark(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fout() * 1.6)
	Angles.randLenVectors(e.id, 18, e:finpow() * 27, e.rotation, 360, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 6 + 1)
	end)
end

function renderers.hitLancer(e: any)
	Draw.color(Color.white)
	Lines.stroke(e:fout() * 1.5)
	Angles.randLenVectors(e.id, 8, e:finpow() * 17, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.hitLancerLow(e: any)
	Draw.color(Color.white)
	Lines.stroke(e:fout() * 1.5)
	Angles.randLenVectors(e.id, 4, e:finpow() * 17, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.hitBeam(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 2)
	Angles.randLenVectors(e.id, 6, e:finpow() * 18, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.hitFlameBeam(e: any)
	Draw.color(e.color)
	Angles.randLenVectors(e.id, 7, e:finpow() * 11, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 2 + 0.5)
	end)
end

function renderers.hitMeltdown(e: any)
	Draw.color(Pal.meltdownHit)
	Lines.stroke(e:fout() * 2)
	Angles.randLenVectors(e.id, 6, e:finpow() * 18, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.hitMeltHeal(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(e:fout() * 2)
	Angles.randLenVectors(e.id, 6, e:finpow() * 18, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.instBomb(e: any)
	Draw.color(Pal.bulletYellowBack)
	Lines.stroke(e:fout() * 4)
	Lines.circle(e.x, e.y, 4 + e:finpow() * 20)
	for i = 0, 3 do
		Drawf.tri(e.x, e.y, 6, 80 * e:fout(), i * 90 + 45)
	end
	Draw.color()
	for i = 0, 3 do
		Drawf.tri(e.x, e.y, 3, 30 * e:fout(), i * 90 + 45)
	end
	Drawf.light(e.x, e.y, 150, Pal.bulletYellowBack, 0.9 * e:fout())
end

function renderers.instTrail(e: any)
	for i = 0, 1 do
		Draw.color(if i == 0 then Pal.bulletYellowBack else Pal.bulletYellow)
		local m = if i == 0 then 1 else 0.5
		local rot = e.rotation + 180
		local w = 15 * e:fout() * m
		Drawf.tri(e.x, e.y, w, (30 + Mathf.randomSeedRange(e.id, 15)) * m, rot)
		Drawf.tri(e.x, e.y, w, 10 * m, rot + 180)
	end
	Drawf.light(e.x, e.y, 60, Pal.bulletYellowBack, 0.6 * e:fout())
end

function renderers.instShoot(e: any)
	e:scaled(10, function(b: any)
		Draw.color(Color.white, Pal.bulletYellowBack, b:fin())
		Lines.stroke(b:fout() * 3 + 0.2)
		Lines.circle(b.x, b.y, b:fin() * 50)
	end)
	Draw.color(Pal.bulletYellowBack)
	for _, i in Mathf.signs do
		Drawf.tri(e.x, e.y, 13 * e:fout(), 85, e.rotation + 90 * i)
		Drawf.tri(e.x, e.y, 13 * e:fout(), 50, e.rotation + 20 * i)
	end
	Drawf.light(e.x, e.y, 180, Pal.bulletYellowBack, 0.9 * e:fout())
end

function renderers.instHit(e: any)
	Draw.color(Pal.bulletYellowBack)
	for i = 0, 1 do
		Draw.color(if i == 0 then Pal.bulletYellowBack else Pal.bulletYellow)
		local m = if i == 0 then 1 else 0.5
		for j = 0, 4 do
			local rot = e.rotation + Mathf.randomSeedRange(e.id + j, 50)
			local w = 23 * e:fout() * m
			Drawf.tri(e.x, e.y, w, (80 + Mathf.randomSeedRange(e.id + j, 40)) * m, rot)
			Drawf.tri(e.x, e.y, w, 20 * m, rot + 180)
		end
	end
	e:scaled(10, function(c: any)
		Draw.color(Pal.bulletYellow)
		Lines.stroke(c:fout() * 2 + 0.2)
		Lines.circle(e.x, e.y, c:fin() * 30)
	end)
	e:scaled(12, function(c: any)
		Draw.color(Pal.bulletYellowBack)
		Angles.randLenVectors(e.id, 25, 5 + e:fin() * 80, e.rotation, 60, function(x: number, y: number)
			Fill.square(e.x + x, e.y + y, c:fout() * 3, 45)
		end)
	end)
end

function renderers.hitLaser(e: any)
	Draw.color(Color.white, Pal.heal, e:fin())
	Lines.stroke(0.5 + e:fout())
	Lines.circle(e.x, e.y, e:fin() * 5)
	Drawf.light(e.x, e.y, 23, Pal.heal, e:fout() * 0.7)
end

function renderers.hitLaserColor(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(0.5 + e:fout())
	Lines.circle(e.x, e.y, e:fin() * 5)
	Drawf.light(e.x, e.y, 23, e.color, e:fout() * 0.7)
end

function renderers.despawn(e: any)
	Draw.color(Pal.lighterOrange, Color.gray, e:fin())
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id, 7, e:fin() * 7, e.rotation, 40, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 2 + 1)
	end)
end

function renderers.airBubble(e: any)
	Angles.randLenVectors(e.id, 1, e:fin() * 12, function(x: number, y: number)
		Draw.rect(
			classes().Vars.renderer.bubbles[math.min(
				Num.toInt(#classes().Vars.renderer.bubbles * Mathf.curveMargin(e:fin(), 0.11, 0.06)),
				#classes().Vars.renderer.bubbles - 1
			) + 1],
			e.x + x,
			e.y + y
		)
	end)
end

function renderers.flakExplosion(e: any)
	Draw.color(Pal.bulletYellow)
	e:scaled(6, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 10)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 5, 2 + 23 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3 + 0.5)
	end)
	Draw.color(Pal.lighterOrange)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 4, 1 + 23 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
	Drawf.light(e.x, e.y, 50, Pal.lighterOrange, 0.8 * e:fout())
end

function renderers.plasticExplosion(e: any)
	Draw.color(Pal.plastaniumFront)
	e:scaled(7, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 24)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 7, 2 + 28 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.5)
	end)
	Draw.color(Pal.plastaniumBack)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 4, 1 + 25 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
	Drawf.light(e.x, e.y, 50, Pal.plastaniumBack, 0.8 * e:fout())
end

function renderers.plasticExplosionFlak(e: any)
	Draw.color(Pal.plastaniumFront)
	e:scaled(7, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 34)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 7, 2 + 30 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.5)
	end)
	Draw.color(Pal.plastaniumBack)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 4, 1 + 30 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
end

function renderers.blastExplosion(e: any)
	Draw.color(Pal.missileYellow)
	e:scaled(6, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 15)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 5, 2 + 23 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.5)
	end)
	Draw.color(Pal.missileYellowBack)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 4, 1 + 23 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
	Drawf.light(e.x, e.y, 45, Pal.missileYellowBack, 0.8 * e:fout())
end

function renderers.sapExplosion(e: any)
	Draw.color(Pal.sapBullet)
	e:scaled(6, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 80)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 9, 2 + 70 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.5)
	end)
	Draw.color(Pal.sapBulletBack)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 8, 1 + 60 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
	Drawf.light(e.x, e.y, 90, Pal.sapBulletBack, 0.8 * e:fout())
end

function renderers.massiveExplosion(e: any)
	Draw.color(Pal.missileYellow)
	e:scaled(7, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 4 + i:fin() * 30)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 8, 2 + 30 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.5)
	end)
	Draw.color(Pal.missileYellowBack)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 6, 1 + 29 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 4)
	end)
	Drawf.light(e.x, e.y, 50, Pal.missileYellowBack, 0.8 * e:fout())
end

function renderers.artilleryTrail(e: any)
	Draw.color(e.color)
	Fill.circle(e.x, e.y, e.rotation * e:fout())
end

function renderers.incendTrail(e: any)
	Draw.color(Pal.lightOrange)
	Fill.circle(e.x, e.y, e.rotation * e:fout())
end

function renderers.missileTrail(e: any)
	Draw.color(e.color)
	Fill.circle(e.x, e.y, e.rotation * e:fout())
end

function renderers.missileTrailShort(e: any)
	Draw.color(e.color)
	Fill.circle(e.x, e.y, e.rotation * e:fout())
end

function renderers.bulletSparkSmokeTrailSmall(e: any)
	Draw.color(e.color)
	rand:setSeed(e.id)
	for _ = 0, 2 do
		local len = rand:random(0.3, 0.8)
		local angle = rand:random(360)
		Tmp.v1:trns(angle, e:fin() * 10 * len)
		local alpha = 0.4 - math.abs(e:fin() - 0.5) * 1.5
		Draw.alpha(rand:random(alpha, alpha * 2))
		Fill.circle(e.x + Tmp.v1.x, e.y + Tmp.v1.y, 0.4 + e:fout() * 3.5)
	end
	local s = 0
	while s < rand:randomInt(0, 2) do
		local len = rand:random(0.5, 1.2)
		local angle = rand:random(360)
		Tmp.v2:trns(angle, e:fin() * 10 * len)
		Draw.color(Pal.surge, Color.white, e:fin())
		Draw.alpha(e:fout() * 0.9)
		Lines.stroke(1.5 * e:fout())
		Lines.lineAngle(e.x + Tmp.v2.x, e.y + Tmp.v2.y, angle, 2.5 + 3 * e:fout())
		s += 1
	end
end

function renderers.colorTrail(e: any)
	Draw.color(e.color)
	Fill.circle(e.x, e.y, e.rotation * e:fout())
end

function renderers.absorb(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(2 * e:fout())
	Lines.circle(e.x, e.y, 5 * e:fout())
end

function renderers.forceShrink(e: any)
	Draw.color(e.color, e:fout())
	if classes().Vars.renderer.animateShields then
		Fill.poly(e.x, e.y, 6, e.rotation * e:fout())
	else
		Lines.stroke(1.5)
		Draw.alpha(0.09)
		Fill.poly(e.x, e.y, 6, e.rotation * e:fout())
		Draw.alpha(1)
		Lines.poly(e.x, e.y, 6, e.rotation * e:fout())
	end
end

function renderers.flakExplosionBig(e: any)
	Draw.color(Pal.bulletYellowBack)
	e:scaled(6, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 25)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 6, 2 + 23 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 + 0.5)
	end)
	Draw.color(Pal.bulletYellow)
	Lines.stroke(e:fout())
	Angles.randLenVectors(e.id + 1, 4, 1 + 23 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
	Drawf.light(e.x, e.y, 60, Pal.bulletYellowBack, 0.7 * e:fout())
end

function renderers.burning(e: any)
	Draw.color(Pal.lightFlame, Pal.darkFlame, e:fin())
	Angles.randLenVectors(e.id, 3, 2 + e:fin() * 7, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.1 + e:fout() * 1.4)
	end)
end

function renderers.fireRemove(e: any)
	local Fire = notPorted("FireComp")
	if Fire.regions[1] == nil then
		return
	end
	Draw.alpha(e:fout())
	Draw.rect(
		Fire.regions[Num.imod(Num.toInt(e.rotation + e:fin() * Fire.frames), Fire.frames) + 1],
		e.x + Mathf.randomSeedRange(Num.toInt(e.y), 2),
		e.y + Mathf.randomSeedRange(Num.toInt(e.x), 2)
	)
	Drawf.light(e.x, e.y, 50 + Mathf.absin(5, 5), Pal.lightFlame, 0.6 * e:fout())
end

function renderers.fire(e: any)
	Draw.color(Pal.lightFlame, Pal.darkFlame, e:fin())
	Angles.randLenVectors(e.id, 2, 2 + e:fin() * 9, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fslope() * 1.5)
	end)
	Draw.color()
	Drawf.light(e.x, e.y, 20 * e:fslope(), Pal.lightFlame, 0.5)
end

function renderers.fireHit(e: any)
	Draw.color(Pal.lightFlame, Pal.darkFlame, e:fin())
	Angles.randLenVectors(e.id, 3, 2 + e:fin() * 10, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fout() * 1.6)
	end)
	Draw.color()
end

function renderers.fireSmoke(e: any)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 1, 2 + e:fin() * 7, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fslope() * 1.5)
	end)
end

function renderers.neoplasmHeal(e: any)
	Draw.color(Pal.neoplasm1, Pal.neoplasm2, e:fin())
	Angles.randLenVectors(e.id, 1, e:fin() * 3, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fslope() * 2)
	end)
end

function renderers.steam(e: any)
	Draw.color(Color.lightGray)
	Angles.randLenVectors(e.id, 2, 2 + e:fin() * 7, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fslope() * 1.5)
	end)
end

function renderers.ventSteam(e: any)
	Draw.color(e.color, Pal.vent2, e:fin())
	Draw.alpha(e:fslope() * 0.78)
	local length = 3 + e:finpow() * 10
	rand:setSeed(e.id)
	local i = 0
	while i < rand:randomInt(3, 5) do
		v:trns(rand:random(360), rand:random(length))
		Fill.circle(e.x + v.x, e.y + v.y, rand:random(1.2, 3.5) + e:fslope() * 1.1)
		i += 1
	end
end

function renderers.drillSteam(e: any)
	local length = 3 + e:finpow() * 20
	rand:setSeed(e.id)
	for _ = 0, 12 do
		v:trns(rand:random(360), rand:random(length))
		local sizer = rand:random(1.3, 3.7)
		e:scaled(e.lifetime * rand:random(0.5, 1), function(b: any)
			Draw.color(Color.gray, b:fslope() * 0.93)
			Fill.circle(e.x + v.x, e.y + v.y, sizer + b:fslope() * 1.2)
		end)
	end
end

function renderers.fluxVapor(e: any)
	Draw.color(e.color)
	Draw.alpha(e:fout() * 0.7)
	Angles.randLenVectors(e.id, 2, 3 + e:finpow() * 10, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.6 + e:fin() * 5)
	end)
end

function renderers.corrosionVapor(e: any)
	Draw.color(e.color)
	Draw.alpha(Interp.pow2Out(e:fslope()) * 0.5)
	Angles.randLenVectors(e.id, 2, 8 + e:finpow() * 3, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 3)
	end)
end

function renderers.vapor(e: any)
	Draw.color(e.color)
	Draw.alpha(e:fout())
	Angles.randLenVectors(e.id, 3, 2 + e:finpow() * 11, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.6 + e:fin() * 5)
	end)
end

function renderers.vaporSmall(e: any)
	Draw.color(e.color)
	Draw.alpha(e:fout())
	Angles.randLenVectors(e.id, 4, 2 + e:finpow() * 5, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 1 + e:fin() * 4)
	end)
end

function renderers.fireballsmoke(e: any)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 1, 2 + e:fin() * 7, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fout() * 1.5)
	end)
end

function renderers.ballfire(e: any)
	Draw.color(Pal.lightFlame, Pal.darkFlame, e:fin())
	Angles.randLenVectors(e.id, 2, 2 + e:fin() * 7, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fout() * 1.5)
	end)
end

function renderers.freezing(e: any)
	Draw.color(classes().Liquids.cryofluid.color)
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 2, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 1.2)
	end)
end

function renderers.melting(e: any)
	Draw.color(classes().Liquids.slag.color, Color.white, e:fout() / 5 + Mathf.randomSeedRange(e.id, 0.12))
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 3, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.2 + e:fout() * 1.2)
	end)
end

function renderers.wet(e: any)
	Draw.color(classes().Liquids.water.color)
	Draw.alpha(Mathf.clamp(e:fin() * 2))
	Fill.circle(e.x, e.y, e:fout())
end

function renderers.muddy(e: any)
	Draw.color(Pal.muddy)
	Draw.alpha(Mathf.clamp(e:fin() * 2))
	Fill.circle(e.x, e.y, e:fout())
end

function renderers.sapped(e: any)
	Draw.color(Pal.sap)
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 2, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fslope() * 1.1, 45)
	end)
end

function renderers.electrified(e: any)
	Draw.color(Pal.heal)
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 2, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fslope() * 1.1, 45)
	end)
end

function renderers.sporeSlowed(e: any)
	Draw.color(Pal.spore)
	Fill.circle(e.x, e.y, e:fslope() * 1.1)
end

function renderers.oily(e: any)
	Draw.color(classes().Liquids.oil.color)
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 2, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout())
	end)
end

function renderers.overdriven(e: any)
	Draw.color(e.color)
	Angles.randLenVectors(e.id, 2, 1 + e:fin() * 2, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2.3 + 0.5)
	end)
end

function renderers.overclocked(e: any)
	Draw.color(e.color)
	Fill.square(e.x, e.y, e:fslope() * 2, 45)
end

function renderers.dropItem(e: any)
	local length = 20 * e:finpow()
	local size = 7 * e:fout()
	local item = e.data
	if not (classes().Item.instanceOf(item)) then
		return
	end
	Draw.rect(item.fullIcon, e.x + Angles.trnsx(e.rotation, length), e.y + Angles.trnsy(e.rotation, length), size, size)
end

function renderers.shockwave(e: any)
	Draw.color(Color.white, Color.lightGray, e:fin())
	Lines.stroke(e:fout() * 2 + 0.2)
	Lines.circle(e.x, e.y, e:fin() * 28)
end

function renderers.shockwaveSmaller(e: any)
	Draw.color(Color.white, Color.lightGray, e:fin())
	Lines.stroke(e:fout() * 2 + 0.2)
	Lines.circle(e.x, e.y, e:fin() * 22)
end

function renderers.bigShockwave(e: any)
	Draw.color(Color.white, Color.lightGray, e:fin())
	Lines.stroke(e:fout() * 3)
	Lines.circle(e.x, e.y, e:fin() * 50)
end

function renderers.spawnShockwave(e: any)
	Draw.color(Color.white, Color.lightGray, e:fin())
	Lines.stroke(e:fout() * 3 + 0.5)
	Lines.circle(e.x, e.y, e:fin() * (e.rotation + 50))
end

function renderers.podLandShockwave(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(e:fout() * 2 + 0.2)
	Lines.circle(e.x, e.y, e:fin() * 26)
end

function renderers.explosion(e: any)
	e:scaled(7, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, 3 + i:fin() * 10)
	end)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 6, 2 + 19 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3 + 0.5)
		Fill.circle(e.x + x / 2, e.y + y / 2, e:fout())
	end)
	Draw.color(Pal.lighterOrange, Pal.lightOrange, Color.gray, e:fin())
	Lines.stroke(1.5 * e:fout())
	Angles.randLenVectors(e.id + 1, 8, 1 + 23 * e:finpow(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * 3)
	end)
end

function renderers.dynamicExplosion(b: any)
	local intensity = b.rotation
	local baseLifetime = 26 + intensity * 15
	b.lifetime = 43 + intensity * 35
	Draw.color(Color.gray)
	-- TODO awful borders with linear filtering here
	Draw.alpha(0.9)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.4, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(3 * intensity),
				14 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					Fill.circle(e.x + x, e.y + y, fout * ((2 + intensity) * 1.8))
				end
			)
		end)
	end
	b:scaled(baseLifetime, function(e: any)
		e:scaled(5 + intensity * 2.5, function(i: any)
			Lines.stroke((3.1 + intensity / 5) * i:fout())
			Lines.circle(e.x, e.y, (3 + i:fin() * 14) * intensity)
			Drawf.light(e.x, e.y, i:fin() * 14 * 2 * intensity, Color.white, 0.9 * e:fout())
		end)
		Draw.color(Pal.lighterOrange, Pal.lightOrange, Color.gray, e:fin())
		Lines.stroke((1.7 * e:fout()) * (1 + (intensity - 1) / 2))
		Draw.z(Layer.effect + 0.001)
		Angles.randLenVectorsParticle(
			e.id + 1,
			e:finpow() + 0.001,
			Num.toInt(9 * intensity),
			40 * intensity,
			function(x: number, y: number, _fin: number, out: number)
				Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + out * 4 * (3 + intensity))
				Drawf.light(e.x + x, e.y + y, (out * 4 * (3 + intensity)) * 3.5, Draw.getColor(), 0.8)
			end
		)
	end)
end

function renderers.reactorExplosion(b: any)
	local intensity = 6.8
	local baseLifetime = 25 + intensity * 11
	b.lifetime = 50 + intensity * 65
	Draw.color(Pal.reactorPurple2)
	Draw.alpha(0.7)
	for i = 0, 3 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.4, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.9 * intensity),
				22 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.5, Pal.reactorPurple, 0.5)
				end
			)
		end)
	end
	b:scaled(baseLifetime, function(e: any)
		Draw.color()
		e:scaled(5 + intensity * 2, function(i: any)
			Lines.stroke((3.1 + intensity / 5) * i:fout())
			Lines.circle(e.x, e.y, (3 + i:fin() * 14) * intensity)
			Drawf.light(e.x, e.y, i:fin() * 14 * 2 * intensity, Color.white, 0.9 * e:fout())
		end)
		Draw.color(Pal.lighterOrange, Pal.reactorPurple, e:fin())
		Lines.stroke(2 * e:fout())
		Draw.z(Layer.effect + 0.001)
		Angles.randLenVectorsParticle(
			e.id + 1,
			e:finpow() + 0.001,
			Num.toInt(8 * intensity),
			28 * intensity,
			function(x: number, y: number, _fin: number, out: number)
				Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + out * 4 * (4 + intensity))
				Drawf.light(e.x + x, e.y + y, (out * 4 * (3 + intensity)) * 3.5, Draw.getColor(), 0.8)
			end
		)
	end)
end

function renderers.impactReactorExplosion(b: any)
	local intensity = 8
	local baseLifetime = 25 + intensity * 15
	b.lifetime = 50 + intensity * 64
	Draw.color(Pal.lighterOrange)
	Draw.alpha(0.8)
	for i = 0, 4 do
		rand:setSeed(b.id * 2 + i)
		local lenScl = rand:random(0.25, 1)
		local fi = i
		b:scaled(b.lifetime * lenScl, function(e: any)
			Angles.randLenVectorsParticle(
				e.id + fi - 1,
				e:finInterp(Interp.pow10Out),
				Num.toInt(2.8 * intensity),
				25 * intensity,
				function(x: number, y: number, _fin: number, _out: number)
					local fout = e:foutInterp(Interp.pow5Out) * rand:random(0.5, 1)
					local rad = fout * ((2 + intensity) * 2.35)
					Fill.circle(e.x + x, e.y + y, rad)
					Drawf.light(e.x + x, e.y + y, rad * 2.6, Pal.lighterOrange, 0.7)
				end
			)
		end)
	end
	b:scaled(baseLifetime, function(e: any)
		Draw.color()
		e:scaled(5 + intensity * 2, function(i: any)
			Lines.stroke((3.1 + intensity / 5) * i:fout())
			Lines.circle(e.x, e.y, (3 + i:fin() * 14) * intensity)
			Drawf.light(e.x, e.y, i:fin() * 14 * 2 * intensity, Color.white, 0.9 * e:fout())
		end)
		Draw.color(Color.white, Pal.lighterOrange, e:fin())
		Lines.stroke(2 * e:fout())
		Draw.z(Layer.effect + 0.001)
		Angles.randLenVectorsParticle(
			e.id + 1,
			e:finpow() + 0.001,
			Num.toInt(8 * intensity),
			30 * intensity,
			function(x: number, y: number, _fin: number, out: number)
				Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + out * 4 * (4 + intensity))
				Drawf.light(e.x + x, e.y + y, (out * 4 * (3 + intensity)) * 3.5, Draw.getColor(), 0.8)
			end
		)
	end)
end

function renderers.blockExplosionSmoke(e: any)
	Draw.color(Color.gray)
	Angles.randLenVectors(e.id, 6, 4 + 30 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3)
		Fill.circle(e.x + x / 2, e.y + y / 2, e:fout())
	end)
end

function renderers.steamCoolSmoke(e: any)
	Draw.color(Pal.water, Color.lightGray, e:finInterp(Interp.pow2Out))
	Draw.alpha(e:foutInterp(Interp.pow3Out))
	Angles.randLenVectors(e.id, 4, e:finpow() * 7, e.rotation, 30, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, Num.max(e:fout(), Num.min(1, e:fin() * 8)) * 2.8)
	end)
end

function renderers.smokePuff(e: any)
	Draw.color(e.color)
	Angles.randLenVectors(e.id, 6, 4 + 30 * e:finpow(), function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 3)
		Fill.circle(e.x + x / 2, e.y + y / 2, e:fout())
	end)
end

function renderers.shootSmall(e: any)
	Draw.color(Pal.lighterOrange, Pal.lightOrange, e:fin())
	local w = 1 + 5 * e:fout()
	Drawf.tri(e.x, e.y, w, 15 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 3 * e:fout(), e.rotation + 180)
end

function renderers.shootSmallColor(e: any)
	Draw.color(e.color, Color.gray, e:fin())
	local w = 1 + 5 * e:fout()
	Drawf.tri(e.x, e.y, w, 15 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 3 * e:fout(), e.rotation + 180)
end

function renderers.shootHeal(e: any)
	Draw.color(Pal.heal)
	local w = 1 + 5 * e:fout()
	Drawf.tri(e.x, e.y, w, 17 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 4 * e:fout(), e.rotation + 180)
end

function renderers.shootHealYellow(e: any)
	Draw.color(Pal.lightTrail)
	local w = 1 + 5 * e:fout()
	Drawf.tri(e.x, e.y, w, 17 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 4 * e:fout(), e.rotation + 180)
end

function renderers.shootSmallSmoke(e: any)
	Draw.color(Pal.lighterOrange, Color.lightGray, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 5, e:finpow() * 6, e.rotation, 20, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 1.5)
	end)
end

function renderers.shootBig(e: any)
	Draw.color(Pal.lighterOrange, Pal.lightOrange, e:fin())
	local w = 1.2 + 7 * e:fout()
	Drawf.tri(e.x, e.y, w, 25 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 4 * e:fout(), e.rotation + 180)
end

function renderers.shootBig2(e: any)
	Draw.color(Pal.lightOrange, Color.gray, e:fin())
	local w = 1.2 + 8 * e:fout()
	Drawf.tri(e.x, e.y, w, 29 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 5 * e:fout(), e.rotation + 180)
end

function renderers.shootBigColor(e: any)
	Draw.color(e.color, Color.gray, e:fin())
	local w = 1.2 + 9 * e:fout()
	Drawf.tri(e.x, e.y, w, 32 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 3 * e:fout(), e.rotation + 180)
end

function renderers.shootScepterSecondary(e: any)
	local w = 1.2 + 7 * e:fout()
	for _, i in Mathf.signs do
		Draw.color(Pal.bulletYellow, Pal.bulletYellowBack, e:fout() * 1.5)
		Drawf.tri(e.x, e.y, w, 10 + e:fout() * 2, e.rotation + i * 90)
	end
	Draw.color(Pal.bulletYellow, Pal.bulletYellowBack, e:fout() * 0.5)
	Drawf.tri(e.x, e.y, w, 15 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 3 * e:fout(), e.rotation + 180)
end

function renderers.shootQuellPulse(e: any)
	rand:setSeed(e.id)
	local randSize = 0.1
	local fout = e:fout() * rand:random(1 - randSize, 1)
	local _fin = e:fin() * rand:random(1 - randSize, 1)
	local coreRadius = 30 * e:foutInterp(Interp.smooth2)
	local coreColor = Tmp.c1:set(e.color):mul(0.8)
	local edgeColor = e.color
	e:scaled(10, function(i: any)
		Lines.stroke(4 * i:fout())
		Lines.circle(e.x, e.y, 2 + i:fin() * 40)
	end)
	local count = 8
	for i = 0, count - 1 do
		local t = (i + 1) / count
		local _radius = coreRadius + 5
		Draw.color(Tmp.c1:set(coreColor):mul(1 + fout / 8))
		Draw.alpha(Mathf.pow(1 - t, 2.5) * fout * 0.5)
		Fill.circle(e.x, e.y, Mathf.lerp(coreRadius * 0.6, coreRadius * 1.7, t))
	end
	Draw.color(Tmp.c1:set(edgeColor):mul(1.2))
	e:scaled(fout * 0.8, function(i: any)
		Lines.stroke(3 * i:fout())
		Lines.circle(e.x, e.y, coreRadius * 0.6)
	end)
	Draw.color(coreColor)
	Draw.alpha(0.5 * e:foutInterp(Interp.smooth) + 0.8)
	Lines.stroke(e:foutInterp(Interp.pow2InInverse) * 3)
	local circleRad = e:finpow() * 28
	Lines.circle(e.x, e.y, circleRad)
	Lines.stroke(e:foutInterp(Interp.smooth) * 3)
	for _ = 0, 8 do
		local angle = rand:random(360)
		local lenRand = rand:random(0.5, 1.2)
		Tmp.v1:trns(angle, circleRad)
		for _, s in Mathf.signs do
			Drawf.tri(e.x + Tmp.v1.x, e.y + Tmp.v1.y, e:fout() * 10, e:fout() * 10 * lenRand + 8, angle + 90 + s * 90)
		end
	end
	Draw.color(edgeColor)
	Draw.alpha(e:foutInterp(Interp.pow2InInverse) + 0.5)
	local i = 0
	while i < rand:randomInt(8, 13) do
		local randomPos = rand:random(0.9, 1.1)
		local angle = rand:random(360)
		local len = rand:random(0.7, 1.3) * 10 + fout * 2
		local width = rand:random(1, 4) * 1.5 * fout + 1
		local dist = 8 + coreRadius * rand:random(0.8, 1.4)
		Tmp.v1:trns(angle, circleRad)
		for _, s in Mathf.signs do
			Drawf.tri(
				e.x + Angles.trnsx(angle, dist) - Tmp.v1.x / 2,
				e.y + Angles.trnsy(angle, dist) * randomPos - Tmp.v1.y * randomPos / 2,
				width,
				len,
				angle + 90 + s * 90
			)
		end
		i += 1
	end
	Draw.reset()
end

function renderers.shootTitan(e: any)
	Draw.color(Pal.lightOrange, e.color, e:fin())
	local w = 1.3 + 10 * e:fout()
	Drawf.tri(e.x, e.y, w, 35 * e:fout(), e.rotation)
	Drawf.tri(e.x, e.y, w, 6 * e:fout(), e.rotation + 180)
end

function renderers.shootBigSmoke(e: any)
	Draw.color(Pal.lighterOrange, Color.lightGray, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 8, e:finpow() * 19, e.rotation, 10, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 2 + 0.2)
	end)
end

function renderers.shootBigSmoke2(e: any)
	Draw.color(Pal.lightOrange, Color.lightGray, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 9, e:finpow() * 23, e.rotation, 20, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 2.4 + 0.2)
	end)
end

function renderers.shootSmokeDisperse(e: any)
	Draw.color(Pal.lightOrange, Color.white, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 9, e:finpow() * 29, e.rotation, 18, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 2.2 + 0.1)
	end)
end

function renderers.shootSmokeSquare(e: any)
	Draw.color(Color.white, e.color, e:fin())
	rand:setSeed(e.id)
	for _ = 0, 5 do
		local rot = e.rotation + rand:range(22)
		v:trns(rot, rand:random(e:finpow() * 21))
		Fill.poly(e.x + v.x, e.y + v.y, 4, e:fout() * 2 + 0.2, rand:random(360))
	end
end

function renderers.shootSmokeSquareSparse(e: any)
	Draw.color(Color.white, e.color, e:fin())
	rand:setSeed(e.id)
	for _ = 0, 1 do
		local rot = e.rotation + rand:range(30)
		v:trns(rot, rand:random(e:finpow() * 27))
		Fill.poly(e.x + v.x, e.y + v.y, 4, e:fout() * 3.8 + 0.2, rand:random(360))
	end
end

function renderers.shootSmokeSquareBig(e: any)
	Draw.color(Color.white, e.color, e:fin())
	rand:setSeed(e.id)
	for _ = 0, 12 do
		local rot = e.rotation + rand:range(26)
		v:trns(rot, rand:random(e:finpow() * 30))
		Fill.poly(e.x + v.x, e.y + v.y, 4, e:fout() * 4 + 0.2, rand:random(360))
	end
end

function renderers.shootSmokeTitan(e: any)
	rand:setSeed(e.id)
	for _ = 0, 12 do
		v:trns(f32(e.rotation + rand:range(30)), rand:random(e:finpow() * 40))
		e:scaled(e.lifetime * rand:random(0.3, 1), function(b: any)
			Draw.color(e.color, Pal.lightishGray, b:fin())
			Fill.circle(e.x + v.x, e.y + v.y, b:fout() * 3.4 + 0.3)
		end)
	end
end

function renderers.shootSmokeSmite(e: any)
	rand:setSeed(e.id)
	for _ = 0, 12 do
		local a = e.rotation + rand:range(30)
		v:trns(a, rand:random(e:finpow() * 50))
		e:scaled(e.lifetime * rand:random(0.3, 1), function(b: any)
			Draw.color(e.color)
			Lines.stroke(b:fout() * 3 + 0.5)
			Lines.lineAngle(e.x + v.x, e.y + v.y, a, b:fout() * 8 + 0.4)
		end)
	end
end

function renderers.shootSmokeMissile(e: any)
	Draw.color(Pal.redLight)
	Draw.alpha(0.5)
	rand:setSeed(e.id)
	for _ = 0, 34 do
		v:trns(f32(f32(e.rotation + 180) + rand:range(21)), rand:random(e:finpow() * 90))
			:add(rand:range(3), rand:range(3))
		e:scaled(e.lifetime * rand:random(0.2, 1), function(b: any)
			Fill.circle(e.x + v.x, e.y + v.y, b:fout() * 9 + 0.3)
		end)
	end
end

function renderers.shootSmokeMissileColor(e: any)
	Draw.color(e.color)
	Draw.alpha(0.5)
	rand:setSeed(e.id)
	for _ = 0, 34 do
		v:trns(f32(f32(e.rotation + 180) + rand:range(21)), rand:random(e:finpow() * 90))
			:add(rand:range(3), rand:range(3))
		e:scaled(e.lifetime * rand:random(0.2, 1), function(b: any)
			Fill.circle(e.x + v.x, e.y + v.y, b:fout() * 9 + 0.3)
		end)
	end
end

function renderers.regenParticle(e: any)
	Draw.color(Pal.regen)
	Fill.square(e.x, e.y, e:fslope() * 1.5 + 0.14, 45)
end

function renderers.regenSuppressParticle(e: any)
	Draw.color(e.color, Color.white, e:fin())
	Lines.stroke(e:fout() * 1.4 + 0.5)
	Angles.randLenVectors(e.id, 4, 17 * e:fin(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 3 + 0.5)
	end)
end

function renderers.regenSuppressSeek(e: any)
	e.lifetime = Mathf.randomSeed(e.id, 120, 200)
	local to = e.data
	if not (isPosition(to)) then
		return
	end
	Tmp.v2:set(to):sub(e.x, e.y):nor():rotate90(1):scl(Mathf.randomSeedRange(e.id, 1) * 50)
	Tmp.bz2:set(Tmp.v1:set(e.x, e.y), Tmp.v2:add(e.x, e.y), Tmp.v3:set(to))
	Tmp.bz2:valueAt(Tmp.v4, e:fout())
	Draw.color(e.color)
	Fill.circle(Tmp.v4.x, Tmp.v4.y, e:fslope() * 2 + 0.1)
end

function renderers.surgeCruciSmoke(e: any)
	Draw.color(Pal.slagOrange)
	Draw.alpha(0.6)
	rand:setSeed(e.id)
	for _ = 0, 2 do
		local len = rand:random(6)
		local rot = rand:range(40) + e.rotation
		e:scaled(e.lifetime * rand:random(0.3, 1), function(b: any)
			v:trns(rot, len * b:finpow())
			Fill.circle(e.x + v.x, e.y + v.y, 2 * b:fslope() + 0.2)
		end)
	end
end

function renderers.neoplasiaSmoke(e: any)
	Draw.color(Pal.neoplasmMid)
	Draw.alpha(0.6)
	rand:setSeed(e.id)
	for _ = 0, 5 do
		local len = rand:random(10)
		local rot = rand:range(120) + e.rotation
		e:scaled(e.lifetime * rand:random(0.3, 1), function(b: any)
			v:trns(rot, len * b:finpow())
			Fill.circle(e.x + v.x, e.y + v.y, 3.3 * b:fslope() + 0.2)
		end)
	end
end

function renderers.heatReactorSmoke(e: any)
	Draw.color(Color.gray)
	rand:setSeed(e.id)
	for _ = 0, 4 do
		local len = rand:random(6)
		local rot = rand:range(50) + e.rotation
		e:scaled(e.lifetime * rand:random(0.3, 1), function(b: any)
			Draw.alpha(0.9 * b:fout())
			v:trns(rot, len * b:finpow())
			Fill.circle(e.x + v.x, e.y + v.y, 2.4 * b:fin() + 0.6)
		end)
	end
end

function renderers.circleColorSpark(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(e:fout() * 1.1 + 0.5)
	Angles.randLenVectors(e.id, 9, 27 * e:fin(), 9, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 5 + 0.5)
	end)
end

function renderers.colorSpark(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(e:fout() * 1.1 + 0.5)
	Angles.randLenVectors(e.id, 5, 27 * e:fin(), e.rotation, 9, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 5 + 0.5)
	end)
end

function renderers.colorSparkBig(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(e:fout() * 1.3 + 0.7)
	Angles.randLenVectors(e.id, 8, 41 * e:fin(), e.rotation, 10, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 6 + 0.5)
	end)
end

function renderers.randLifeSpark(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(e:fout() * 1.5 + 0.5)
	rand:setSeed(e.id)
	for _ = 0, 14 do
		local ang = e.rotation + rand:range(9)
		local len = rand:random(90 * e:finpow())
		e:scaled(e.lifetime * rand:random(0.5, 1), function(p: any)
			v:trns(ang, len)
			Lines.lineAngle(e.x + v.x, e.y + v.y, ang, p:fout() * 7 + 0.5)
		end)
	end
end

function renderers.shootPayloadDriver(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(0.5 + 0.5 * e:fout())
	local spread = 9
	rand:setSeed(e.id)
	for _ = 0, 19 do
		local ang = e.rotation + rand:range(17)
		v:trns(ang, rand:random(e:fin() * 55))
		Lines.lineAngle(
			e.x + v.x + rand:range(spread),
			e.y + v.y + rand:range(spread),
			ang,
			e:fout() * 5 * rand:random(1) + 1
		)
	end
end

function renderers.shootSmallFlame(e: any)
	Draw.color(Pal.lightFlame, Pal.darkFlame, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 12, e:finpow() * 60, e.rotation, 10, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.65 + e:fout() * 1.5)
	end)
end

function renderers.shootPyraFlame(e: any)
	Draw.color(Pal.lightPyraFlame, Pal.darkPyraFlame, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 13, e:finpow() * 70, e.rotation, 10, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.65 + e:fout() * 1.6)
	end)
end

function renderers.shootLiquid(e: any)
	Draw.color(e.color)
	Angles.randLenVectors(e.id, 2, e:finpow() * 15, e.rotation, 11, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, 0.5 + e:fout() * 2.5)
	end)
end

function renderers.casing1(e: any)
	Draw.color(Pal.lightOrange, Color.lightGray, Pal.lightishGray, e:fin())
	Draw.alpha(e:fout(0.3))
	local rot = math.abs(e.rotation) + 90
	local i = -Mathf.sign(e.rotation)
	local len = (2 + e:finpow() * 6) * i
	local lr = rot + e:fin() * 30 * i
	Fill.rect(
		e.x + Angles.trnsx(lr, len) + Mathf.randomSeedRange(e.id + i + 7, 3 * e:fin()),
		e.y + Angles.trnsy(lr, len) + Mathf.randomSeedRange(e.id + i + 8, 3 * e:fin()),
		1,
		2,
		rot + e:fin() * 50 * i
	)
end

function renderers.casing2(e: any)
	Draw.color(Pal.lightOrange, Color.lightGray, Pal.lightishGray, e:fin())
	Draw.alpha(e:fout(0.5))
	local rot = math.abs(e.rotation) + 90
	local i = -Mathf.sign(e.rotation)
	local len = (2 + e:finpow() * 10) * i
	local lr = rot + e:fin() * 20 * i
	Draw.rect(
		Core.atlas:find("casing"),
		e.x + Angles.trnsx(lr, len) + Mathf.randomSeedRange(e.id + i + 7, 3 * e:fin()),
		e.y + Angles.trnsy(lr, len) + Mathf.randomSeedRange(e.id + i + 8, 3 * e:fin()),
		2,
		3,
		rot + e:fin() * 50 * i
	)
end

function renderers.casing3(e: any)
	Draw.color(Pal.lightOrange, Pal.lightishGray, Pal.lightishGray, e:fin())
	Draw.alpha(e:fout(0.5))
	local rot = math.abs(e.rotation) + 90
	local i = -Mathf.sign(e.rotation)
	local len = (4 + e:finpow() * 9) * i
	local lr = rot + Mathf.randomSeedRange(e.id + i + 6, 20 * e:fin()) * i
	Draw.rect(
		Core.atlas:find("casing"),
		e.x + Angles.trnsx(lr, len) + Mathf.randomSeedRange(e.id + i + 7, 3 * e:fin()),
		e.y + Angles.trnsy(lr, len) + Mathf.randomSeedRange(e.id + i + 8, 3 * e:fin()),
		2.5,
		4,
		rot + e:fin() * 50 * i
	)
end

function renderers.casing4(e: any)
	Draw.color(Pal.lightOrange, Pal.lightishGray, Pal.lightishGray, e:fin())
	Draw.alpha(e:fout(0.5))
	local rot = math.abs(e.rotation) + 90
	local i = -Mathf.sign(e.rotation)
	local len = (4 + e:finpow() * 9) * i
	local lr = rot + Mathf.randomSeedRange(e.id + i + 6, 20 * e:fin()) * i
	Draw.rect(
		Core.atlas:find("casing"),
		e.x + Angles.trnsx(lr, len) + Mathf.randomSeedRange(e.id + i + 7, 3 * e:fin()),
		e.y + Angles.trnsy(lr, len) + Mathf.randomSeedRange(e.id + i + 8, 3 * e:fin()),
		3,
		6,
		rot + e:fin() * 50 * i
	)
end

function renderers.casing2Double(e: any)
	Draw.color(Pal.lightOrange, Color.lightGray, Pal.lightishGray, e:fin())
	Draw.alpha(e:fout(0.5))
	local rot = math.abs(e.rotation) + 90
	for _, i in Mathf.signs do
		local len = (2 + e:finpow() * 10) * i
		local lr = rot + e:fin() * 20 * i
		Draw.rect(
			Core.atlas:find("casing"),
			e.x + Angles.trnsx(lr, len) + Mathf.randomSeedRange(e.id + i + 7, 3 * e:fin()),
			e.y + Angles.trnsy(lr, len) + Mathf.randomSeedRange(e.id + i + 8, 3 * e:fin()),
			2,
			3,
			rot + e:fin() * 50 * i
		)
	end
end

function renderers.casing3Double(e: any)
	Draw.color(Pal.lightOrange, Pal.lightishGray, Pal.lightishGray, e:fin())
	Draw.alpha(e:fout(0.5))
	local rot = math.abs(e.rotation) + 90
	for _, i in Mathf.signs do
		local len = (4 + e:finpow() * 9) * i
		local lr = rot + Mathf.randomSeedRange(e.id + i + 6, 20 * e:fin()) * i
		Draw.rect(
			Core.atlas:find("casing"),
			e.x + Angles.trnsx(lr, len) + Mathf.randomSeedRange(e.id + i + 7, 3 * e:fin()),
			e.y + Angles.trnsy(lr, len) + Mathf.randomSeedRange(e.id + i + 8, 3 * e:fin()),
			2.5,
			4,
			rot + e:fin() * 50 * i
		)
	end
end

function renderers.railShoot(e: any)
	e:scaled(10, function(b: any)
		Draw.color(Color.white, Color.lightGray, b:fin())
		Lines.stroke(b:fout() * 3 + 0.2)
		Lines.circle(b.x, b.y, b:fin() * 50)
	end)
	Draw.color(Pal.orangeSpark)
	for _, i in Mathf.signs do
		Drawf.tri(e.x, e.y, 13 * e:fout(), 85, e.rotation + 90 * i)
	end
end

function renderers.railTrail(e: any)
	Draw.color(Pal.orangeSpark)
	for _, i in Mathf.signs do
		Drawf.tri(e.x, e.y, 10 * e:fout(), 24, e.rotation + 90 + 90 * i)
	end
	Drawf.light(e.x, e.y, 60 * e:fout(), Pal.orangeSpark, 0.5)
end

function renderers.railHit(e: any)
	Draw.color(Pal.orangeSpark)
	for _, i in Mathf.signs do
		Drawf.tri(e.x, e.y, 10 * e:fout(), 60, e.rotation + 140 * i)
	end
end

function renderers.lancerLaserShoot(e: any)
	Draw.color(Pal.lancerLaser)
	for _, i in Mathf.signs do
		Drawf.tri(e.x, e.y, 4 * e:fout(), 29, e.rotation + 90 * i)
	end
end

function renderers.lancerLaserShootSmoke(e: any)
	Draw.color(Color.white)
	local length = if not (type(e.data) == "number") then 70 else e.data
	Angles.randLenVectors(e.id, 7, length, e.rotation, 0, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fout() * 9)
	end)
end

function renderers.lancerLaserCharge(e: any)
	Draw.color(Pal.lancerLaser)
	Angles.randLenVectors(e.id, 14, 1 + 20 * e:fout(), e.rotation, 120, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 3 + 1)
	end)
end

function renderers.lancerLaserChargeBegin(e: any)
	local margin = 1 - Mathf.curve(e:fin(), 0.9)
	local fin = Num.min(margin, e:fin())
	Draw.color(Pal.lancerLaser)
	Fill.circle(e.x, e.y, fin * 3)
	Draw.color()
	Fill.circle(e.x, e.y, fin * 2)
end

function renderers.lightningCharge(e: any)
	Draw.color(Pal.lancerLaser)
	Angles.randLenVectors(e.id, 2, 1 + 20 * e:fout(), e.rotation, 120, function(x: number, y: number)
		Drawf.tri(e.x + x, e.y + y, e:fslope() * 3 + 1, e:fslope() * 3 + 1, Mathf.angle(x, y))
	end)
end

function renderers.sparkShoot(e: any)
	Draw.color(Color.white, e.color, e:fin())
	Lines.stroke(e:fout() * 1.2 + 0.6)
	Angles.randLenVectors(e.id, 7, 25 * e:finpow(), e.rotation, 3, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 5 + 0.5)
	end)
end

function renderers.lightningShoot(e: any)
	Draw.color(Color.white, Pal.lancerLaser, e:fin())
	Lines.stroke(e:fout() * 1.2 + 0.5)
	Angles.randLenVectors(e.id, 7, 25 * e:finpow(), e.rotation, 50, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fin() * 5 + 2)
	end)
end

function renderers.thoriumShoot(e: any)
	Draw.color(Color.white, Pal.thoriumPink, e:fin())
	Lines.stroke(e:fout() * 1.2 + 0.5)
	Angles.randLenVectors(e.id, 7, 25 * e:finpow(), e.rotation, 50, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fin() * 5 + 2)
	end)
end

function renderers.reactorsmoke(e: any)
	Angles.randLenVectors(e.id, 4, e:fin() * 8, function(x: number, y: number)
		local size = 1 + e:fout() * 5
		Draw.color(Color.lightGray, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, size / 2)
	end)
end

function renderers.redgeneratespark(e: any)
	Draw.color(Pal.redSpark)
	Draw.alpha(e:fslope())
	rand:setSeed(e.id)
	for _ = 0, 1 do
		v:trns(rand:random(360), rand:random(e:finpow() * 9)):add(e.x, e.y)
		Fill.circle(v.x, v.y, rand:random(1.4, 2.4))
	end
end

function renderers.turbinegenerate(e: any)
	Draw.color(Pal.vent)
	Draw.alpha(e:fslope() * 0.8)
	rand:setSeed(e.id)
	for _ = 0, 2 do
		v:trns(rand:random(360), rand:random(e:finpow() * 14)):add(e.x, e.y)
		Fill.circle(v.x, v.y, rand:random(1.4, 3.4))
	end
end

function renderers.generatespark(e: any)
	Angles.randLenVectors(e.id, 5, e:fin() * 8, function(x: number, y: number)
		Draw.color(Pal.orangeSpark, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, e:fout() * 4 / 2)
	end)
end

function renderers.fuelburn(e: any)
	Angles.randLenVectors(e.id, 5, e:fin() * 9, function(x: number, y: number)
		Draw.color(Color.lightGray, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, e:fout() * 2)
	end)
end

function renderers.incinerateSlag(e: any)
	Angles.randLenVectors(e.id, 4, e:finpow() * 5, function(x: number, y: number)
		Draw.color(Pal.slagOrange, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, e:fout() * 1.7)
	end)
end

function renderers.coreBurn(e: any)
	Angles.randLenVectors(e.id, 5, e:fin() * 9, function(x: number, y: number)
		local len = e:fout() * 4
		Draw.color(Pal.accent, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, len / 2)
	end)
end

function renderers.plasticburn(e: any)
	Angles.randLenVectors(e.id, 5, 3 + e:fin() * 5, function(x: number, y: number)
		Draw.color(Pal.plasticBurn, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, e:fout())
	end)
end

function renderers.conveyorPoof(e: any)
	Draw.color(Pal.plasticBurn, Color.gray, e:fin())
	Angles.randLenVectors(e.id, 4, 3 + e:fin() * 4, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() * 1.11)
	end)
end

function renderers.pulverize(e: any)
	Angles.randLenVectors(e.id, 5, 3 + e:fin() * 8, function(x: number, y: number)
		Draw.color(Pal.stoneGray)
		Fill.square(e.x + x, e.y + y, e:fout() * 2 + 0.5, 45)
	end)
end

function renderers.pulverizeRed(e: any)
	Draw.color(Pal.redDust, Pal.stoneGray, e:fin())
	Angles.randLenVectors(e.id, 5, 3 + e:fin() * 8, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2 + 0.5, 45)
	end)
end

function renderers.pulverizeSmall(e: any)
	Draw.color(Pal.stoneGray)
	Angles.randLenVectors(e.id, 3, e:fin() * 5, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() + 0.5, 45)
	end)
end

function renderers.pulverizeMedium(e: any)
	Draw.color(Pal.stoneGray)
	Angles.randLenVectors(e.id, 5, 3 + e:fin() * 8, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() + 0.5, 45)
	end)
end

function renderers.unitMine(e: any)
	Draw.color(e.color, Pal.stoneGray, e:finpowdown())
	Angles.randLenVectors(e.id, 4, e:fin() * 6, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 1.3 + 0.4, 45)
	end)
end

function renderers.producesmoke(e: any)
	Angles.randLenVectors(e.id, 8, 4 + e:fin() * 18, function(x: number, y: number)
		Draw.color(Color.white, Pal.accent, e:fin())
		Fill.square(e.x + x, e.y + y, 1 + e:fout() * 3, 45)
	end)
end

function renderers.artilleryTrailSmoke(e: any)
	Draw.color(e.color)
	rand:setSeed(e.id)
	for _ = 0, 12 do
		local fin = e:fin() / rand:random(0.5, 1)
		local fout = 1 - fin
		local angle = rand:random(360)
		local len = rand:random(0.5, 1)
		if fin <= 1 then
			Tmp.v1:trns(angle, fin * 24 * len)
			Draw.alpha((0.5 - math.abs(fin - 0.5)) * 2)
			Fill.circle(e.x + Tmp.v1.x, e.y + Tmp.v1.y, 0.5 + fout * 4)
		end
	end
end

function renderers.smokeCloud(e: any)
	Angles.randLenVectorsParticle(e.id, e:fin(), 30, 30, function(x: number, y: number, fin: number, fout: number)
		Draw.color(Color.gray)
		Draw.alpha((0.5 - math.abs(fin - 0.5)) * 2)
		Fill.circle(e.x + x, e.y + y, 0.5 + fout * 4)
	end)
end

function renderers.smeltsmoke(e: any)
	Angles.randLenVectors(e.id, 6, 4 + e:fin() * 5, function(x: number, y: number)
		Draw.color(Color.white, e.color, e:fin())
		Fill.square(e.x + x, e.y + y, 0.5 + e:fout() * 2, 45)
	end)
end

function renderers.coalSmeltsmoke(e: any)
	Angles.randLenVectorsParticle(e.id, 0.2 + e:fin(), 4, 6.3, function(x: number, y: number, _fin: number, out: number)
		Draw.color(Color.darkGray, Pal.coalBlack, e:finpowdown())
		Fill.circle(e.x + x, e.y + y, out * 2 + 0.35)
	end)
end

function renderers.formsmoke(e: any)
	Angles.randLenVectors(e.id, 6, 5 + e:fin() * 8, function(x: number, y: number)
		Draw.color(Pal.plasticSmoke, Color.lightGray, e:fin())
		Fill.square(e.x + x, e.y + y, 0.2 + e:fout() * 2, 45)
	end)
end

function renderers.blastsmoke(e: any)
	Angles.randLenVectors(e.id, 12, 1 + e:fin() * 23, function(x: number, y: number)
		local size = 2 + e:fout() * 6
		Draw.color(Color.lightGray, Color.darkGray, e:fin())
		Fill.circle(e.x + x, e.y + y, size / 2)
	end)
end

function renderers.lava(e: any)
	Angles.randLenVectors(e.id, 3, 1 + e:fin() * 10, function(x: number, y: number)
		local size = e:fslope() * 4
		Draw.color(Color.orange, Color.gray, e:fin())
		Fill.circle(e.x + x, e.y + y, size / 2)
	end)
end

function renderers.dooropen(e: any)
	Lines.stroke(e:fout() * 1.6)
	Lines.square(e.x, e.y, e.rotation * tilesize / 2 + e:fin() * 2)
end

function renderers.doorclose(e: any)
	Lines.stroke(e:fout() * 1.6)
	Lines.square(e.x, e.y, e.rotation * tilesize / 2 + e:fout() * 2)
end

function renderers.dooropenlarge(e: any)
	Lines.stroke(e:fout() * 1.6)
	Lines.square(e.x, e.y, tilesize + e:fin() * 2)
end

function renderers.doorcloselarge(e: any)
	Lines.stroke(e:fout() * 1.6)
	Lines.square(e.x, e.y, tilesize + e:fout() * 2)
end

function renderers.generate(e: any)
	Draw.color(Color.orange, Color.yellow, e:fin())
	Lines.stroke(1)
	Lines.spikes(e.x, e.y, e:fin() * 5, 2, 8)
end

function renderers.mineWallSmall(e: any)
	Draw.color(e.color, Color.darkGray, e:fin())
	Angles.randLenVectors(e.id, 2, e:fin() * 6, function(x: number, y: number)
		Fill.circle(e.x + x, e.y + y, e:fout() + 0.5)
	end)
end

function renderers.mineSmall(e: any)
	Draw.color(e.color, Color.lightGray, e:fin())
	Angles.randLenVectors(e.id, 3, e:fin() * 5, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() + 0.5, 45)
	end)
end

function renderers.mine(e: any)
	Draw.color(e.color, Color.lightGray, e:fin())
	Angles.randLenVectors(e.id, 6, 3 + e:fin() * 6, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2, 45)
	end)
end

function renderers.mineBig(e: any)
	Draw.color(e.color, Color.lightGray, e:fin())
	Angles.randLenVectors(e.id, 6, 4 + e:fin() * 8, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2 + 0.2, 45)
	end)
end

function renderers.mineHuge(e: any)
	Draw.color(e.color, Color.lightGray, e:fin())
	Angles.randLenVectors(e.id, 8, 5 + e:fin() * 10, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2 + 0.5, 45)
	end)
end

function renderers.mineImpact(e: any)
	Draw.color(e.color, Color.lightGray, e:fin())
	Angles.randLenVectors(e.id, 12, 5 + e:finpow() * 22, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2.5 + 0.5, 45)
	end)
end

function renderers.mineImpactWave(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 1.5)
	Angles.randLenVectors(e.id, 12, 4 + e:finpow() * e.rotation, function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fout() * 5 + 1)
	end)
	e:scaled(30, function(b: any)
		Lines.stroke(5 * b:fout())
		Lines.circle(e.x, e.y, b:finpow() * 28)
	end)
end

function renderers.payloadReceive(e: any)
	Draw.color(Color.white, Pal.accent, e:fin())
	Angles.randLenVectors(e.id, 12, 7 + e:fin() * 13, function(x: number, y: number)
		Fill.square(e.x + x, e.y + y, e:fout() * 2.1 + 0.5, 45)
	end)
end

function renderers.teleportActivate(e: any)
	Draw.color(e.color)
	e:scaled(8, function(e2: any)
		Lines.stroke(e2:fout() * 4)
		Lines.circle(e2.x, e2.y, 4 + e2:fin() * 27)
	end)
	Lines.stroke(e:fout() * 2)
	Angles.randLenVectors(e.id, 30, 4 + 40 * e:fin(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fin() * 4 + 1)
	end)
end

function renderers.teleport(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fin() * 2)
	Lines.circle(e.x, e.y, 7 + e:fout() * 8)
	Angles.randLenVectors(e.id, 20, 6 + 20 * e:fout(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fin() * 4 + 1)
	end)
end

function renderers.teleportOut(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 7 + e:fin() * 8)
	Angles.randLenVectors(e.id, 20, 4 + 20 * e:fin(), function(x: number, y: number)
		Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), e:fslope() * 4 + 1)
	end)
end

function renderers.ripple(e: any)
	e.lifetime = 30 * e.rotation
	Draw.color(Tmp.c1:set(e.color):mul(1.5))
	Lines.stroke(e:fout() * 1.4)
	Lines.circle(e.x, e.y, (2 + e:fin() * 4) * e.rotation)
end

function renderers.bubble(e: any)
	Draw.color(Tmp.c1:set(e.color):shiftValue(0.1))
	Lines.stroke(e:fout() + 0.2)
	Angles.randLenVectors(e.id, 2, e.rotation * 0.9, function(x: number, y: number)
		Lines.circle(e.x + x, e.y + y, 1 + e:fin() * 3)
	end)
end

function renderers.launchAccelerator(e: any)
	Draw.color(Pal.accent)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * 160)
end

function renderers.launch(e: any)
	Draw.color(Pal.command)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, 4 + e:finpow() * 120)
end

function renderers.launchPod(e: any)
	Draw.color(Pal.engine)
	e:scaled(25, function(f: any)
		Lines.stroke(f:fout() * 2)
		Lines.circle(e.x, e.y, 4 + f:finpow() * 30)
	end)
	Lines.stroke(e:fout() * 2)
	Angles.randLenVectors(e.id, 24, e:finpow() * 50, function(x: number, y: number)
		local ang = Mathf.angle(x, y)
		Lines.lineAngle(e.x + x, e.y + y, ang, e:fout() * 4 + 1)
	end)
end

function renderers.healWaveMend(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout() * 2)
	Lines.circle(e.x, e.y, e:finpow() * e.rotation)
end

function renderers.overdriveWave(e: any)
	Draw.color(e.color)
	Lines.stroke(e:fout())
	Lines.circle(e.x, e.y, e:finpow() * e.rotation)
end

function renderers.healBlock(e: any)
	Draw.color(Pal.heal)
	Lines.stroke(2 * e:fout() + 0.5)
	Lines.square(e.x, e.y, 1 + (e:fin() * e.rotation * tilesize / 2 - 1))
end

function renderers.healBlockFull(e: any)
	local block = e.data
	if not (classes().Block.instanceOf(block)) then
		return
	end
	Draw.mixcol(e.color, 1)
	Draw.alpha(e:fout())
	Draw.rect(block.fullIcon, e.x, e.y)
end

function renderers.rotateBlock(e: any)
	Draw.color(Pal.accent)
	Draw.alpha(e:fout() * 1)
	Fill.square(e.x, e.y, e.rotation * tilesize / 2)
end

function renderers.lightBlock(e: any)
	Draw.color(e.color)
	Draw.alpha(e:fout() * 1)
	Fill.square(e.x, e.y, e.rotation * tilesize / 2)
end

function renderers.overdriveBlockFull(e: any)
	Draw.color(e.color)
	Draw.alpha(e:fslope() * 0.4)
	Fill.square(e.x, e.y, e.rotation * tilesize)
end

function renderers.shieldBreak(e: any)
	Draw.color(e.color)
	Lines.stroke(3 * e:fout())
	local sides = if classes().ForceProjector.instanceOf(e.data)
		then e.data.sides
		else if classes().ForceFieldAbility.instanceOf(e.data) then e.data.sides else 6
	local rotation = if classes().ForceProjector.instanceOf(e.data)
		then e.data.shieldRotation
		else if classes().ForceFieldAbility.instanceOf(e.data) then e.data.rotation else 6
	Lines.poly(e.x, e.y, sides, e.rotation + e:fin(), rotation)
end

function renderers.arcShieldBreak(e: any)
	Lines.stroke(3 * e:fout(), e.color)
	if EntityProcess.is(e.data, "UnitComp") then
		local u = e.data
		local ab = Structs.find(u.abilities, function(a: any)
			return classes().ShieldArcAbility.instanceOf(a)
		end)
		if ab ~= nil then
			local pos = Tmp.v1:set(ab.x, ab.y):rotate(u.rotation - 90):add(u)
			Lines.arc(
				pos.x,
				pos.y,
				ab.radius + ab.width / 2,
				ab.angle / 360,
				u.rotation + ab.angleOffset - ab.angle / 2
			)
			Lines.arc(
				pos.x,
				pos.y,
				ab.radius - ab.width / 2,
				ab.angle / 360,
				u.rotation + ab.angleOffset - ab.angle / 2
			)
			for _, i in Mathf.signs do
				local px = pos.x
					+ Angles.trnsx(u.rotation + ab.angleOffset - ab.angle / 2 * i, ab.radius + ab.width / 2)
				local py = pos.y
					+ Angles.trnsy(u.rotation + ab.angleOffset - ab.angle / 2 * i, ab.radius + ab.width / 2)
				local px1 = pos.x
					+ Angles.trnsx(u.rotation + ab.angleOffset - ab.angle / 2 * i, ab.radius - ab.width / 2)
				local py1 = pos.y
					+ Angles.trnsy(u.rotation + ab.angleOffset - ab.angle / 2 * i, ab.radius - ab.width / 2)
				Lines.line(px, py, px1, py1)
			end
		end
	end
end

function renderers.coreLandDust(e: any)
	Draw.color(e.color, e:fout(0.1))
	rand:setSeed(e.id)
	Tmp.v1:trns(e.rotation, e:finpow() * 90 * rand:random(0.2, 1))
	Fill.circle(e.x + Tmp.v1.x, e.y + Tmp.v1.y, 8 * rand:random(0.6, 1) * e:fout(0.2))
end

function renderers.podLandDust(e: any)
	Draw.color(e.color, e:fout(0.1))
	rand:setSeed(e.id)
	Tmp.v1:trns(e.rotation, e:finpow() * 35 * rand:random(0.2, 1))
	Fill.circle(e.x + Tmp.v1.x, e.y + Tmp.v1.y, 5 * rand:random(0.6, 1) * e:fout(0.2))
end

function renderers.unitShieldBreak(e: any)
	local unit = e.data
	if not (EntityProcess.is(unit, "UnitComp")) then
		return
	end
	local radius = unit.hitSize * 1.3
	e:scaled(16, function(c: any)
		Draw.color(e.color, 0.9)
		Lines.stroke(c:fout() * 2 + 0.1)
		Angles.randLenVectors(
			e.id,
			Num.toInt(radius * 1.2),
			radius / 2 + c:finpow() * radius * 1.25,
			function(x: number, y: number)
				Lines.lineAngle(c.x + x, c.y + y, Mathf.angle(x, y), c:fout() * 5 + 1)
			end
		)
	end)
	Draw.color(e.color, e:fout() * 0.9)
	Lines.stroke(e:fout())
	Lines.circle(e.x, e.y, radius)
end

function renderers.chainLightning(e: any)
	local p = e.data
	if not (isPosition(p)) then
		return
	end
	local tx = p:getX()
	local ty = p:getY()
	local dst = Mathf.dst(e.x, e.y, tx, ty)
	Tmp.v1:set(p):sub(e.x, e.y):nor()
	local normx = Tmp.v1.x
	local normy = Tmp.v1.y
	local range = 6
	local links = Mathf.ceil(dst / range)
	local spacing = dst / links
	Lines.stroke(2.5 * e:fout())
	Draw.color(Color.white, e.color, e:fin())
	Lines.beginLine()
	Lines.linePoint(e.x, e.y)
	rand:setSeed(e.id)
	for i = 0, links - 1 do
		local nx: number
		local ny: number
		if i == links - 1 then
			nx = tx
			ny = ty
		else
			local len = (i + 1) * spacing
			Tmp.v1:setToRandomDirection(rand):scl(range / 2)
			nx = e.x + normx * len + Tmp.v1.x
			ny = e.y + normy * len + Tmp.v1.y
		end
		Lines.linePoint(nx, ny)
	end
	Lines.endLine()
end

function renderers.chainEmp(e: any)
	local p = e.data
	if not (isPosition(p)) then
		return
	end
	local tx = p:getX()
	local ty = p:getY()
	local dst = Mathf.dst(e.x, e.y, tx, ty)
	Tmp.v1:set(p):sub(e.x, e.y):nor()
	local normx = Tmp.v1.x
	local normy = Tmp.v1.y
	local range = 6
	local links = Mathf.ceil(dst / range)
	local spacing = dst / links
	Lines.stroke(4 * e:fout())
	Draw.color(Color.white, e.color, e:fin())
	Lines.beginLine()
	Lines.linePoint(e.x, e.y)
	rand:setSeed(e.id)
	for i = 0, links - 1 do
		local nx: number
		local ny: number
		if i == links - 1 then
			nx = tx
			ny = ty
		else
			local len = (i + 1) * spacing
			Tmp.v1:setToRandomDirection(rand):scl(range / 2)
			nx = e.x + normx * len + Tmp.v1.x
			ny = e.y + normy * len + Tmp.v1.y
		end
		Lines.linePoint(nx, ny)
	end
	Lines.endLine()
end

function renderers.legDestroy(e: any)
	local data = e.data
	if not (LegDestroyData.instanceOf(data)) then
		return
	end
	rand:setSeed(e.id)
	e.lifetime = rand:random(70, 130)
	Tmp.v1:trns(rand:random(360), rand:random(data.region.width / 8) * e:finpow())
	local ox = Tmp.v1.x
	local oy = Tmp.v1.y
	Draw.alpha(e:foutpowdown())
	Lines.stroke(data.region.height * Draw.sclField)
	Lines.line(data.region, data.a.x + ox, data.a.y + oy, data.b.x + ox, data.b.y + oy, false)
end

function renderers.debugLine(e: any)
	local vec = e.data
	if not (type(vec) == "table" and getmetatable(vec) == nil) then
		return
	end
	Draw.color(e.color)
	Lines.stroke(2)
	if #vec == 2 then
		Lines.line(vec[1].x, vec[1].y, vec[2].x, vec[2].y)
	else
		Lines.beginLine()
		for _, point in vec do
			Lines.linePoint(point.x, point.y)
		end
		Lines.endLine()
	end
	Draw.reset()
end

function renderers.debugRect(e: any)
	local rect = e.data
	if not (type(rect) == "table" and getmetatable(rect) == Rect) then
		return
	end
	Draw.color(e.color)
	Lines.stroke(2)
	Lines.rect(rect)
	Draw.reset()
end

local loaded = false

-- Builds every effect into Fx's fields. Runs on require, and ContentLoader.createBaseContent calls it where Fx's
-- class loads upstream: before StatusEffects.load, whose field initializers read Fx.none.
function Fx.load()
	if loaded then
		return
	end
	loaded = true
	ContentData.loadEffects(Fx)
end

Fx.load()

return Fx
