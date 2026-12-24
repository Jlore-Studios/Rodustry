--!strict
-- Rodustry: original file (GPL-3.0).
-- EffectsDialog against upstream's: the "effects" case of tools/extract/VectorsSystemsDialogs.java, and the size it finds
-- for each of Fx's effects.
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local logicdialogs = require("../../../logicdialogs")
local screens = require("../../../screens")
local Block = require("../../../../src/core/world/Block")
local Core = require("../../../../src/core/arc/Core") :: any
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local Effect = require("../../../../src/core/entities/Effect")
local EffectsDialog = require("../../../../src/core/ui/dialogs/EffectsDialog")
local Fill = require("../../../../src/core/arc/graphics/g2d/Fill")
local FireComp = require("../../../../src/core/entities/comp/FireComp")
local Fx = require("../../../../src/core/content/Fx") :: any
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local LightRenderer = require("../../../../src/core/graphics/LightRenderer")
local LogicFx = require("../../../../src/core/logic/LogicFx")
local ParticleEffect = require("../../../../src/core/entities/effect/ParticleEffect") :: any
local Scene = require("../../../../src/core/arc/scene/Scene")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Stack = require("../../../../src/core/arc/scene/ui/layout/Stack")
local Tex = require("../../../../src/core/gen/Tex")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars") :: any
local VisibilityEvent = require("../../../../src/core/arc/scene/event/VisibilityEvent")

local EffectEntry = LogicFx.EffectEntry

local function unmeasured()
	for _, entry in LogicFx.entries() do
		if entry.nameField ~= "blockFall" then
			entry.boundsField = -1
		end
	end
end

-- What the effects ask of the renderer, which a headless game has none of.
local function renderer(): any
	local bubbles = {}
	for i = 0, 15 do
		bubbles[i + 1] = Core.atlas:find(`bubble-{i}`)
	end
	return { bubbles = bubbles, lights = LightRenderer.new(), animateShields = false }
end

local function cell(v: number): any
	return dialogs.nth(Stack, v + 1)
end

-- Makes an effect of the test's own, which doesn't join the game's.
local function own(make: () -> any): any
	local all = #Effect.all
	local made = make()
	for i = #Effect.all, all + 1, -1 do
		Effect.all[i] = nil
	end
	return made
end

local function effect(draws: (any) -> ()): any
	return own(function()
		return Effect.new(20, draws)
	end)
end

return keep({ Core, Vars, Time }, {
	["it draws the effects, and gives the one that's clicked, as upstream does"] = function()
		logicdialogs.content()
		unmeasured()
		local sizes = {}
		for _, step in logicdialogs.vectors().cases.effects do
			if step[1] == "sizes" then
				table.insert(sizes, string.sub(step[5], 1, -2))
			end
		end
		local batch: any = nil
		logicdialogs.play("effects", function()
			batch = Core.batch
			Vars.renderer = renderer()
			-- one that init() readies
			local particles = own(ParticleEffect.new)
			particles.length = 21
			particles.sizeFrom = 3
			particles.sizeTo = 5
			local some = Seq.with(
				EffectEntry.new(Fx.none):name("none"),
				EffectEntry.new(Fx.blockCrash):name("a"):data(Block),
				EffectEntry.new(Fx.rotateBlock):name("b"):data(Block),
				EffectEntry.new(effect(function(e: any)
					e.lifetime = 7
					Draw.color(e.color)
					Fill.square(e.x + e.time, e.y, 5 + e.id, 30)
				end)):name("warn"),
				EffectEntry.new(Fx.explosion):name("c"):bounds(33),
				EffectEntry.new(effect(function(_e: any)
					Fill.crect(3, -9, 4, 2)
				end)):name("cab"),
				EffectEntry.new(particles):name("bb")
			)
			dialogs.all = { EffectsDialog.new(), EffectsDialog.new(some) }
		end, {
			pick = function(v)
				dialogs.all[v + 1]:showCons(function(entry: any)
					dialogs.tell(entry.nameField)
				end)
			end,
			cell = function(v)
				cell(v):fireClick()
			end,
			enter = function(v)
				screens.pointer(cell(v), InputEvent.InputEventType.enter)
			end,
			leaves = function(v)
				screens.pointer(cell(v), InputEvent.InputEventType.exit)
			end,
			sizes = function(v)
				local got = {}
				for _, entry in dialogs.all[v + 1].entries do
					table.insert(got, `{entry.nameField} {screens.bits(entry.boundsField)}`)
				end
				-- a hair apart is the same
				local want = table.remove(sizes, 1) :: string
				screens.same(table.concat(got, " "), want, "sizes")
				dialogs.tell(want)
			end,
			throws = function()
				dialogs.all = {
					EffectsDialog.new(Seq.with(EffectEntry.new(effect(function(_e: any)
						Fill.square(3, 4, 5)
						error("IllegalStateException: abc", 0)
					end)):name("abc"))),
				}
			end,
			batch = function()
				dialogs.tell(tostring(Core.batch == batch))
				Core.batch = batch
			end,
		})
		unmeasured()
	end,

	["later: the list is made when it is shown, and is the one that it would have been"] = function()
		logicdialogs.content()
		unmeasured()
		screens.hosted(logicdialogs.vectors(), function()
			local batch = Core.batch
			Core.scene = Scene.new()
			Tex.loadStyles()
			Vars.renderer = renderer()
			local function some(): any
				return Seq.with(
					EffectEntry.new(Fx.explosion):name("a"),
					EffectEntry.new(Fx.none):name("none"),
					EffectEntry.new(Fx.blockCrash):name("b"):data(Block)
				)
			end
			local function cells(dialog: any): number
				local count = 0
				local function walk(element: any)
					count += if getmetatable(element) == Stack then 1 else 0
					for _, child in if element.children ~= nil then element.children else {} do
						walk(child)
					end
				end
				walk(dialog.cont)
				return count
			end
			local at_once = EffectsDialog.new(some())
			local ok, message = pcall(function()
				EffectsDialog.later = true
				local late = EffectsDialog.new(some())
				assert.equal(cells(late), 0, "nobody has seen it")
				assert.equal(late.entries:get(0).boundsField, -1, "nor measured one")
				late:fire(VisibilityEvent.new(false))
				assert.equal(cells(at_once) > 0, true)
				assert.equal(cells(late), cells(at_once))
				for i = 0, 2 do
					assert.equal(late.entries:get(i).boundsField, at_once.entries:get(i).boundsField)
				end
			end)
			EffectsDialog.later = false
			Core.batch = batch
			if not ok then
				error(message, 0)
			end
		end, {})
		unmeasured()
	end,

	["it finds each of Fx's effects as big as upstream does"] = function()
		logicdialogs.content()
		local got: { { string } } = {}
		local vectors = logicdialogs.vectors()
		screens.hosted(vectors, function()
			local batch = Core.batch
			Core.scene = Scene.new()
			Tex.loadStyles()
			Vars.renderer = renderer()
			table.clear(FireComp.regions)
			for _, entry in EffectsDialog.withAllEffects().entries do
				table.insert(got, { entry.nameField, screens.bits(entry.boundsField) })
			end
			Core.batch = batch
		end, {})
		for i, want in vectors.sizes do
			assert.equal(got[i] and got[i][1], want[1], `effect {i - 1}`)
			screens.same(got[i][2], want[2], want[1])
		end
		assert.equal(#got, #vectors.sizes)
	end,
})
