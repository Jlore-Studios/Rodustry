--!strict
-- Rodustry: original file (GPL-3.0).
-- The content effects (src/core/content/Fx.luau and the classes that make their own) against what upstream's drew:
-- every effect at three moments of its life, with no data and with each kind that changes it, then what creating each
-- adds to the world, by effects.json (tools/extract/VectorsView.java).
local Icon = require("../../../src/core/gen/Icon")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local assert = require("../../assert")
local Blocks = require("../../../src/core/content/Blocks")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentData = require("../../../src/core/content/ContentData")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local effects = require("../../effects")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local ForceFieldAbility = require("../../../src/core/entities/abilities/ForceFieldAbility")
local Groups = require("../../../src/core/gen/Groups")
local Items = require("../../../src/core/content/Items")
local json = require("../../../tools/json")
local LegDestroyData = require("../../../src/core/entities/LegDestroyData")
local Num = require("../../../src/core/java/Num")
local PayloadMassDriver = require("../../../src/core/world/blocks/payloads/PayloadMassDriver")
local PosComp = require("../../../src/core/entities/comp/PosComp")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local RotComp = require("../../../src/core/entities/comp/RotComp")
local Seq = require("../../../src/core/arc/struct/Seq")
local ShieldArcAbility = require("../../../src/core/entities/abilities/ShieldArcAbility")
local Time = require("../../../src/core/arc/util/Time")
local Trail = require("../../../src/core/graphics/Trail")
local UnitAssembler = require("../../../src/core/world/blocks/units/UnitAssembler")
local UnitTypes = require("../../../src/core/content/UnitTypes")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/effects.json"))

-- Units come with the units lane: stand-ins of the components, by their names, with what the effects read.
local UnitComp = { component = { name = "UnitComp", depends = { PosComp, RotComp } :: { any } } }
local BlockUnitComp = { component = { name = "BlockUnitComp", depends = { UnitComp } :: { any } } }
local TestUnit = EntityProcess.define({ name = "TestUnit", value = { UnitComp }, excludeGroups = { "all" } })
local TestBlockUnit =
	EntityProcess.define({ name = "TestBlockUnit", value = { BlockUnitComp }, excludeGroups = { "all" } })

local function vec(x: number, y: number): Vec2.Vec2
	return Vec2.new(x, y)
end

-- VectorsView.payload: draws a plain square where it is.
local function payload(): any
	local at = { 0, 0, 0 }
	return {
		set = function(_self: any, x: number, y: number, rotation: number)
			at = { x, y, rotation }
		end,
		draw = function(_self: any)
			Draw.rect("plain", at[1], at[2], at[3])
		end,
	}
end

local function unit(kind: string): any
	local u: any = if kind == "unit" then TestUnit.create() else TestBlockUnit.create()
	u.type = if kind == "unit" then UnitTypes.dagger else UnitTypes.block
	if kind == "blockUnit" then
		local build = { block = Blocks.ripple }
		u.tile = function(): any
			return build
		end
	end
	u:set(-6, 9)
	u.rotation = 72
	u.hitSize = 13
	local ab = ShieldArcAbility.new()
	ab.radius, ab.width, ab.angle, ab.angleOffset, ab.x, ab.y = 31, 5, 85, 12, 2, -3
	u.abilities = { ab }
	return u
end

-- VectorsView.data: the data an effect is given, by kind.
local makers: { [string]: () -> any } = {
	none = function()
		return nil
	end,
	position = function()
		return vec(41, -17)
	end,
	block = function()
		return Blocks.ripple
	end,
	trail = function()
		local trail = Trail.new(6)
		for i = 0, 8 do
			trail:update(i * 3, i * i * 0.5, f32(1 + f32(i * f32(0.1))))
		end
		return trail
	end,
	unitType = function()
		return UnitTypes.dagger
	end,
	unit = function()
		return unit("unit")
	end,
	blockUnit = function()
		return unit("blockUnit")
	end,
	list = function()
		return Seq.with(vec(1, 2), vec(9, -4), vec(20, 11))
	end,
	yeet = function()
		return UnitAssembler.YeetData.new(vec(33, 21), Blocks.ripple)
	end,
	region = function()
		return Core.atlas:find("wide")
	end,
	item = function()
		return Items.copper
	end,
	float = function()
		return 33
	end,
	projector = function()
		local f = Blocks.forceProjector
		f.sides = 5
		f.shieldRotation = 21
		return f
	end,
	shield = function()
		local a = ForceFieldAbility.new(1, 1, 1, 1)
		a.sides = 8
		a.rotation = 17
		return a
	end,
	leg = function()
		return LegDestroyData.new(vec(3, 4), vec(15, -9), Core.atlas:find("wide"))
	end,
	line = function()
		return { vec(1, 2), vec(9, -4) }
	end,
	lines = function()
		return { vec(1, 2), vec(9, -4), vec(20, 11) }
	end,
	rect = function()
		return Rect.new(3, 4, 20, 11)
	end,
	driver = function()
		return PayloadMassDriver.PayloadMassDriverData.new(3, 4, 60, -22, payload())
	end,
}

-- What the port can't draw yet, by why it errors.
local PENDING: { [string]: string } = {
	["Fx.fireRemove"] = "Fx: not yet ported (FireComp)",
}

-- What the tests write to and other specs share: drawing raises an effect's clip, and the makers and setup() set fields
-- of the content. Each with a copy of its fields from before.
local shared: { [any]: any } = {}

local function share(object: any)
	shared[object] = table.clone(object)
end

local function putBack()
	for object, before in shared do
		for field in table.clone(object) do
			if before[field] == nil then
				object[field] = nil
			end
		end
		for field, value in before do
			object[field] = value
		end
	end
	table.clear(shared)
end

-- Upstream's content, initialized, with the icons VectorsView.effects gives it, and a renderer. Returns the list.
local function setup(): any
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local list = drawn.setupRenderer()
	share(Icon)
	for _, effect in ContentData.effects() do
		share(effect)
	end
	for _, content: any in
		{ Blocks.ripple, Blocks.duo, Blocks.forceProjector, UnitTypes.dagger, UnitTypes.block, Items.copper }
	do
		share(content)
	end
	Blocks.ripple.fullIcon = Core.atlas:find("plain")
	Blocks.duo.fullIcon = Core.atlas:find("wide")
	UnitTypes.dagger.fullIcon = Core.atlas:find("half")
	UnitTypes.block.fullIcon = Core.atlas:find("wide")
	Items.copper.fullIcon = Core.atlas:find("half")
	Icon.warning = TextureRegionDrawable.new(Core.atlas:find("plain"))
	Icon.cancel = TextureRegionDrawable.new(Core.atlas:find("wide"))
	Time.time = 37.5
	Time.delta = 1.25
	return list
end

local function teardown(time: number, delta: number)
	drawn.teardownRenderer()
	putBack()
	Time.time = time
	Time.delta = delta
end

-- VectorsView.entities: the effects in the world.
local function entities(): { { number } }
	local out = {}
	for _, s in Groups.effect do
		table.insert(out, {
			s.effect.id,
			s.x,
			s.y,
			s.rotation,
			bit32.band(Num.floatToRawIntBits(s.color:toFloatBits()), 0xffffffff),
			s.lifetime,
			s.effect.clip,
		})
	end
	return out
end

local function name(effect: any): string
	for key, value in require("../../../src/core/content/Fx") :: any do
		if value == effect then
			return `Fx.{key}`
		end
	end
	return `effect {effect.id}`
end

return {
	["every content effect draws what Java's does"] = function()
		local time, delta = Time.time, Time.delta
		local list = setup()
		local all = ContentData.effects()
		-- The last is the tread effect of the unit type BuildTurret's init makes, which the port has yet to do
		-- (port/content-pending.json); it is compared too once it is there.
		assert.truthy(#all == #vectors or #all == #vectors - 1, `{#all} effects, Java {#vectors}`)
		local failures = {}
		for i, entry in vectors do
			local effect = all[i]
			if effect == nil then
				continue
			end
			local pending = PENDING[name(effect)]
			for n, case in entry.cases do
				if pending ~= nil then
					local drew, message = pcall(function()
						effect:render(0, Color.new(), 1, effect.lifetime, 0, 3, 5, makers[case.data]())
					end)
					if drew or string.find(tostring(message), pending, 1, true) == nil then
						table.insert(failures, `{name(effect)} should error {pending}: {message}`)
					end
					continue
				end
				local ok, difference = pcall(effects.difference, list, effect, case, makers[case.data]())
				if case.throws then
					table.insert(failures, `{name(effect)}: Java throws`)
				elseif not ok or difference ~= nil then
					table.insert(failures, `{name(effect)}, case {n} ({case.data}): {difference}`)
					break
				end
			end
		end
		teardown(time, delta)
		assert.none(failures, "differ from Java")
	end,

	["creating every content effect adds what Java's does, at once and after its delays"] = function()
		local time, delta = Time.time, Time.delta
		setup()
		local all = ContentData.effects()
		local failures = {}
		for i, entry in vectors do
			local effect = all[i]
			if effect == nil then
				continue
			end
			Groups.clear()
			Time.clear()
			effect:at(10, 20, 30, Color.new(0.5, 0.25, 0.75, 1), vec(1, 1))
			local first = entities()
			Time.delta = 1000
			Time.update()
			for step, got in { first, entities() } do
				local want = entry.created[step]
				local same = #got == #want
				for k, row in want do
					for c, value in row do
						same = same and got[k] ~= nil and drawn.near(got[k][c], value)
					end
				end
				if not same then
					local shown = {}
					for k, row in got do
						shown[k] = table.concat(row, " ")
					end
					table.insert(failures, `{name(effect)}, step {step}: {table.concat(shown, "; ")}`)
					break
				end
			end
		end
		Groups.clear()
		Time.clear()
		teardown(time, delta)
		assert.none(failures, "differ from Java")
	end,
}
