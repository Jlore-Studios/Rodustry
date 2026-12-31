--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Planet.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: ContentData fills the data; getTransform and the draws are on the draw list; visible() is isVisible.
--
-- A planet: serpulo, erekir. ContentData builds the base game's from the dump
-- (src/core/content/data/planet.luau) and has ensureSectors, below, give its nested sectors their Sector class and the
-- planet its PlanetGrid. init does so for any other.
--
-- The translation:
--   - Planet(name, parent, radius) and Planet(name, parent, radius, sectorSize) are new(name, parent?, radius?,
--     sectorSize?): ContentData makes each with its name and fills the rest. Java's (int) casts of floats are
--     Num.toInt, and its Math.max of floats Num.max.
--   - visible() shares its name with the visible field, so it is isVisible (CLAUDE.md, rule 3).
--   - init reads the rules, stats and sectors' info kept in Core.settings, which the host makes; without settings it
--     reads none. applyDefaultRules copies the defaults over the rules, as JsonIO would (the dump shows erekir's fog
--     and rtsAI coming from its defaults).
--   - init's sector loop runs on the grid ensureSectors builds (its size is the one whose tile count is the
--     dump's sector count; a lone sector takes Ptile.empty, as Planets' asteroids do): generateSector is
--     PlanetGenerator's empty default (no planet generator overrides it), and updateBaseCoverage computes each sector's threat.
--   - drawArc, drawArcLine and the rest draw as upstream's do, on batches whose flushes are steps of the draw list
--     (arc/graphics/Mesh). getSector(ray, radius?) and getSector(tile) are one method.
--   - later isn't upstream's, and a host's to set: a planet with sectors has its meshes made when it is first seen (loadMeshes),
--     and not as the content loads.
--   - drawBorders' color is sidesColor and the rest of it drawSides, for a host that keeps its shape (PlanetMarks).
--   - reloadMeshAsync's task is Threads.beside's: a planet takes seconds, and a campaign's every save makes one.
local Angles = require("../arc/math/Angles")
local Attributes = require("../world/blocks/Attributes")
local Blending = require("../arc/graphics/Blending")
local Blocks = require("../content/Blocks")
local Class = require("../java/Class")
local CampaignStats = require("../game/CampaignStats")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Env = require("../world/meta/Env")
local Gl = require("../arc/graphics/Gl")
local Intersector3D = require("../arc/math/geom/Intersector3D")
local Mat3D = require("../arc/math/geom/Mat3D")
local Mathf = require("../arc/math/Mathf")
local MeshBuilder = require("../graphics/g3d/MeshBuilder")
local Musics = require("../gen/Musics")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local PlanetGrid = require("../graphics/g3d/PlanetGrid")
local Ray = require("../arc/math/geom/Ray")
local Seq = require("../arc/struct/Seq")
local Shaders = require("../graphics/Shaders")
local ShaderSphereMesh = require("../graphics/g3d/ShaderSphereMesh")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local UnlockableContent = require("../ctype/UnlockableContent")
local Vec3 = require("../arc/math/geom/Vec3")

local f32 = Num.f32

local Planet = setmetatable({}, UnlockableContent)
Planet.__index = Planet

Planet.later = false

export type Planet = any

-- intersect() temp var.
local intersectResult = Vec3.new()
-- drawSectors() temp matrix.
local mat = (Mat3D :: any).new()
-- drawArc() temp curve points.
local points = Seq.new()
local tmpNormal = Vec3.new()

-- PlanetRenderer, whose events and shaders reach Vars: required on first use, as Sector below is.
local rendererClass: any = nil
local function planetRenderer(): any
	if rendererClass == nil then
		rendererClass = (require :: any)("../graphics/g3d/PlanetRenderer")
	end
	return rendererClass
end

local function outlineRad(): number
	return planetRenderer().outlineRad
end

-- Sector reads Vars, whose loader reaches this module through ContentData: require it on first use, not at load.
local sectorClass: any = nil
local function Sector(): any
	if sectorClass == nil then
		sectorClass = (require :: any)("./Sector")
	end
	return sectorClass
end

-- A new CampaignRules, which reads Vars as Sector does.
local function campaignRules(): any
	return (require :: any)("../game/CampaignRules").new()
end

-- Gives a dumped planet its grid and its sectors their Sector class, in place, as UnitType's asClass gives its
-- weapons theirs: ContentData fills sectors as plain tables (its tile and grid are $asset markers), and
-- SectorPreset.resolveSectors, which may run first, has already resolved its sector and shieldSectors
-- to these very tables, so identity must survive. A sector born from the sectorSize constructor is already a
-- Sector and passes through untouched.
local function ensureSectors(self: Planet)
	if self.sectors.size == 0 then
		return
	end
	local SectorClass = Sector()
	local first: any = self.sectors:get(0)
	if type(first) ~= "table" or SectorClass.instanceOf(first) or first["$class"] ~= "mindustry.type.Sector" then
		return
	end

	-- The dump drops the grid itself (an $asset), so its size is the one whose tile count is the sector count; a
	-- lone sector is an asteroid's, made on Ptile.empty with no grid.
	local grid: any = nil
	if self.sectors.size > 1 then
		local size = 0
		while PlanetGrid.tileCount(size) < self.sectors.size do
			size += 1
		end
		if PlanetGrid.tileCount(size) ~= self.sectors.size then
			error(`Planet: no planet grid has {self.sectors.size} tiles`, 2)
		end
		grid = PlanetGrid.create(size)
		self.grid = grid
	end

	local SectorInfo = (require :: any)("../game/SectorInfo")
	local Plane = (require :: any)("../arc/math/geom/Plane")
	for i = 0, self.sectors.size - 1 do
		Threads.rest()
		local sector: any = self.sectors:get(i)
		setmetatable(sector, SectorClass)
		sector["$class"] = nil
		sector["$anon"] = nil
		sector["$extends"] = nil
		sector["$overrides"] = nil
		sector.planet = self
		sector.tile = if grid ~= nil then grid.tiles[i + 1] else PlanetGrid.Ptile.empty
		-- The dump's is a plain table, and every sector's is a new one.
		if not SectorInfo.instanceOf(sector.info) then
			sector.info = SectorInfo.new()
		end
		-- Sector's constructor, minus the fields the dump holds: a fresh plane, and the rect from the tile.
		sector.plane = Plane.new()
		if #sector.tile.corners == 0 then
			sector.rect = SectorClass.SectorRect.new(1, Vec3.Zero:cpy(), Vec3.Y:cpy(), Vec3.X:cpy(), 0)
		else
			sector.rect = sector:makeRect()
		end
	end
end
Planet.ensureSectors = ensureSectors

-- Planet(name, parent, radius) and Planet(name, parent, radius, sectorSize). With only a name, for ContentData,
-- the radius is 0 and there is no grid; a sector size needs the planet grid and errors.
function Planet.construct(self: Planet, name: string, parent: Planet?, radius: number?, sectorSize: number?)
	UnlockableContent.construct(self, name)
	-- Mesh used for rendering. Created on load() - will be null on the server!
	self.mesh = nil
	-- Mesh used for rendering planet clouds. Null if no clouds are present.
	self.cloudMesh = nil
	-- Mesh used for rendering planet grid outlines. Null on server or if grid is null.
	self.gridMesh = nil
	-- Position in global coordinates. Will be 0,0,0 until the Universe updates it.
	self.position = Vec3.new()
	-- Grid used for the sectors on the planet. Null if this planet can't be landed on.
	self.grid = nil
	-- Generator that will make the planet. Can be null for planets that don't need to be landed on.
	self.generator = nil
	-- Array of sectors; directly maps to tiles in the grid.
	self.sectors = Seq.new()
	-- Default spacing between planet orbits in world units. This is defined per-parent!
	self.orbitSpacing = 12
	-- Radius of this planet's sphere. Does not take into account satellites.
	self.radius = 0
	-- Camera radius offset.
	self.camRadius = 0
	-- Minimum camera zoom value.
	self.minZoom = 0.5
	-- Maximum camera zoom value.
	self.maxZoom = 2
	-- Whether to draw the orbital circle.
	self.drawOrbit = true
	-- Atmosphere radius adjustment parameters.
	self.atmosphereRadIn = 0
	self.atmosphereRadOut = f32(0.3)
	-- Frustum sphere clip radius.
	self.clipRadius = -1
	-- Orbital radius around the sun. Do not change unless you know exactly what you are doing.
	self.orbitRadius = 0
	-- Total radius of this planet and all its children.
	self.totalRadius = 0
	-- Time for the planet to orbit around the sun once, in seconds. One year.
	self.orbitTime = 0
	-- Time for the planet to perform a full revolution, in seconds. One day.
	self.rotateTime = f32(24 * 60)
	-- Random orbit angle offset to prevent planets from starting out in a line.
	self.orbitOffset = 0
	-- Approx. radius of one sector.
	self.sectorApproxRadius = 0
	-- Whether this planet is tidally locked relative to its parent.
	self.tidalLock = false
	-- Whether this planet is listed in the planet access UI.
	self.accessible = true
	-- Environment flags for sectors on this planet.
	self.defaultEnv = bit32.bor(Env.terrestrial, Env.spores, Env.groundOil, Env.groundWater, Env.oxygen)
	-- Environment attributes.
	self.defaultAttributes = Attributes.new()
	-- If true, a day/night cycle is simulated.
	self.updateLighting = true
	-- Day/night cycle parameters.
	self.lightSrcFrom = 0
	self.lightSrcTo = f32(0.8)
	self.lightDstFrom = f32(0.2)
	self.lightDstTo = 1
	-- The default starting sector displayed to the map dialog.
	self.startSector = 0
	-- Seed for sector base generation on this planet. -1 to use a random one based on ID.
	self.sectorSeed = -1
	-- multiplier for core item capacity when launching
	self.launchCapacityMultiplier = 0.25
	-- Whether the bloom render effect is enabled.
	self.bloom = false
	-- Whether this planet is displayed.
	self.visible = true
	-- Tint of clouds displayed when landing.
	self.landCloudColor = Color.new(1, 1, 1, 0.5)
	-- For suns, this is the color that shines on other planets. Does nothing for children.
	self.lightColor = Color.white:cpy()
	-- Atmosphere tint for landable planets.
	self.atmosphereColor = Color.new(f32(0.3), f32(0.7), 1.0)
	-- Icon for appearance in planet list.
	self.iconColor = Color.white:cpy()
	-- Whether this planet has an atmosphere.
	self.hasAtmosphere = true
	-- Whether to allow users to specify a custom launch schematic for this map.
	self.allowLaunchSchematics = false
	-- Whether to allow users to specify the resources they take to this map.
	self.allowLaunchLoadout = false
	-- Whether to simulate sector invasions from enemy bases.
	self.allowSectorInvasion = false
	-- If true, legacy launch pads can be enabled.
	self.allowLegacyLaunchPads = false
	-- If true, sectors saves are cleared when lost.
	self.clearSectorOnLose = false
	-- Multiplier for enemy rebuild speeds; only applied in campaign (not standard rules)
	self.enemyBuildSpeedMultiplier = 1
	-- Default activation delay for enemy factories, if not set in the campaign.
	self.enemyFactoryActivationDelay = 0
	-- If true, the enemy team always has infinite items.
	self.enemyInfiniteItems = true
	-- If true, enemy cores are replaced with spawnpoints on this planet (for invasions)
	self.enemyCoreSpawnReplace = false
	-- If true, blocks in the radius of the core will be removed and "built up" in a shockwave upon landing.
	self.prebuildBase = true
	-- If true, waves are created on sector loss. TODO remove.
	self.allowWaves = false
	-- If false, players are unable to land on this planet's numbered sectors.
	self.allowLaunchToNumbered = true
	-- If true, the player is allowed to change the difficulty/rules in the planet UI.
	self.allowCampaignRules = false
	-- Icon as displayed in the planet selection dialog. This is a string, as drawables are null at load time.
	self.icon = "planet"
	-- Plays in the planet dialog when this planet is selected.
	self.launchMusic = Musics.launch
	-- Overrides random ambient music to be played.
	self.ambientMusic = nil
	-- Overrides music that is played in certain situations, like during boss waves or low core health.
	self.darkMusic = nil
	-- If true, this overrides the game setting to always play ambient music.
	self.alwaysPlayMusic = false
	-- Default core block for launching.
	self.defaultCore = Blocks.coreShard
	-- Parent body that this planet orbits around. If null, this planet is considered to be in the middle of the
	-- solar system.
	self.parent = nil
	-- The root parent of the whole solar system this planet is in.
	self.solarSystem = nil
	-- All planets orbiting this one, in ascending order of radius.
	self.children = Seq.new()
	-- Default root node shown when the tech tree is opened here.
	self.techTree = nil
	-- Planets that can be launched to from this one.
	self.launchCandidates = Seq.new()
	-- Whether interplanetary accelerators can launch to 'any' procedural sector on this planet's surface.
	self.allowSelfSectorLaunch = false
	-- If true, all content in this planet's tech tree will be assigned this planet in their shownPlanets.
	self.autoAssignPlanet = true
	-- Content (usually planet-specific) that is unlocked upon landing here.
	self.unlockedOnLand = Seq.new()
	-- Loads the mesh. Clientside only. Defaults to a boring sphere mesh.
	self.meshLoader = function(): any
		return ShaderSphereMesh.new(self, Shaders.unlitWhite, 2)
	end
	self.cloudMeshLoader = function(): any
		return nil
	end
	-- Loads the planet grid outline mesh. Clientside only.
	self.gridMeshLoader = function(): any
		return MeshBuilder.buildPlanetGrid(self.grid, planetRenderer().outlineColor, f32(outlineRad() * self.radius))
	end

	-- If set, this planet will have the same stats as its parent. Use for shared campaigns.
	self.statParent = nil

	-- Planets that are allowed to update at the same time as this one for background calculations.
	self.updateGroup = ObjectSet.new()
	-- Global difficulty/modifier settings for this planet's campaign.
	self.campaignRules = campaignRules()
	-- Defaults applied to the rules.
	self.campaignRuleDefaults = campaignRules()
	-- Sets up rules on game load for any sector on this planet.
	self.ruleSetter = function(_rules: any) end
	-- Replaces specific blocks on the map upon sector capture.
	self.sectorCaptureReplacements = ObjectMap.new()
	-- If true, RTS AI can be customized.
	self.showRtsAIRule = false

	-- If true, planet data is loaded as 'planets/{name}.json'. This is only tested/functional in vanilla!
	self.loadPlanetData = false
	-- Data indicating attack sector positions and sector mappings.
	self.data = nil

	-- Statistics of this planet campaign. If statParent is not nil, this planet shares the same stats as the parent.
	self.campaignStats = CampaignStats.new()

	-- The constructor's bodies. For ContentData, parent and radius are nil and 0, and the dump fills them.
	self.radius = if radius ~= nil then radius else 0
	self.parent = parent
	self.orbitOffset = Mathf.randomSeed(self.id + 1, 360)

	-- total radius is initially just the radius
	self.totalRadius = self.radius

	-- get orbit radius by extending past the parent's total radius
	self.orbitRadius = if parent == nil
		then 0
		else f32(f32(parent.totalRadius + parent.orbitSpacing) + self.totalRadius)

	-- orbit time is based on radius [kepler's third law]
	self.orbitTime = f32(Mathf.pow(self.orbitRadius, 1.5) * 1000)

	-- add this planet to list of children and update parent's radius
	if parent ~= nil then
		parent.children:add(self)
		parent:updateTotalRadius()
	end

	-- calculate solar system
	local system: any = self
	while system.parent ~= nil do
		system = system.parent
	end
	self.solarSystem = system
	self.allowCampaignRules = self:isVanilla()

	if sectorSize ~= nil and sectorSize > 0 then
		self.grid = PlanetGrid.create(sectorSize)

		self.sectors:ensureCapacity(#self.grid.tiles)
		for i = 1, #self.grid.tiles do
			self.sectors:add(Sector().new(self, self.grid.tiles[i]))
		end

		self.sectorApproxRadius = self.sectors:first().tile.v:dst(self.sectors:first().tile.corners[1].v)
	end
end

function Planet.new(name: string, parent: Planet?, radius: number?, sectorSize: number?): Planet
	local self = setmetatable({}, Planet)
	Planet.construct(self, name, parent, radius, sectorSize)
	return self
end

function Planet.removeContent(self: Planet)
	UnlockableContent.removeContent(self)

	if self.parent ~= nil then
		self.parent.children:remove(self)
		self.parent:updateTotalRadius()
		if self.mesh ~= nil then
			self.mesh:dispose()
		end
		if self.cloudMesh ~= nil then
			self.cloudMesh:dispose()
		end
	end
end

function Planet.saveRules(self: Planet)
	Core.settings:putJson(self.name .. "-campaign-rules", self.campaignRules)
end

function Planet.loadRules(self: Planet)
	self.campaignRules = Core.settings:getJson(
		self.name .. "-campaign-rules",
		(require :: any)("../game/CampaignRules"),
		function(): any
			return self.campaignRules
		end
	)
end

-- stats() shares its name with the stats field, so it is getStats (CLAUDE.md, rule 3).
function Planet.getStats(self: Planet): any
	if self.statParent ~= nil then
		return self.statParent.campaignStats
	end
	return self.campaignStats
end

function Planet.loadStats(self: Planet)
	-- there is no need to load stats if the parent's ones are used
	if self.statParent == nil then
		self.campaignStats =
			Core.settings:getJson(self.name .. "-campaign-stats", CampaignStats :: any, CampaignStats.new)
	end
end

function Planet.saveStats(self: Planet)
	if self.statParent ~= nil and self.statParent ~= self then
		self.statParent:saveStats()
	else
		Core.settings:putJson(self.name .. "-campaign-stats", self.campaignStats)
	end
end

function Planet.clearStats(self: Planet)
	if self.statParent ~= nil and self.statParent ~= self then
		self.statParent:clearStats()
	else
		self.campaignStats = CampaignStats.new()
		self:saveStats()
	end
end

function Planet.getStartSector(self: Planet): any?
	if self.sectors.size == 0 then
		return nil
	end
	return self.sectors:get(self.startSector)
end

function Planet.applyRules(self: Planet, rules: any, customGame: boolean?)
	self.ruleSetter(rules)

	rules.attributes:clear()
	rules.attributes:add(self.defaultAttributes)
	rules.env = self.defaultEnv
	rules.planet = self

	if not customGame then
		self.campaignRules:apply(self, rules)
	end
end

-- Copies the defaults over the rules, as JsonIO would: the values are plain data (bools and an enum marker), so a
-- field copy is the deep copy here.
function Planet.applyDefaultRules(self: Planet, rules: any)
	for key, value in self.campaignRuleDefaults do
		if string.sub(key, 1, 1) ~= "$" then
			rules[key] = value
		end
	end
end

function Planet.getLastSector(self: Planet): any?
	if self.sectors:isEmpty() then
		return nil
	end
	return self.sectors:get(
		math.min(Core.settings:getInt(self.name .. "-last-sector", self.startSector), self.sectors.size - 1)
	)
end

function Planet.setLastSector(self: Planet, sector: any)
	Core.settings:put(self.name .. "-last-sector", sector.id)
end

function Planet.preset(self: Planet, index: number, preset: any)
	self.sectors:get(index).preset = preset
end

-- @return whether this planet has a sector grid to select.
function Planet.hasGrid(self: Planet): boolean
	return self.grid ~= nil and self.generator ~= nil and self.sectors.size > 0
end

-- @return whether this planet has any sectors to land on.
function Planet.isLandable(self: Planet): boolean
	return self.sectors.size > 0
end

function Planet.updateTotalRadius(self: Planet)
	self.totalRadius = self.radius
	for _, child in self.children do
		-- max with highest outer bound planet
		self.totalRadius = Num.max(self.totalRadius, f32(child.orbitRadius + child.totalRadius))
	end
end

function Planet.getLightNormal(self: Planet): any
	return Tmp.v31:set(self.solarSystem.position):sub(self.position):nor()
end

-- offset, turned by the universe's time, where a full turn takes period seconds.
local function angleAt(offset: number, period: number): number
	local universe = (require :: any)("../Vars").universe
	return math.fmod(f32(offset + f32(universe:secondsf() / f32(period / 360))), 360)
end

-- Calculates orbital rotation based on universe time.
function Planet.getOrbitAngle(self: Planet): number
	return angleAt(self.orbitOffset, self.orbitTime)
end

-- Calculates rotation on own axis based on universe time.
function Planet.getRotation(self: Planet): number
	-- tidally locked planets always face toward parents
	if self.tidalLock then
		return f32(-self:getOrbitAngle() + 90)
	end
	-- random offset for more variability
	return angleAt(Mathf.randomSeed(self.id + 1, 360), self.rotateTime)
end

-- Adds this planet's offset relative to its parent to the vector. Used for calculating world positions.
function Planet.addParentOffset(self: Planet, input: any): any
	-- planets with no parents are at the center, so they appear at 0,0
	if self.parent == nil or Mathf.zero(self.orbitRadius) then
		return input
	end

	local angle = self:getOrbitAngle()
	return input:add(Angles.trnsx(angle, self.orbitRadius), 0, Angles.trnsy(angle, self.orbitRadius))
end

-- Gets the absolute world position of this planet, taking into account all parents. O(n) complexity.
function Planet.getWorldPosition(self: Planet, input: any): any
	input:setZero()
	local current: any = self
	while current ~= nil do
		current:addParentOffset(input)
		current = current.parent
	end
	return input
end

-- Updates wave coverage of bases.
function Planet.updateBaseCoverage(self: Planet)
	for _, sector in self.sectors do
		local sum = 1
		for _, other in sector:near() do
			if other.generateEnemyBase then
				sum = f32(sum + f32(0.9))
			end
		end

		if sector:hasEnemyBase() then
			sum = f32(sum + f32(0.88))
		end

		sector.threat = if sector.preset == nil
				or (not sector.preset.requireUnlock and sector.preset.difficulty == 0)
			then Num.max(Num.min(f32(sum / 5), f32(1.2)), f32(0.3)) -- low threat sectors are pointless
			else Mathf.clamp(f32(sector.preset.difficulty / 10))
	end
end

-- @return the supplied matrix with transformation applied.
function Planet.getTransform(self: Planet, input: any): any
	return input:setToTranslation(self.position):rotate(Vec3.Y, self:getRotation())
end

-- Regenerates the planet mesh.
function Planet.reloadMesh(self: Planet)
	if (require :: any)("../Vars").headless then
		return
	end

	-- One that nobody has seen is made as it is when somebody does, or once more if it is being made.
	if self.unmade then
		self.outdated = true
		return
	end

	if self.mesh ~= nil then
		self.mesh:dispose()
	end
	self.mesh = self.meshLoader()
end

function Planet.reloadMeshAsync(self: Planet)
	if (require :: any)("../Vars").headless then
		return
	end

	if self.unmade then
		self.outdated = true
		return
	end

	Threads.beside(function()
		local newMesh = self.meshLoader()

		Core.app:post(function()
			if self.mesh ~= nil then
				self.mesh:dispose()
			end
			self.mesh = newMesh
		end)
	end)
end

function Planet.load(self: Planet)
	UnlockableContent.load(self)

	if not (require :: any)("../Vars").headless then
		-- An asteroid's mesh is a small one, and says what color its icon has.
		self.unmade = Planet.later and self.grid ~= nil
		if not self.unmade then
			self.mesh = self.meshLoader()
			self.cloudMesh = self.cloudMeshLoader()
			if self.grid ~= nil then
				self.gridMesh = self.gridMeshLoader()
			end
		end
	end
end

-- Not upstream's: with Planet.later, has a planet's meshes made if they aren't yet. What draws one calls it, and a host may before,
-- beside its frames.
function Planet.loadMeshes(self: Planet)
	if not self.unmade then
		return
	end
	-- Whoever comes first while this rests has made them.
	self.outdated = false
	local mesh, cloudMesh, gridMesh = self.meshLoader(), self.cloudMeshLoader(), self.gridMeshLoader()
	-- The grid that they share.
	PlanetGrid.release()
	if self.unmade then
		self.unmade = false
		self.mesh, self.cloudMesh, self.gridMesh = mesh, cloudMesh, gridMesh
		if self.outdated then
			self:reloadMeshAsync()
		end
		return
	end
	mesh:dispose()
	if cloudMesh ~= nil then
		cloudMesh:dispose()
	end
	gridMesh:dispose()
end

function Planet.init(self: Planet)
	UnlockableContent.init(self)
	Planet.applyDefaultRules(self, self.campaignRules)
	if Core.settings ~= nil then
		self:loadRules()
		self:loadStats()
	end

	if self.techTree == nil then
		local TechTree = (require :: any)("../content/TechTree")
		self.techTree = TechTree.roots:find(function(n: any)
			return n.planet == self
		end)
	end

	if self.techTree ~= nil and self.autoAssignPlanet then
		self.techTree:addDatabaseTab(self)
		self.techTree:addPlanet(self)
	end

	ensureSectors(self)

	if Core.settings ~= nil then
		for _, sector in self.sectors do
			sector:loadInfo()
		end
	end

	if self.generator ~= nil then
		-- generateSector is PlanetGenerator's empty default, and no planet generator overrides it. A generator that isn't
		-- one of the game's (a test's, or a mod's before its class is known) has none to run.
		if type((self.generator :: any).generateSector) == "function" then
			for _, sector in self.sectors do
				self.generator:generateSector(sector)
			end
		end

		self:updateBaseCoverage()
	end

	self.clipRadius = Num.max(self.clipRadius, f32(f32(self.radius + self.atmosphereRadOut) + 0.5))
end

function Planet.getData(self: Planet): any?
	if self.loadPlanetData and self.data == nil then
		local file = (require :: any)("../Vars").tree:get("planets/" .. self.name .. ".json")
		if file:exists() then
			-- JsonIO needs the content's classes, this one's included.
			local JsonIO = (require :: any)("../io/JsonIO")
			local data = JsonIO.read(Class.forName("mindustry.type.Planet$PlanetData"), file:readString())
			self.data = data
			for _, i in data.attackSectors do
				if i >= 0 and i < self.sectors.size then
					self.sectors:get(i).generateEnemyBase = true
				end
			end
		end
	end

	return self.data
end

-- getSector(tile): the sector at a tile position. getSector(ray) and getSector(ray, radius): the sector that is hit by
-- this ray, or null if nothing intersects it.
function Planet.getSector(self: Planet, target: any, radius: number?): any?
	if getmetatable(target) ~= Ray then
		return self.sectors:get(target.id)
	end
	local length = if radius == nil then self.radius else radius
	local vec = self:intersect(target, length)
	if vec == nil then
		return nil
	end
	vec:sub(self.position):rotate(Vec3.Y, self:getRotation())
	return self.sectors:minFloatf(function(t: any): number
		return Tmp.v31:set(t.tile.v):setLength(length):dst2(vec)
	end)
end

-- @return the sector that is hit by this ray, or null if nothing intersects it.
function Planet.intersect(self: Planet, ray: any, radius: number): any?
	local found = Intersector3D.intersectRaySphere(ray, self.position, radius, intersectResult)
	if not found then
		return nil
	end
	return intersectResult
end

-- Planets cannot be viewed in the database dialog.
function Planet.isHidden(_self: Planet): boolean
	return true
end

function Planet.getContentType(_self: Planet): any
	return ContentType.planet
end

function Planet.isVisible(self: Planet): boolean
	return self.visible
end

function Planet.draw(self: Planet, params: any, projection: any, transform: any)
	self:loadMeshes()
	self.mesh:render(params, projection, transform)
end

function Planet.drawAtmosphere(self: Planet, atmosphere: any, cam: any)
	-- atmosphere does not contribute to depth buffer
	Gl.depthMask(false)

	Blending.additive:apply()

	Shaders.atmosphere.camera = cam
	Shaders.atmosphere.planet = self
	Shaders.atmosphere:bind()
	Shaders.atmosphere:apply()

	atmosphere:render(Shaders.atmosphere, Gl.triangles)

	Blending.normal:apply()

	Gl.depthMask(true)
end

function Planet.drawClouds(self: Planet, params: any, projection: any, transform: any)
	self:loadMeshes()
	if self.cloudMesh ~= nil then
		self.cloudMesh:render(params, projection, transform)
	end
end

-- Draws sector borders. Supply the batch with triangle vertices.
function Planet.drawBorders(self: Planet, batch: any, sector: any, base: any, alpha: number)
	self:drawSides(batch, sector, Planet.sidesColor(base, alpha))
end

-- The color that a sector's borders have now, in Tmp.c1.
function Planet.sidesColor(base: any, alpha: number): any
	return Tmp.c1:set(base):aFloat(f32(f32(f32(base.a + f32(0.3)) + Mathf.absin(Time.globalTime, 5, f32(0.3))) * alpha))
end

-- The rest of drawBorders, apart for who keeps the shape (PlanetMarks).
function Planet.drawSides(self: Planet, batch: any, sector: any, color: any)
	local r1 = self.radius
	local r2 = f32(f32(outlineRad() * self.radius) + f32(0.001))

	local corners = sector.tile.corners
	for i = 1, #corners do
		local c, next = corners[i], corners[i % #corners + 1]

		Tmp.v31:set(c.v):setLength(r2)
		Tmp.v32:set(next.v):setLength(r2)
		Tmp.v33:set(c.v):setLength(r1)

		batch:tri2(Tmp.v31, Tmp.v32, Tmp.v33, color)

		Tmp.v31:set(next.v):setLength(r2)
		Tmp.v32:set(next.v):setLength(r1)
		Tmp.v33:set(c.v):setLength(r1)

		batch:tri2(Tmp.v31, Tmp.v32, Tmp.v33, color)
	end
end

-- The vertices of a sector's plane by their distance from the planet's middle, as a batch has them: a place and a color each. They
-- are the same in each frame, and a planet has hundreds of them.
local planes: { [any]: { [number]: { number } } } = setmetatable({}, { __mode = "k" }) :: any

-- Draws sector plane. Supply the batch with triangle vertices.
function Planet.fill(self: Planet, batch: any, sector: any, color: any, offset: number)
	local rr = f32(f32(outlineRad() * self.radius) + offset)
	local own = planes[sector]
	if own == nil then
		own = {}
		planes[sector] = own
	end
	local plane = own[rr]
	local bits = color:toFloatBits()
	if plane == nil then
		local corners = sector.tile.corners
		local much = #corners
		local made = table.create(much * 12, bits)
		-- Each corner is in two of the triangles, and the middle in all.
		local function put(at: any, first: number, second: number)
			local v = Tmp.v31:set(at):setLength(rr)
			made[first + 1], made[first + 2], made[first + 3] = v.x, v.y, v.z
			made[second + 1], made[second + 2], made[second + 3] = v.x, v.y, v.z
		end
		for i = 1, much do
			put(corners[i].v, (i - 1) * 12, (i - 2) % much * 12 + 4)
		end
		put(sector.tile.v, 8, 8)
		for i = 2, much do
			table.move(made, 9, 11, i * 12 - 3)
		end
		plane = made
		own[rr] = plane
	elseif plane[4] ~= bits then
		for i = 4, #plane, 4 do
			plane[i] = bits
		end
	end
	batch:vertexAll(plane)
end

-- Draws sector when selected. Supply the batch with triangle vertices.
function Planet.drawSelection(self: Planet, batch: any, sector: any, color: any, stroke: number, length: number)
	local arad = f32(f32(outlineRad() + length) * self.radius)

	local corners, v = sector.tile.corners, sector.tile.v
	for i = 1, #corners do
		local next = corners[i % #corners + 1]
		local curr = corners[i]

		next.v:scl(arad)
		curr.v:scl(arad)
		v:scl(arad)

		Tmp.v31:set(curr.v):sub(v):setLength(f32(curr.v:dst(v) - stroke)):add(v)
		Tmp.v32:set(next.v):sub(v):setLength(f32(next.v:dst(v) - stroke)):add(v)

		batch:quad(curr.v, next.v, Tmp.v32, Tmp.v31, color)

		v:scl(f32(1 / arad))
		next.v:scl(f32(1 / arad))
		curr.v:scl(f32(1 / arad))
	end
end

-- Renders sector outlines.
function Planet.renderSectors(self: Planet, batch: any, cam: any, params: any)
	-- apply transformed position
	batch:proj():mul(self:getTransform(mat))

	if params.renderer ~= nil then
		params.renderer:renderSectors(self)
	end

	-- render sector grid
	local scaledOutlineRad = f32(outlineRad() * self.radius)
	self:loadMeshes()
	local mesh = self.gridMesh
	local shader = Shaders.planetGrid
	local tile = self:intersect(cam:getMouseRay(), scaledOutlineRad)
	shader.mouse:lerp(
		if tile == nil then Vec3.Zero else tile:sub(self.position):rotate(Vec3.Y, self:getRotation()),
		f32(0.2)
	)

	shader:bind()
	shader:setUniformMatrix4("u_proj", cam.combined.val)
	shader:setUniformMatrix4("u_trans", self:getTransform(mat).val)
	shader:apply()
	mesh:render(shader, Gl.lines)
end

-- The curve of an arc over the planet, in Tmp.bz3 and points.
local function setCurve(self: Planet, a: any, b: any, length: number)
	-- increase curve height when on opposite side of planet, so it doesn't tunnel through
	local scaledOutlineRad = f32(outlineRad() * self.radius)
	local dot = f32(1 - f32(f32(Tmp.v32:set(a):nor():dot(Tmp.v33:set(b):nor()) + 1) / 2))

	local avg = Tmp.v31:set(b):add(a):scl(0.5)
	avg:setLength(f32(f32(self.radius * f32(1 + length)) + f32(dot * f32(1.35))))

	points:clear()
	points:addAll({
		Tmp.v33:set(b):setLength(scaledOutlineRad),
		Tmp.v31,
		Tmp.v34:set(a):setLength(scaledOutlineRad),
	})
	Tmp.bz3:set(points)
end

-- Draws an arc from one point to another on the planet.
function Planet.drawArc(
	self: Planet,
	batch: any,
	a: any,
	b: any,
	from: any,
	to: any,
	length: number,
	timeScale: number,
	pointCount: number
)
	setCurve(self, a, b, length)

	for i = 0, pointCount do
		local f = f32(i / pointCount)
		Tmp.c1:set(from):lerp(to, math.fmod(f32(f + f32(Time.globalTime / timeScale)), 1))
		batch:color(Tmp.c1)
		batch:vertex(Tmp.bz3:valueAt(Tmp.v32, f))
	end
	batch:flush(Gl.lineStrip)
end

-- Draws an arc from one point to another on the planet. Has thickness.
function Planet.drawArcLine(
	self: Planet,
	batch: any,
	a: any,
	b: any,
	from: any,
	to: any,
	length: number,
	timeScale: number,
	pointCount: number,
	stroke: number
)
	setCurve(self, a, b, length)

	local normal = tmpNormal
	local point1, point2, point3 = points:get(0), points:get(1), points:get(2)
	normal
		:set(point1)
		:sub(point2)
		:crs(f32(point2.x - point3.x), f32(point2.y - point3.y), f32(point2.z - point3.z))
		:nor()

	for i = 0, pointCount do
		local f = f32(i / pointCount)
		Tmp.c1:set(from):lerp(to, math.fmod(f32(f + f32(Time.globalTime / timeScale)), 1))
		batch:color(Tmp.c1)
		batch:vertex(Tmp.bz3:valueAt(Tmp.v32, f):add(normal, stroke))
		batch:color(Tmp.c1)
		batch:vertex(Tmp.bz3:valueAt(Tmp.v32, f):add(normal, -stroke))
	end
	Gl.disable(Gl.cullFaceCap)
	batch:flush(Gl.triangleStrip)
	Gl.enable(Gl.cullFaceCap)
end

function Planet.lookAt(self: Planet, sector: any, out: any): any
	return out:set(sector.tile.v):rotate(Vec3.Y, -self:getRotation())
end

function Planet.project(self: Planet, sector: any, cam: any, out: any): any
	return cam:project(
		out:set(sector.tile.v)
			:setLength(f32(outlineRad() * self.radius))
			:rotate(Vec3.Y, -self:getRotation())
			:add(self.position)
	)
end

function Planet.setPlane(self: Planet, sector: any, projector: any)
	local rotation = -self:getRotation()
	local length = f32(0.01)
	local v = sector.tile.v

	projector:setPlane(
		-- origin on sector position
		Tmp.v33
			:set(v)
			:setLength(f32(f32(outlineRad() + length) * self.radius))
			:rotate(Vec3.Y, rotation)
			:add(self.position),
		-- face up
		sector.plane:project(Tmp.v32:set(v):add(Vec3.Y)):sub(v, self.radius):rotate(Vec3.Y, rotation):nor(),
		-- right vector
		Tmp.v31:set(Tmp.v32):rotate(Vec3.Y, -rotation):add(v):rotate(v, 90):sub(v):rotate(Vec3.Y, rotation):nor()
	)
end

function Planet.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Planet then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Data indicating attack sector positions and sector mappings.
local PlanetData = {}
PlanetData.__index = PlanetData
Planet.PlanetData = PlanetData

function PlanetData.new(): any
	return setmetatable({
		presets = ObjectIntMap.new(),
		attackSectors = {},
	}, PlanetData)
end

return Planet
