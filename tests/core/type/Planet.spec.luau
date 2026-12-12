--!strict
-- Rodustry: original file (GPL-3.0).
-- Planet (src/core/type/Planet.luau): the data, the constructor's orbit math, init's clip radius and tech-tree
-- wiring, and the data-only methods; the grid, sectors, settings, rendering, sound and campaign error.

local assert = require("../../assert")
local ContentType = require("../../../src/core/ctype/ContentType")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Planet = require("../../../src/core/type/Planet")
local TechTree = require("../../../src/core/content/TechTree")
local Item = require("../../../src/core/type/Item")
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
		assert.equal(p.launchMusic, nil)
		assert.equal(p.techTree, nil)
		assert.equal(p.statParent, nil)
		assert.equal(p.data, nil)
		assert.equal(p.campaignRules, nil)
		assert.equal(p.loadPlanetData, false)
		assert.truthy(p.solarSystem == p)
		assert.truthy(Planet.instanceOf(p))
		assert.truthy(not Planet.instanceOf({}))
		-- The orbit offset is seeded from the id, deterministically: sun's is Java's, bit for bit.
		assert.equal(p.orbitOffset, 73.40277099609375)
		assert.equal(p.orbitOffset, Mathf.randomSeed(p.id + 1, 360))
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

	["a sector size needs the grid"] = function()
		Vars.init()
		assert.errors(function()
			Planet.new("erekir", nil, 1, 2)
		end, "PlanetGrid")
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
		assert.errors(function()
			p:getSector({})
		end, "rendering")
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

	["init with no tech tree finds none, and skips the sector loop"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		p.campaignRuleDefaults = {}
		p.campaignRules = {}
		p:init()
		assert.equal(p.techTree, nil)
		local Num = require("../../../src/core/java/Num")
		assert.equal(p.clipRadius, Num.max(-1, Num.f32(Num.f32(4 + Num.f32(0.3)) + 0.5)))

		-- With a generator, init still runs: the sector loop waits for Sector (the header).
		p.generator = "gen"
		p:init()
		assert.equal(p.clipRadius, Num.max(-1, Num.f32(Num.f32(4 + Num.f32(0.3)) + 0.5)))
	end,

	["getData returns the data, reading no files"] = function()
		Vars.init()
		local p = Planet.new("serpulo", nil, 1)
		assert.equal(p:getData(), nil)
		p.data = { presets = {} }
		assert.truthy(p:getData() == p.data)
		p.loadPlanetData = true
		p.data = nil
		assert.errors(function()
			p:getData()
		end, "planet data files")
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

	["settings, campaign, universe and rendering error"] = function()
		Vars.init()
		local p = Planet.new("sun", nil, 4)
		assert.errors(function()
			p:saveRules()
		end, "settings")
		assert.errors(function()
			p:loadStats()
		end, "settings")
		assert.errors(function()
			p:getLastSector()
		end, "settings")
		assert.errors(function()
			p:applyRules({})
		end, "CampaignRules")
		assert.errors(function()
			p:getOrbitAngle()
		end, "universe")
		assert.errors(function()
			p:getRotation()
		end, "universe")
		assert.errors(function()
			p:draw(nil, nil, nil)
		end, "rendering")
		assert.errors(function()
			p.meshLoader()
		end, "rendering")
		assert.errors(function()
			p:updateBaseCoverage()
		end, "Sector")
	end,

	["PlanetData defaults to empty presets and sectors"] = function()
		local data: any = Planet.PlanetData.new()
		assert.equal(data.attackSectors, {})
		assert.equal(data.presets.size, 0)
	end,
}
