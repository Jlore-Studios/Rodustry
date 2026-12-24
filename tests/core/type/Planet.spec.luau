--!strict
-- Rodustry: original file (GPL-3.0).
-- Planet (src/core/type/Planet.luau): the data, the constructor's orbit math and grid, init's clip radius,
-- tech-tree wiring and base coverage, the data-only methods, the rules it sets, and which mesh is loaded when. What it
-- draws, and how it answers a ray, is in tests/core/graphics/g3d/PlanetRenderer.spec.luau.

local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")
local ContentType = require("../../../src/core/ctype/ContentType")
local f32 = require("../../../src/core/java/Num").f32
local json = require("../../../tools/json")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Planet = require("../../../src/core/type/Planet")
local Ray = require("../../../src/core/arc/math/geom/Ray")
local TechTree = require("../../../src/core/content/TechTree")
local CampaignRules = require("../../../src/core/game/CampaignRules")
local Attribute: any = require("../../../src/core/world/meta/Attribute")
local Difficulty = require("../../../src/core/game/Difficulty")
local Rules = require("../../../src/core/game/Rules")
local Team = require("../../../src/core/game/Team")
local Item = require("../../../src/core/type/Item")
local sounds = require("../../sounds")
local Vec3 = require("../../../src/core/arc/math/geom/Vec3")
local SectorPreset = require("../../../src/core/type/SectorPreset")
local Vars = require("../../../src/core/Vars")

return {
	["new names the planet and defaults the rest"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		assert.equal(p.name, "sun")
		assert.equal(p.radius, 4)
		assert.equal(p.parent, nil)
		assert.equal(p.orbitSpacing, 12)
		assert.equal(p.camRadius, 0)
		assert.equal(p.minZoom, 0.5)
		assert.equal(p.maxZoom, 2)
		assert.equal(p.drawOrbit, true)
		assert.equal(p.clipRadius, -1)
		assert.equal(p.orbitRadius, 0)
		assert.equal(p.totalRadius, 4)
		assert.equal(p.orbitTime, 0)
		assert.equal(p.sectorSeed, -1)
		assert.equal(p.launchCapacityMultiplier, 0.25)
		assert.equal(p.accessible, true)
		assert.equal(p.mesh, nil)
		assert.equal(p.grid, nil)
		assert.equal(p.generator, nil)
		assert.equal(p.sectors.size, 0)
		assert.equal(p.launchCandidates.size, 0)
		assert.equal(p.unlockedOnLand.size, 0)
		assert.equal(p.children.size, 0)
		assert.equal(p.allowCampaignRules, true)
		assert.equal(p.icon, "planet")
		assert.equal(sounds.name(p.launchMusic), "launch")
		assert.equal(p.techTree, nil)
		assert.equal(p.statParent, nil)
		assert.equal(p.data, nil)
		assert.equal(p.campaignRules, CampaignRules.new())
		assert.equal(p.campaignRuleDefaults, CampaignRules.new())
		assert.truthy(getmetatable(p.campaignRules) == CampaignRules)
		assert.equal(p.loadPlanetData, false)
		assert.truthy(p.solarSystem == p)
		assert.truthy(Planet.instanceOf(p))
		assert.truthy(not Planet.instanceOf({}))
		-- The orbit offset is seeded from the id, deterministically: sun's is Java's, bit for bit.
		assert.equal(p.orbitOffset, 73.40277099609375)
		assert.equal(p.orbitOffset, Mathf.randomSeed(p.id + 1, 360))
	end,

	["a new planet's fields are Java's"] = function()
		Vars.init()
		local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/planetdraws.json"))
		local lone = Planet.new("fresh-lone", nil, f32(1.3))
		local made: { [string]: any } = {
			["fresh-lone"] = lone,
			["fresh-child"] = Planet.new("fresh-child", lone, f32(0.7), 2),
			["fresh-second"] = Planet.new("fresh-second", lone, f32(0.45), 1),
		}
		local word = buffer.create(4)
		local function bits(x: number): number
			buffer.writef32(word, 0, x)
			assert.equal(buffer.readf32(word, 0), x, "a float")
			return buffer.readu32(word, 0)
		end
		for name, fields in vectors.fresh do
			for field, want in fields do
				local got, what = made[name][field], `{name}.{field}`
				if type(want) ~= "table" then
					assert.equal(got, want, what)
				elseif want.float ~= nil then
					assert.equal(bits(got), want.float, what)
				elseif want.color ~= nil then
					assert.equal({ bits(got.r), bits(got.g), bits(got.b), bits(got.a) }, want.color, what)
				elseif want.planet ~= nil then
					assert.equal(got.name, want.planet, what)
				else
					assert.equal(got.size, want.size, what)
				end
			end
		end
	end,

	["a child extends its parent's radius and joins its children"] = function()
		Vars.init()
		local sun = Planet.new("sun", nil, 4)
		local child = Planet.new("child", sun, 1)
		assert.truthy(child.parent == sun)
		assert.equal(child.orbitRadius, 4 + 12 + 1)
		assert.truthy(sun.children:contains(child))
		assert.equal(sun.totalRadius, 4 + 12 + 1 + 1)
		assert.truthy(child.solarSystem == sun)
		assert.truthy(sun.solarSystem == sun)
	end,

	["a sector size makes the grid and a sector a tile"] = function()
		Vars.init()
		local p = Planet.new("erekir", nil, 1, 2)
		assert.truthy(p.grid ~= nil)
		assert.equal(#p.grid.tiles, 92)
		assert.equal(p.sectors.size, 92)
		assert.truthy(p.sectors:get(0).tile == p.grid.tiles[1])
		assert.equal(p.sectors:get(91).id, 91)
		-- the sector radius the dump holds for a radius-1, size-2 planet (erekir and tantros alike)
		local Num = require("../../../src/core/java/Num")
		assert.equal(Num.floatToString(p.sectorApproxRadius), "0.19704081")
		assert.truthy(p:hasGrid() == false) -- no generator yet
		p.generator = "gen"
		assert.truthy(p:hasGrid())
	end,

	["isHidden, the content type, and isVisible"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		assert.equal(p:isHidden(), true)
		assert.equal(p:getContentType(), ContentType.planet)
		assert.equal(p:isVisible(), true)
		p.visible = false
		assert.equal(p:isVisible(), false)
	end,

	["getStartSector, hasGrid, isLandable and getSector"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		assert.equal(p:getStartSector(), nil)
		assert.equal(p:hasGrid(), false)
		assert.equal(p:isLandable(), false)
		p.grid = "G"
		p.generator = "gen"
		p.sectors:add("S")
		assert.equal(p:hasGrid(), true)
		assert.equal(p:isLandable(), true)
		assert.equal(p:getStartSector(), "S")
		assert.equal(p:getSector({ id = 0, tiles = {} }), "S")
		-- A ray past the planet hits no sector.
		assert.equal(p:getSector(Ray.new(Vec3.new(0, 9, 0), Vec3.new(1, 0, 0))), nil)
	end,

	["preset, updateTotalRadius and removeContent"] = function()
		Vars.init()
		local sun = Planet.new("sun", nil, 4)
		sun.sectors:add({ preset = nil })
		local preset = { name = "groundZero" }
		sun:preset(0, preset)
		assert.truthy(sun.sectors:get(0).preset == preset)

		sun:updateTotalRadius()
		assert.equal(sun.totalRadius, 4)
		local child = Planet.new("child", sun, 1)
		sun:updateTotalRadius()
		assert.equal(sun.totalRadius, child.orbitRadius + child.totalRadius)

		child:removeContent()
		assert.equal(sun.children.size, 0)
		assert.equal(sun.totalRadius, 4)
	end,

	["applyDefaultRules copies the defaults over the rules"] = function()
		Vars.init()
		local p = Planet.new("serpulo", nil, 1)
		p.campaignRuleDefaults = { fog = true, rtsAi = true }
		local rules: any = { fog = false, rtsAi = false }
		p:applyDefaultRules(rules)
		assert.equal(rules, { fog = true, rtsAi = true })
		assert.equal(p.campaignRuleDefaults, { fog = true, rtsAi = true })
	end,

	["init clips, assigns the tech tree and wires it"] = function()
		Vars.init()
		local copper = Item.new("copper")
		local node = TechTree.TechNode.new(nil, copper, {})
		local p = Planet.new("serpulo", nil, 1)
		p.atmosphereRadOut = 0.3
		p.techTree = node
		p.campaignRuleDefaults = {}
		p.campaignRules = {}
		p:init()
		local Num = require("../../../src/core/java/Num")
		assert.equal(p.clipRadius, Num.max(-1, Num.f32(Num.f32(1 + 0.3) + 0.5)))
		assert.truthy(copper.shownPlanets:contains(p))
		assert.truthy(copper.databaseTabs:contains(p))
	end,

	["init with no tech tree finds none, and covers no sectors"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		p.campaignRuleDefaults = {}
		p.campaignRules = {}
		p:init()
		assert.equal(p.techTree, nil)
		local Num = require("../../../src/core/java/Num")
		assert.equal(p.clipRadius, Num.max(-1, Num.f32(Num.f32(4 + Num.f32(0.3)) + 0.5)))

		-- With a generator, init still runs: updateBaseCoverage over no sectors changes nothing.
		p.generator = "gen"
		p:init()
		assert.equal(p.clipRadius, Num.max(-1, Num.f32(Num.f32(4 + Num.f32(0.3)) + 0.5)))
	end,

	["getData returns the data it has, reading no files"] = function()
		Vars.init()
		local p = Planet.new("serpulo", nil, 1)
		assert.equal(p:getData(), nil)
		p.data = { presets = {} }
		assert.truthy(p:getData() == p.data)
		-- data it has already isn't read again
		p.loadPlanetData = true
		assert.truthy(p:getData() == p.data)
	end,

	["stats follows the stat parent"] = function()
		Vars.init()
		local parent = Planet.new("sun", nil, 4)
		parent.campaignStats = { wins = 3 }
		local child = Planet.new("child", nil, 1)
		child.statParent = parent
		assert.truthy(child:getStats() == parent.campaignStats)
		assert.equal(parent:getStats(), parent.campaignStats)
	end,

	["its angles go around with the universe's time"] = function()
		Vars.init()
		local sun = Planet.new("sun", nil, 4)
		local p = Planet.new("serpulo", sun, 1)
		p.orbitTime, p.rotateTime = 3600, 720
		local seconds = 0
		Vars.universe = {
			secondsf = function(): number
				return seconds
			end,
		}
		local offset, own = p.orbitOffset, Mathf.randomSeed(p.id + 1, 360)
		assert.equal({ p:getOrbitAngle(), p:getRotation() }, { offset, own })
		seconds = 100
		assert.near(p:getOrbitAngle(), (offset + 10) % 360, 1e-3)
		assert.near(p:getRotation(), (own + 50) % 360, 1e-3)
		p.tidalLock = true
		assert.near(p:getRotation(), 90 - (offset + 10) % 360, 1e-3)
		p.position:set(0, 0, 5)
		assert.equal(p:getLightNormal(), Vec3.new(0, 0, -1))
		Vars.universe = nil
	end,

	["a planet without sectors has no last one"] = function()
		Vars.init()
		assert.equal(Planet.new("sun", nil, 4):getLastSector(), nil)
	end,

	["draw gives the mesh its arguments, drawClouds only if there are any, and the default loaders make meshes"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		local got: { any } = {}
		local mesh = {
			render = function(_: any, ...: any)
				table.insert(got, { ... })
			end,
		}
		p.mesh = mesh
		p:draw("params", "projection", "transform")
		assert.equal(got, { { "params", "projection", "transform" } })
		p:drawClouds("params", "projection", "transform")
		assert.equal(#got, 1)
		p.cloudMesh = mesh
		p:drawClouds("p", "q", "r")
		assert.equal(got[2], { "p", "q", "r" })

		local sphere = p.meshLoader()
		assert.equal(sphere.planet, p)
		assert.equal(sphere.shader.name, "unlitwhite")
		assert.equal(p.cloudMeshLoader(), nil)
	end,

	["a headless game loads and reloads no mesh, another does, and drops the one before"] = function()
		Vars.init()
		local headless, app, executor, atlas = Vars.headless, Core.app, Core.executor, Core.atlas
		local p = Planet.new("sun", nil, 4)
		local made, dropped, posted = 0, {}, {} :: { any }
		p.meshLoader = function()
			made += 1
			local id = made
			return {
				id = id,
				dispose = function()
					table.insert(dropped, id)
				end,
			}
		end
		local ok, message = pcall(function()
			Vars.headless = true
			p:load()
			p:reloadMesh()
			p:reloadMeshAsync()
			assert.equal(made, 0)

			Vars.headless = false
			Core.executor = {
				submit = function(_: any, run: () -> any)
					run()
				end,
			} :: any
			Core.app = {
				post = function(_: any, run: () -> ())
					table.insert(posted, run)
				end,
			} :: any
			p:reloadMesh()
			assert.equal({ p.mesh.id, #dropped }, { 1, 0 })
			p:reloadMesh()
			assert.equal(p.mesh.id, 2)
			assert.equal(dropped, { 1 })
			-- The new one waits for the main thread.
			p:reloadMeshAsync()
			assert.equal({ made, p.mesh.id }, { 3, 2 })
			posted[1]()
			assert.equal(p.mesh.id, 3)
			assert.equal(dropped, { 1, 2 })
		end)
		Vars.headless, Core.app, Core.executor, Core.atlas = headless, app, executor, atlas
		if not ok then
			error(message, 0)
		end
	end,

	["later: the meshes are made when the planet is first seen, once, and again if it changed meanwhile"] = function()
		Vars.init()
		local headless, app, executor, later = Vars.headless, Core.app, Core.executor, Planet.later
		local made, dropped, drawn = {}, {}, {} :: { any }
		local during: (() -> ())? = nil
		local function maker(kind: string): () -> any
			return function()
				table.insert(made, kind)
				local id = #made
				local run = during
				during = nil
				if run ~= nil then
					run()
				end
				return {
					id = id,
					render = function()
						table.insert(drawn, id)
					end,
					dispose = function()
						table.insert(dropped, id)
					end,
				}
			end
		end
		local function planet(grid: any): any
			table.clear(made)
			table.clear(dropped)
			table.clear(drawn)
			Vars.init()
			local p = Planet.new("sun", nil, 4)
			p.grid = grid
			p.meshLoader, p.cloudMeshLoader, p.gridMeshLoader = maker("mesh"), maker("clouds"), maker("grid")
			return p
		end
		local ok, message = pcall(function()
			Vars.headless = false
			Core.executor = {
				submit = function(_: any, run: () -> any)
					run()
				end,
			} :: any
			Core.app = {
				post = function(_: any, run: () -> ())
					run()
				end,
			} :: any
			-- Upstream's, without the switch.
			local p = planet({})
			p:load()
			assert.equal(made, { "mesh", "clouds", "grid" })

			Planet.later = true
			-- One without sectors is made at once all the same.
			p = planet(nil)
			p:load()
			assert.equal(made, { "mesh", "clouds" })

			p = planet({})
			p:load()
			p:reloadMesh()
			p:reloadMeshAsync()
			assert.equal(#made, 0, "nobody has looked")
			p:draw()
			p:drawClouds()
			p:draw()
			assert.equal(made, { "mesh", "clouds", "grid" })
			assert.equal(drawn, { 1, 2, 1 })
			p:reloadMesh()
			assert.equal({ #made, p.mesh.id }, { 4, 4 }, "it is there: a change makes it anew")

			-- A sector is taken while the mesh is half made.
			p = planet({})
			p:load()
			during = function()
				p:reloadMeshAsync()
			end
			p:loadMeshes()
			assert.equal(made, { "mesh", "clouds", "grid", "mesh" })
			assert.equal({ p.mesh.id, dropped[1] }, { 4, 1 })

			-- Somebody looks while it is made beside the menu: the picture they saw stays.
			p = planet({})
			p:load()
			during = function()
				p:draw()
			end
			p:loadMeshes()
			assert.equal(#made, 6)
			assert.equal(drawn, { 2 })
			assert.equal(p.mesh.id, 2)
			assert.equal(dropped, { 1, 5, 6 })
		end)
		Vars.headless, Core.app, Core.executor, Planet.later = headless, app, executor, later
		if not ok then
			error(message, 0)
		end
	end,

	["getData reads the planet's file once, and marks its attack sectors"] = function()
		local tree = (Vars :: any).tree
		local asked: { string } = {}
		local text: string? = nil
		(Vars :: any).tree = {
			get = function(_: any, path: string): any
				table.insert(asked, path)
				return {
					exists = function(): boolean
						return text ~= nil
					end,
					readString = function(): string?
						return text
					end,
				}
			end,
		}
		local ok, message = pcall(function()
			local p: any = Planet.new("mine", nil, 1, 1)
			for i = 0, 3 do
				p.sectors:add({ id = i, generateEnemyBase = false })
			end
			-- only a planet that says so has a file, which can be missing
			assert.equal(p:getData(), nil)
			assert.equal(asked, {})
			p.loadPlanetData = true
			assert.equal(p:getData(), nil)
			assert.equal(asked, { "planets/mine.json" })

			-- upstream's files leave the quotes out; a sector the planet lacks is passed over
			text = "{presets:{one:3,two:0},attackSectors:[0,2,4,-1]}"
			local size = p.sectors.size
			local data = p:getData()
			assert.equal(getmetatable(data), Planet.PlanetData)
			assert.equal({ data.presets:get("one", -1), data.presets:get("two", -1), data.presets.size }, { 3, 0, 2 })
			assert.equal(data.attackSectors, { 0, 2, 4, -1 })
			for i = 0, size - 1 do
				assert.equal(p.sectors:get(i).generateEnemyBase, i == 0 or i == 2 or i == 4, `sector {i}`)
			end
			assert.equal(p:getData(), data)
			assert.equal(#asked, 2)
		end);
		(Vars :: any).tree = tree
		if not ok then
			error(message, 0)
		end
	end,

	["Serpulo's data places a preset by its name"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local serpulo: any = Vars.content:planet("serpulo")
		assert.equal(getmetatable(serpulo:getData()), Planet.PlanetData)
		assert.equal(#serpulo:getData().attackSectors, 45)
		-- a mod's preset of the same name goes where upstream's went, and another where it asks
		for name, sector in { groundZero = 170, windsweptIslands = 97, mine = 12 } do
			local preset: any = setmetatable({ name = name, generator = {} }, SectorPreset)
			preset:initialize({
				getData = function(): any
					return serpulo:getData()
				end,
				sectors = {
					size = 300,
					get = function(_: any, i: number): number
						return i
					end,
				},
				preset = function() end,
			}, 12)
			assert.equal(preset.sector, sector, name)
		end
	end,

	["the rules a planet sets, with and without its campaign's"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		local erekir: any = Vars.content:planet("erekir")
		erekir.campaignRules.fog = false
		erekir.campaignRules.difficulty = Difficulty.hard
		local rules: any = Rules.new()
		rules.attributes:set(Attribute.heat, 5)
		erekir:applyRules(rules, true)
		assert.equal(rules.waveTeam, Team.malis)
		assert.truthy(rules.fog and rules.staticFog and rules.coreDestroyClear and rules.onlyDepositCore)
		assert.equal({ rules.placeRangeCheck, rules.hideSpawns, rules.lighting }, { false, false, false })
		assert.equal(rules.planet, erekir)
		assert.equal(rules.env, erekir.defaultEnv)
		assert.equal(rules.attributes:get(Attribute.heat), erekir.defaultAttributes:get(Attribute.heat))
		assert.equal(rules.objectiveTimerMultiplier, 1, "a custom game takes none of the campaign's")
		erekir:applyRules(rules)
		assert.equal(rules.fog, false)
		assert.equal(rules.objectiveTimerMultiplier, Difficulty.hard.waveTimeMultiplier)
		local serpulo: any = Vars.content:planet("serpulo")
		serpulo:applyRules(rules, true)
		assert.equal(rules.waveTeam, Team.crux)
		assert.truthy(rules.hideSpawns and rules.derelictRepair)
	end,

	["a planet's stats are its stat parent's, if it has one"] = function()
		Vars.init()
		local parent: any, moon: any = Planet.new("a", nil, 1), Planet.new("b", nil, 1)
		assert.truthy(rawequal(moon:getStats(), moon.campaignStats))
		moon.statParent = parent
		assert.truthy(rawequal(moon:getStats(), parent.campaignStats))
		parent.statParent = parent
		assert.truthy(rawequal(parent:getStats(), parent.campaignStats))
	end,

	["PlanetData defaults to empty presets and sectors"] = function()
		local data: any = Planet.PlanetData.new()
		assert.equal(data.attackSectors, {})
		assert.equal(data.presets.size, 0)
	end,
}
