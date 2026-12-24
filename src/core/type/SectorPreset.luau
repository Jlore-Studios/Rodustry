--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/SectorPreset.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: init makes a dumped preset's generator and map.

-- A preset campaign sector: groundZero, saltFlats. The planet's grid owns the Sector (the tile, its save); the
-- preset is the content that names it, sets its rules and unlocks it in the tech tree.
--
-- The translation:
--   - The four constructors are new(name, fileName?, planet?, sector?), for the base game's two forms, and
--     newModded(name, fileName?, mod), for the two mod forms (LoadedMod). The mod form
--     differs from the planet form by its argument's type, so it takes a name of its own (CLAUDE.md, rule 3).
--   - initialize(planet, sector) and initialize(planet, sector, override) are one method, override defaulting to
--     false. ContentData never calls it: the dump's entries already name the planet and the sector, and init makes
--     the generator from the map as it is dumped, so that the content loads without reading every map's file.
--   - Java's % on the sector index is Num.imod: a -1 (unassigned) must stay -1, where Luau's % would wrap it.
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local Fi = require("../arc/files/Fi")
local FileMapGenerator = require("../maps/generators/FileMapGenerator")
local FileType: any = require("../arc/Files").FileType
local Log = require("../arc/util/Log")
local MultiPacker = require("../graphics/MultiPacker")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Seq = require("../arc/struct/Seq")
local StringMap = require("../arc/struct/StringMap")
local UnlockableContent = require("../ctype/UnlockableContent")
local Vars = require("../Vars")

local SectorPreset = setmetatable({}, UnlockableContent)
SectorPreset.__index = SectorPreset

export type SectorPreset = any

-- SectorPreset(name, planet, sector), SectorPreset(name, fileName, planet, sector), and SectorPreset(name), whose
-- planet and sector the dump fills. With a planet and a sector, it initializes, as Java's constructors do.
function SectorPreset.construct(self: SectorPreset, name: string, fileName: string?, planet: any?, sector: number?)
	UnlockableContent.construct(self, name)
	-- Map generator. Made by initialize when the preset has none.
	self.generator = nil
	self.planet = nil
	self.sector = nil
	self.captureWave = 0
	-- Sets the win wave from the capture wave when the planet applies its rules.
	self.rules = function(rules: any)
		rules.winWave = self.captureWave
	end
	-- Difficulty, 0-10.
	self.difficulty = 0
	self.startWaveTimeMultiplier = 2
	self.addStartingItems = false
	self.noLighting = false
	-- If true, this is the last sector in its planetary campaign.
	self.isLastSector = false
	-- If true, this sector must be unlocked before landing is permitted.
	self.requireUnlock = true
	-- If true, the icon and name is shown, even when it's a 'hidden' always-unlocked sector.
	self.showHidden = false
	self.showSectorLandInfo = true
	-- If true, uses this sector's launch fields instead.
	self.overrideLaunchDefaults = false
	-- Whether to allow users to specify a custom launch schematic for this map.
	self.allowLaunchSchematics = false
	-- Whether to allow users to specify the resources they take to this map.
	self.allowLaunchLoadout = false
	-- If true, switches to attack mode after waves end.
	self.attackAfterWaves = false
	-- The original position of this sector; used for migration. Internal use for vanilla campaign only!
	self.originalPosition = 0
	-- Sectors that prevent this sector from being landed on until they are completed.
	self.shieldSectors = Seq.new()
	-- Set to false to disable outline generation.
	self.outline = true
	self.outlineRadius = 5
	self.outlineColor = Pal.gray

	-- The constructor's bodies.
	self.fileName = fileName
	if planet ~= nil and sector ~= nil then
		self:initialize(planet, sector)
	end
end

function SectorPreset.new(name: string, fileName: string?, planet: any?, sector: number?): SectorPreset
	local self = setmetatable({}, SectorPreset)
	SectorPreset.construct(self, name, fileName, planet, sector)
	return self
end

-- SectorPreset(name, mod) and SectorPreset(name, fileName, mod): internal use only, for mods.
function SectorPreset.newModded(name: string, fileName: string?, mod: any?): SectorPreset
	local self = SectorPreset.new(name, fileName)
	if mod ~= nil then
		self.minfo.mod = mod
	end
	return self
end

function SectorPreset.initialize(self: SectorPreset, planet: any, sector: number, override: boolean?)
	local noOverride = if override ~= nil then override else false
	self.planet = planet
	if self.generator == nil then
		self.generator = FileMapGenerator.new(self.fileName or self.name, self)
	end
	self.originalPosition = sector
	if not noOverride then
		-- auto remap based on data
		local data = planet:getData()
		if data ~= nil then
			sector = data.presets:get(self.name, sector)
		end
	end
	sector = Num.imod(sector, planet.sectors.size)
	self.sector = planet.sectors:get(if sector == -1 then 0 else sector)

	if sector ~= -1 then
		planet:preset(sector, self)
	else
		Log.warn("Preset '@' doesn't have a sector assigned.", { self.name })
	end
end

function SectorPreset.removeContent(self: SectorPreset)
	UnlockableContent.removeContent(self)
	if self.sector ~= nil and self.sector.preset == self then
		self.sector.preset = nil
	end
end

-- The planet's own sector for a dumped one: ContentData fills a preset's sector and shieldSectors as plain
-- tables of their own, while upstream's are the planet's Sector objects themselves, so each is pointed
-- at its planet's (Planet.ensureSectors gives those their class, in place). A sector whose planet's table it
-- already is passes through.
local function resolve(sector: any): any
	if type(sector) ~= "table" or type(sector.planet) ~= "table" or type(sector.id) ~= "number" then
		return sector
	end
	local planet = sector.planet
	if planet.sectors == nil or sector.id >= planet.sectors.size then
		return sector
	end
	return planet.sectors:get(sector.id)
end

-- The Map a preset's generator reads from its file, from the dump's record of it. The record doesn't name the file.
local function mapOf(self: SectorPreset, dumped: any): any
	local name = self.fileName or self.name
	local file: any
	if Vars.tree ~= nil then
		file = Vars.tree:get("maps/" .. FileMapGenerator.find(name, self) .. "." .. Vars.mapExtension)
	else
		-- The content can load without the game's files, where Java has them always.
		file = Fi.new(`maps/{self.planet.name}/{name}.{Vars.mapExtension}`, FileType.internal)
	end
	local tags = StringMap.new()
	for _, entry in dumped.tags["$map"] do
		tags:put(entry[1], entry[2])
	end
	return (require :: any)("../maps/Map").new(
		file,
		dumped.width,
		dumped.height,
		tags,
		dumped.custom,
		dumped.version,
		dumped.build
	)
end

-- What Java's constructors have done by the time that the content is made: the saves are read before its init, and find
-- their sectors by this.
function SectorPreset.resolveSectors(self: SectorPreset)
	self.sector = resolve(self.sector)
	for i = 1, self.shieldSectors.size do
		self.shieldSectors:set(i - 1, resolve(self.shieldSectors:get(i - 1)))
	end
end

function SectorPreset.init(self: SectorPreset)
	UnlockableContent.init(self)

	-- The dump's presets never pass initialize, which makes upstream's generators.
	local dumped: any = self.generator
	if type(dumped) == "table" and dumped["$class"] == "mindustry.maps.generators.FileMapGenerator" then
		self.generator = FileMapGenerator.new(mapOf(self, dumped.map), self)
	end

	self:resolveSectors()

	-- note that sectors can only have one visual shield target
	for _, other in self.shieldSectors do
		other.shieldTarget = self.sector
	end
end

function SectorPreset.createIcons(self: SectorPreset, packer: any)
	UnlockableContent.createIcons(self, packer)

	if self.outline and Core.atlas:has("sector-" .. self.name) then
		self:makeOutline(
			MultiPacker.PageType.ui,
			packer,
			Core.atlas:find("sector-" .. self.name),
			false,
			self.outlineColor,
			self.outlineRadius,
			self.outlineRadius
		)
	end
end

function SectorPreset.loadIcon(self: SectorPreset)
	if Icon.terrain ~= nil then
		self.fullIcon = Core.atlas:find("sector-" .. self.name, Icon.terrain:getRegion())
		self.uiIcon = self.fullIcon
	end
end

function SectorPreset.isHidden(self: SectorPreset): boolean
	return self.description == nil
end

function SectorPreset.getContentType(_self: SectorPreset): any
	return ContentType.sector
end

function SectorPreset.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SectorPreset then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SectorPreset
