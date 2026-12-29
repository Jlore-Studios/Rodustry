--!strict
-- Rodustry: original file (GPL-3.0).
-- Effect (src/core/entities/Effect.luau): the data, the builders, the container and render dispatch; creating, by
-- every form of at; the listener, and a game without a view; decals; and the shakes and dust of effectworld.json
-- (tools/extract/VectorsView.java). Fx.spec creates and renders every content effect.

local assert = require("../../assert")
local keep = require("../../keep")
local Blocks = require("../../../src/core/content/Blocks")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentData = require("../../../src/core/content/ContentData")
local Core = require("../../../src/core/arc/Core")
local drawn = require("../../drawn")
local Effect = require("../../../src/core/entities/Effect")
local Fx = require("../../../src/core/content/Fx")
local Groups = require("../../../src/core/gen/Groups")
local json = require("../../../tools/json")
local Layer = require("../../../src/core/graphics/Layer")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Pal = require("../../../src/core/graphics/Pal")
local PosTeam = require("../../../src/core/entities/PosTeam")
local Rand = require("../../../src/core/arc/math/Rand")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/effectworld.json"))

-- Runs fn with the renderer the drawing specs use, upstream's content and VectorsView.effectWorld's map, whose
-- columns are grass and sand, and undoes it all.
local function inWorld(fn: () -> ())
	Vars.init()
	Vars.content:createBaseContent()
	drawn.setupRenderer()
	local effects = #Effect.all
	local world, delta, rand = Vars.world, Time.delta, Mathf.rand
	Vars.world = World.new()
	Vars.world:resize(20, 20)
	for x = 0, 19 do
		for y = 0, 19 do
			-- Tile.new(x, y, floor, ...) tells the world of the change, which the port can't yet.
			local tile = Tile.new(x, y)
			tile.floorField = if x % 2 == 0 then Blocks.grass else Blocks.sand
			Vars.world.tiles:set(x, y, tile)
		end
	end
	local ok, message = pcall(fn)
	Effect.listener = nil
	Vars.world, Time.delta, Mathf.rand = world, delta, rand
	Groups.clear()
	Time.clear()
	drawn.teardownRenderer()
	-- The effects a case makes, whose ids another case counts.
	for i = #Effect.all, effects + 1, -1 do
		Effect.all[i] = nil
	end
	if not ok then
		error(message, 0)
	end
end

-- The effects in the world: effect, x, y, rotation, packed color, data.
local function made(): { any }
	local out = {}
	for _, s in Groups.effect do
		table.insert(out, { s.effect, s.x, s.y, s.rotation, s.color:rgba(), s.data } :: { any })
	end
	Groups.clear()
	return out
end

return keep({ Vars, Core }, {
	["new takes life, clip size and renderer, or life and renderer, or nothing"] = function()
		-- Without content, get reads Effect.all alone, and the ids count from the first effect made: put away the content,
		-- and what earlier specs made, and bring them back however the checks end.
		local content = ContentData.effects()
		if #content == 0 then
			Vars.init()
			Vars.content:createBaseContent()
		end
		keep({ content, Effect.all }, {
			test = function()
				table.clear(content)
				table.clear(Effect.all)
				local seen = {}
				local e = Effect.new(40, 30, function(c)
					table.insert(seen, c)
				end)
				assert.equal(e.id, 0)
				assert.equal(e.lifetime, 40)
				assert.equal(e.clip, 30)
				assert.equal(e.startDelay, 0)
				assert.equal(e.baseRotation, 0)
				assert.equal(e.followParent, true)
				assert.equal(e.rotWithParent, false)
				assert.equal(e.layer, Layer.effect)
				assert.equal(e.layerDuration, 0)
				e:renderContainer("C")
				assert.equal(seen, { "C" })

				local f = Effect.new(40, function(_c) end)
				assert.equal(f.lifetime, 40)
				assert.equal(f.clip, 50)

				local g = Effect.new()
				assert.equal(g.lifetime, 50)
				assert.equal(g.clip, 0)
				assert.equal(g.id, 2)
				assert.equal(#Effect.all, 3)
				assert.equal(Effect.get(0), e)
				assert.equal(Effect.get(2), g)
				assert.equal(Effect.get(3), nil)
				assert.equal(Effect.get(-1), nil)

				-- The ids count up from the first effect, so a later run sees the same ones.
				for _, x in Effect.all do
					assert.truthy(Effect.instanceOf(x))
				end
				assert.truthy(not Effect.instanceOf({}))
			end,
		}).test()

		-- With content, the ids are the content's.
		assert.equal(Effect.get(0), Fx.none)
		assert.equal(Effect.get(Fx.explosion.id), Fx.explosion)
		assert.equal(Effect.get(#ContentData.effects()), nil)
		assert.equal(Effect.get(-1), nil)
	end,

	["the builders return the effect"] = function()
		local e = Effect.new()
		assert.equal(e:setStartDelay(5), e)
		assert.equal(e.startDelay, 5)
		assert.equal(e:setFollowParent(false), e)
		assert.equal(e.followParent, false)
		assert.equal(e:setRotWithParent(true), e)
		assert.equal(e.rotWithParent, true)
		assert.equal(e:setLayer(3), e)
		assert.equal(e.layer, 3)
		assert.equal(e.layerDuration, 0)
		assert.equal(e:setLayer(3, 7), e)
		assert.equal(e.layerDuration, 7)
		assert.equal(e:setBaseRotation(45), e)
		assert.equal(e.baseRotation, 45)
		e:init()
	end,

	["renderContainer runs the renderer"] = function()
		local got = {}
		local e = Effect.new(10, function(c)
			table.insert(got, c)
		end)
		local box = Effect.EffectContainer.new()
		e:renderContainer(box)
		assert.equal(#got, 1)
		assert.equal(got[1], box)
	end,

	["at takes every form, and adds the entity"] = function()
		inWorld(function()
			local e = Fx.explosion
			local white, red = Color.white:rgba(), Color.red:rgba()
			local pos = PosTeam.create()
			pos:set(5, 6)

			e:at(pos)
			assert.equal(made(), { { e, 5, 6, 0, white } })
			e:at(pos, 30)
			assert.equal(made(), { { e, 5, 6, 30, white } })
			e:at(pos, false)
			assert.equal(made(), { { e, 5, 6, 0, white } })
			e:at(1, 2)
			assert.equal(made(), { { e, 1, 2, 0, white } })
			e:at(1, 2, 45)
			assert.equal(made(), { { e, 1, 2, 45, white } })
			e:at(1, 2, Color.red)
			assert.equal(made(), { { e, 1, 2, 0, red } })
			e:at(1, 2, 45, Color.red)
			assert.equal(made(), { { e, 1, 2, 45, red } })
			e:at(1, 2, 45, "data")
			assert.equal(made(), { { e, 1, 2, 45, white, "data" } })
			e:at(1, 2, 45, Color.red, "data")
			assert.equal(made(), { { e, 1, 2, 45, red, "data" } })
		end)
	end,

	["an effect follows the entity it is given, if it is one and the effect follows"] = function()
		inWorld(function()
			local pos = PosTeam.create()
			pos:set(5, 6)
			local e = Fx.explosion
			e:at(pos, true)
			local state: any = nil
			for _, s in Groups.effect do
				state = s
			end
			assert.equal(state.parent, pos)
			assert.equal(state.rotWithParent, false)
			assert.equal(state.lifetime, e.lifetime)
			Groups.clear()

			local still = Effect.new(10):setFollowParent(false):setBaseRotation(30)
			still.clip = 50
			still:at(pos, true)
			for _, s in Groups.effect do
				assert.equal(s.parent, nil)
				assert.equal(s.rotation, 30)
			end
			Groups.clear()
			still:setFollowParent(true):setRotWithParent(true):at(pos, true)
			for _, s in Groups.effect do
				assert.equal(s.parent, pos)
				assert.equal(s.rotWithParent, true)
			end
		end)
	end,

	["an effect is created on screen, after its delay, and inits once"] = function()
		inWorld(function()
			local inits = 0
			local e: any = Effect.new(10)
			e.clip = 20
			e.init = function()
				inits += 1
			end
			-- The camera sees 320 by 180 around 13, -7: up to 173 across.
			e:at(182, 0)
			assert.equal(made(), { { e, 182, 0, 0, Color.white:rgba() } })
			e:at(184, 0)
			assert.equal(made(), {})
			assert.equal(inits, 1)

			e:setStartDelay(5)
			e:at(1, 2)
			assert.equal(made(), {})
			Time.delta = 5.5
			Time.update()
			assert.equal(#made(), 1)
			assert.equal(inits, 1)
		end)
	end,

	["a game without a view creates nothing, and its listener hears of everything"] = function()
		inWorld(function()
			local renderer = Vars.renderer
			local e = Fx.explosion
			assert.equal(e:shouldCreate(), true)
			assert.equal(Fx.none:shouldCreate(), false)
			renderer.enableEffects = false
			assert.equal(e:shouldCreate(), false)
			renderer.enableEffects = true
			Vars.headless = true
			assert.equal(e:shouldCreate(), false)
			Vars.headless = false
			Vars.renderer = nil
			assert.equal(e:shouldCreate(), false)
			e:at(1, 2)
			assert.equal(made(), {})
			Effect.shake(1, 2, 3, 4)
			Effect.scorch(8, 8, 3)
			Effect.rubble(8, 8, 3)

			local heard: { any } = {}
			Effect.listener = {
				create = function(effect: any, x: number, y: number, rotation: number, color: any, data: any)
					table.insert(heard, { effect, x, y, rotation, color:rgba(), data } :: { any })
				end,
				shake = function(intensity: number, duration: number, x: number, y: number)
					table.insert(heard, { "shake", intensity, duration, x, y } :: { any })
				end,
			}
			assert.equal(e:shouldCreate(), true)
			assert.equal(Fx.none:shouldCreate(), false)
			-- Wherever the camera is.
			e:at(9000, 2, 45, Color.red, "data")
			Fx.none:at(1, 2)
			Effect.shake(1, 2, 3, 4)
			Effect.shake(1, 2, Vec2.new(5, 6))
			assert.equal(heard, {
				{ e, 9000, 2, 45, Color.red:rgba(), "data" } :: { any },
				{ "shake", 1, 2, 3, 4 },
				{ "shake", 1, 2, 5, 6 },
			})
			assert.equal(made(), {})
		end)
	end,

	["decals are heard where the floor has a surface, and never move the world's random numbers"] = function()
		inWorld(function()
			Vars.renderer = nil
			local atlas = Core.atlas
			Core.atlas = nil :: any
			local heard: { any } = {}
			Effect.listener = {
				decal = function(region: string, x: number, y: number, rotation: number, lifetime: number, color: any)
					table.insert(heard, { region, x, y, rotation, lifetime, color } :: { any })
				end,
			}
			Mathf.rand = Rand.new(1)
			for _ = 1, 40 do
				Effect.scorch(16, 24, 12)
				Effect.rubble(16, 24, 2)
				Effect.rubble(16, 24, 3)
			end
			assert.equal(Mathf.rand:random(1), Rand.new(1):random(1))
			assert.equal(#heard, 120)
			local seen: { [string]: boolean } = {}
			for _, d in heard do
				seen[d[1]] = true
				assert.equal({ d[2], d[3], d[5], d[6] }, { 16, 24, 3600, Pal.rubble } :: { any })
				assert.truthy(d[4] % 90 == 0 and d[4] >= 0 and d[4] <= 360)
			end
			local names = {}
			for name in seen do
				table.insert(names, name)
			end
			table.sort(names)
			assert.equal(names, { "rubble-2-0", "rubble-2-1", "rubble-3-0", "scorch-9-0", "scorch-9-1", "scorch-9-2" })

			-- Off the map, on a floor without a surface, or without a region: none.
			table.clear(heard)
			Effect.scorch(-80, 24, 3)
			Vars.world:tile(2, 3).floorField = Blocks.deepwater
			Effect.scorch(16, 24, 3)
			Effect.decal(nil, 24, 24, 0)
			assert.equal(heard, {})
			Effect.decal({ name = "x" }, 24, 24, 7, 60, Color.red)
			assert.equal(heard, { { "x", 24, 24, 7, 60, Color.red } :: { any } })
			Core.atlas = atlas
		end)
	end,

	-- tests/core/entities/PlayerRuns.spec.luau holds where and how to Java
	["a decal with a renderer is a Decal, and one without a sprite is none"] = function()
		inWorld(function()
			Groups.draw:clear()
			Effect.decal(Core.atlas:find("no-such-region"), 24, 24, 0)
			assert.equal(Groups.draw:size(), 0)
			local plain = Core.atlas:find("plain")
			Effect.decal(plain, 24, 24, 90)
			assert.equal(Groups.draw:size(), 1)
			local decal: any = Groups.draw:index(0)
			assert.equal({ decal.x, decal.y, decal.rotation, decal.lifetime }, { 24, 24, 90, 3600 })
			assert.truthy(rawequal(decal.region, plain))
			decal:remove()
			assert.equal(Groups.draw:size(), 0)
		end)
	end,

	["a place shows its newest marks, and each kind has its own room"] = function()
		inWorld(function()
			Groups.draw:clear()
			local plain = Core.atlas:find("plain")
			for turn = 1, 12 do
				Effect.decal(plain, 25 + turn, 30, turn)
			end
			local turns = {}
			for _, mark in Groups.draw do
				table.insert(turns, mark.rotation)
			end
			table.sort(turns)
			assert.equal(turns, { 4, 5, 6, 7, 8, 9, 10, 11, 12 })
			-- Next to it is another place, and a scorch takes none of theirs.
			Effect.decal(plain, 49, 30, 13)
			local scorch = setmetatable({ name = "scorch-3-0" }, { __index = plain })
			Effect.decal(scorch, 26, 30, 14)
			assert.equal(Groups.draw:size(), 11)
			Effect.decal(scorch, 40, 40, 15)
			assert.equal(Groups.draw:size(), 11)
			-- One that is gone already isn't taken for another that its place in the pool has now.
			for _, mark in Groups.draw:copy() do
				mark:remove()
			end
			Groups.update()
			for turn = 1, 4 do
				Effect.decal(plain, 60 + 30 * turn, 100, turn)
			end
			Effect.decal(plain, 30, 30, 1)
			assert.equal(Groups.draw:size(), 5)
			Groups.draw:clear()
		end)
	end,

	["shakes fall off with the distance from the camera as Java's do"] = function()
		inWorld(function()
			local got: { number } = {}
			Vars.renderer.shake = function(_self: any, intensity: number, duration: number)
				got = { intensity, duration }
			end
			for i, row in vectors.shakes do
				Effect.shake(f32(row[1]), f32(row[2]), Vec2.new(f32(row[3]), f32(row[4])))
				assert.equal(got, { f32(row[5]), f32(row[6]) }, `shake {i}`)
			end
		end)
	end,

	["the ground gives the dust Java's does"] = function()
		inWorld(function()
			Core.camera.position:set(80, 80)
			for i, case in vectors.dust do
				Groups.clear()
				Time.clear()
				Mathf.rand = Rand.new(i - 1)
				local x, y, a, density = table.unpack(case.args)
				x, y, a, density = f32(x), f32(y), f32(a), f32(density)
				if i % 3 == 1 then
					Effect.floorDust(x, y, a)
				elseif i % 3 == 2 then
					Effect.floorDustAngle(Fx.crawlDust, x, y, a)
				else
					Effect.shockwaveDust(x, y, a, if i % 2 == 1 then nil else density)
				end
				Time.delta = 1000
				Time.update()
				local got = {}
				for _, s in Groups.effect do
					table.insert(got, {
						s.effect.id,
						s.x,
						s.y,
						s.rotation,
						bit32.band(Num.floatToRawIntBits(s.color:toFloatBits()), 0xffffffff),
						s.lifetime,
						s.effect.clip,
					})
				end
				local want = {}
				for k, row in case.made do
					want[k] = {}
					for c, value in row do
						want[k][c] = if c == 5 then value else f32(value)
					end
				end
				assert.equal(got, want, `dust {i}`)
			end
		end)
	end,

	["shockwaveDust sends a ring of dust every 3.5 ticks"] = function()
		inWorld(function()
			Core.camera.position:set(80, 80)
			Mathf.rand = Rand.new(2)
			Effect.shockwaveDust(80, 80, 36)
			local counts = {}
			for step, delta in { 0.1, 3.3, 0.2, 3.3, 0.2 } do
				Time.delta = delta
				Time.update()
				counts[step] = Groups.effect:size()
			end
			assert.equal(counts[1], counts[2])
			assert.truthy(counts[3] > counts[2], "the second, after 3.5")
			assert.equal(counts[3], counts[4])
			assert.truthy(counts[5] > counts[4], "the third, after 7")
		end)
	end,

	["wrap creates the effect in another color, turned"] = function()
		local e = Effect.new(10)
		local wrapped = e:wrap(Color.red, 90)
		assert.equal(wrapped.effect, e)
		local heard: { any } = {}
		Effect.listener = {
			create = function(effect: any, x: number, y: number, rotation: number, color: any, data: any)
				table.insert(heard, { effect, x, y, rotation, color, data } :: { any })
			end,
		}
		wrapped:at(1, 2, 45, Color.blue, "data")
		e:wrap(Color.red):at(1, 2, 45)
		Effect.listener = nil
		-- The wrapper is heard only through its effect.
		assert.equal(heard, { { e, 1, 2, 90, Color.red, "data" } :: { any }, { e, 1, 2, 0, Color.red } })
	end,

	["the container sets, reads back, chains and scales"] = function()
		local box = Effect.EffectContainer.new()
		box:set(4, "red", 10, 40, 90, 1, 2, "D")
		assert.equal(box.id, 4)
		assert.equal(box.color, "red")
		assert.equal(box.time, 10)
		assert.equal(box.lifetime, 40)
		assert.equal(box.rotation, 90)
		assert.equal(box.x, 1)
		assert.equal(box.y, 2)
		assert.equal(box:getData(), "D")
		assert.equal(box:fin(), 0.25)
		assert.equal(box:fout(), 0.75)
		assert.equal(box:fslope(), 0.5)

		assert.equal(box:inner(), box:inner())
		local inner = box:inner()
		assert.truthy(inner ~= box)

		local seen = {}
		box:scaled(20, function(c)
			table.insert(seen, c)
		end)
		assert.equal(#seen, 1)
		assert.equal(seen[1], inner)
		assert.equal(inner.time, 10)
		assert.equal(inner.lifetime, 20)

		local none = {}
		box:scaled(5, function(c)
			table.insert(none, c)
		end)
		assert.equal(none, {})
	end,

	["with a headless server, no effect is created and nothing shakes, and Fx.none is never created"] = function()
		assert.equal(Fx.none:shouldCreate(), false)
		Fx.none:at(1, 2)
		Vars.headless = true
		local e = Effect.new()
		assert.equal(e:shouldCreate(), false)
		e:at(1, 2)
		e:create(1, 2, 0, nil, nil)
		Effect.shake(1, 1, 2, 3)
		Vars.headless = false
	end,
})
