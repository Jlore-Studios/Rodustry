--!strict
-- Rodustry: original file (GPL-3.0).
-- What the bullets lane's entities draw, against what upstream's drew (bullets-drawn.json, by
-- tools/extract/VectorsBullets.java into VectorsView's recorder): each kind of bullet with random fields at three moments
-- of its life with its trail, parts and light, fires, puddles, and the effect a client shows on a unit with a status.

local assert = require("../../assert")
local Attribute = require("../../../src/core/world/meta/Attribute")
local Bullet: any = require("../../../src/core/entities/Bullet")
local bullets = require("../../bullets")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local DrawPart: any = require("../../../src/core/entities/part/DrawPart")
local drawn = require("../../drawn")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local Fire: any = require("../../../src/core/entities/Fire")
local Fx = require("../../../src/core/content/Fx")
local Interp: any = require("../../../src/core/arc/math/Interp")
local keep = require("../../keep")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Lines = require("../../../src/core/arc/graphics/g2d/Lines")
local Num = require("../../../src/core/java/Num")
local Puddle: any = require("../../../src/core/entities/Puddle")
local StatusEffect = require("../../../src/core/type/StatusEffect")
local Team = require("../../../src/core/game/Team")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local float = bullets.float
local f32 = Num.f32

-- VectorsBullets.sprites
local SPRITES =
	{ { "shot", 20, 26 }, { "shot-back", 24, 30 }, { "shot-end", 18, 22 }, { "laser", 1, 48 }, { "laser-end", 72, 72 } }

local BULLET = "../../../src/core/entities/bullet/"

local function addSprite(name: string, width: number, height: number)
	Core.atlas:addRegion(name, Texture.new(name, width, height), 0, 0, width, height)
end

local function color(row: { number }): any
	return Color.new(float(row[1]), float(row[2]), float(row[3]), float(row[4]))
end

local function setFields(on: any, rows: { any })
	for _, row in rows do
		local kind, name, value = row[1], row[2], row[3]
		if kind == "f" then
			on[name] = float(value)
		elseif kind == "b" then
			on[name] = value == 1
		elseif kind == "color" then
			on[name] = color(value)
		elseif kind == "colors" then
			local colors = {}
			for i, c in value do
				colors[i] = color(c)
			end
			on[name] = colors
		elseif kind == "interp" then
			on[name] = Interp[value]
		else
			on[name] = value
		end
	end
end

-- A world and a renderer, lit, as VectorsBullets.litWorld makes them.
local function litWorld(): any
	bullets.emptyWorld(16, 16)
	local list = drawn.setupRenderer()
	for _, s: any in SPRITES do
		addSprite(s[1], s[2], s[3])
	end
	return list
end

-- Runs with a renderer, and takes it away again even if the run fails.
local function rendered(run: () -> ()): () -> ()
	return bullets.headless(function()
		local time, delta, player = Time.time, Time.delta, Vars.player
		local ok, err = xpcall(run, function(e: any)
			return `{e}\n{debug.traceback()}`
		end)
		Vars.headless = true
		Vars.player = player
		drawn.teardownRenderer()
		Time.time, Time.delta = time, delta
		if not ok then
			error(err, 0)
		end
	end)
end

local function difference(list: any, entity: any, want: any): string?
	list:begin()
	Draw.reset()
	Draw.z(want.z or 0)
	entity:draw()
	local left =
		{ Num.int32(Draw.getColor():rgba()), Num.int32(Draw.getMixColor():rgba()), bullets.bits(Lines.getStroke()) }
	Draw.reset()
	list:finish()
	local found = drawn.difference(list, want.drawn)
	if found == nil and table.concat(left, " ") ~= table.concat(want.left, " ") then
		found = `it leaves {table.concat(left, " ")} for the next, not {table.concat(want.left, " ")}`
	end
	-- the lights go even after a difference, so they don't end up in the next one
	list:begin()
	drawn.lights()
	list:finish()
	if found ~= nil then
		return found
	end
	found = drawn.difference(list, want.lights, true)
	return if found ~= nil then `lights: {found}` else nil
end

-- VectorsBullets.ShownPart
local ShownPart: any = setmetatable({}, DrawPart)
ShownPart.__index = ShownPart

function ShownPart.draw(_self: any, p: any)
	Fill.square(
		p.x + p.life,
		p.y + p.warmup,
		1 + p.warmup + p.reload + p.smoothReload + p.heat + p.recoil + p.charge,
		p.rotation
	)
end

function ShownPart.load(self: any, name: string?)
	assert.equal(name, nil)
	self.loads += 1
end

return keep({}, {
	["each kind of bullet draws what Java's does"] = rendered(function()
		local failures = {}
		for c, case in bullets.vectors("drawn").bullets do
			local list = litWorld()
			Vars.state.envAttrs:set(Attribute.heat, float(case.heat[1]))
			local liquid = Vars.content:liquid(case.liquid)
			local kind = (require :: any)(BULLET .. case.kind)
			local type_ = kind.new(if case.kind == "LiquidBulletType" then liquid else nil)
			setFields(type_, case.type)
			local with = case.with
			local part: any = nil
			if with[1] == 1 then
				part = setmetatable({ loads = 0, turretShading = true }, ShownPart)
				type_.parts:add(part)
			end
			type_:load()
			if part ~= nil then
				assert.equal({ part.loads, part.turretShading } :: { any }, { 1, false } :: { any })
			end
			if with[2] == 1 then
				bullets.addBuild(Vars.content:block("plastanium-wall"), Team.crux, 12, 8, 100)
			end
			local b = Bullet.create()
			b.type, b.id, b.team = type_, with[3], Team.sharded
			b.lifetime, type_.lifetime = float(with[7]), float(with[8])
			b:set(float(with[4]), float(with[5]))
			b:initVel(float(with[6]), 1)
			b.fdata, b.aimX, b.aimY = float(with[9]), float(with[10]), float(with[11])
			b.data = if with[12] == 1 then Vec2.new(b.aimX, b.aimY) elseif with[12] == 2 then liquid else nil
			Time.delta = 1.25
			for m, moment in case.moments do
				b.time, Time.time = float(moment.at[1]), float(moment.at[2])
				Vars.headless = false
				for _ = 1, 4 do
					b:set(f32(b.x + 2.5), f32(b.y + 1.5))
					b.aimX = f32(b.aimX + 1.5)
					type_:updateTrail(b)
				end
				Vars.headless = true
				local found = difference(list, b, moment)
				if found ~= nil then
					table.insert(failures, `case {c} ({case.kind}), moment {m}: {found}`)
					break
				end
			end
		end
		assert.none(failures, "differ from Java")
	end),

	["a fire draws the frame it is at"] = rendered(function()
		local list = litWorld()
		for i = 0, 39 do
			addSprite("fire" .. i, 8 + i, 9)
		end
		for c, case in bullets.vectors("drawn").fires do
			local fire, with = Fire.create(), case.with
			fire.animation, fire.warmup = float(with[1]), float(with[2])
			fire:set(float(with[3]), float(with[4]))
			Time.time = float(with[5])
			assert.equal(difference(list, fire, case), nil, `case {c}`)
		end
	end),

	["a puddle draws its liquid"] = rendered(function()
		for c, case in bullets.vectors("drawn").puddles do
			local list, with = litWorld(), case.with
			local tile = bullets.setTile(
				5,
				6,
				if with[2] == 1 then "shallow-water" else "stone",
				if with[3] == 1 then "stone-wall" else "air"
			)
			if with[3] == 2 then
				bullets.addBuild(Vars.content:block("copper-wall"), Team.crux, 5, 6, 100)
			end
			local puddle = Puddle.create()
			puddle.liquid, puddle.tile = Vars.content:liquid(with[1]), tile
			puddle.id, puddle.amount = with[4], float(with[5])
			puddle:set(float(with[6]), float(with[7]))
			Time.time = float(with[8])
			assert.equal(difference(list, puddle, case), nil, `case {c} ({with[1]})`)
		end
	end),

	["a client shows a status on the unit that has it"] = rendered(function()
		for c, row in bullets.vectors("drawn").statuses do
			bullets.emptyWorld(16, 16)
			local unit =
				bullets.addUnit(Vars.content:unit("dagger"), Team.crux, float(row[2]), float(row[3]), 0, 8, 1000)
			unit.type = Vars.content:unit(row[1])
			unit.inFogTo = function(_: any, team: any): boolean
				assert.truthy(rawequal(team, Vars.player.team))
				return false
			end
			Vars.player = { team = Team.sharded } :: any
			local effect = StatusEffect.new("shown-" .. c)
			effect.effect = if row[4] == 1 then Fx.none else bullets.loggedEffect("shown")
			effect.effectChance = float(row[5])
			effect.parentizeEffect = row[6] == 1
			effect.color = color(row[7])
			Mathf.rand:setSeed(c - 1)
			Time.delta = 1
			Vars.headless = false
			-- the vectors' effects are logged without a renderer check
			Vars.renderer = Vars.renderer or ({ enableEffects = true } :: any)
			for _ = 1, 6 do
				effect:update(unit, { damageTime = 0 })
			end
			Vars.headless = true
			assert.equal(bullets.takeLog(), row[8], `case {c}`)
			local rand: any = Mathf.rand
			assert.equal(Num.int32(bit32.bxor(rand.seed0lo, rand.seed1lo)), row[9], `case {c}: the random source`)
			-- fog
			unit.inFogTo = function(): boolean
				return true
			end
			Vars.headless = false
			for _ = 1, 6 do
				effect:update(unit, { damageTime = 0 })
			end
			Vars.headless = true
			assert.equal(#bullets.takeLog(), 0)
		end
	end),

	["a bullet under water draws with the floor's"] = rendered(function()
		litWorld()
		local later: { () -> () } = {}
		Vars.renderer.blocks = {
			floor = {
				drawUnderwater = function(_: any, run: () -> ())
					table.insert(later, run)
				end,
			},
		}
		local drew = 0
		local type_: any = (require :: any)(BULLET .. "BulletType").new()
		type_.draw = function()
			drew += 1
		end
		local b = Bullet.create()
		b.type = type_
		type_.underwater = true
		b:draw()
		assert.equal({ drew, #later }, { 0, 1 })
		later[1]()
		assert.equal(drew, 1)
		type_.underwater = false
		b:draw()
		assert.equal({ drew, #later }, { 2, 1 })
	end),
})
