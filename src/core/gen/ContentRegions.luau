--!strict
-- Rodustry: original file (GPL-3.0).
-- The regions a content class loads by name: mindustry.gen.ContentRegions, which upstream's annotation processor
-- generates from the @Load annotations on those fields. loadRegions sets them, for Block.load.
--
-- In a name, "@" is the content's name, "@size" a block's size, and "#" the index in an array ("#1" and "#2" in an
-- array of arrays). A region the atlas hasn't is its fallback, or the atlas' error region.
--
-- ShockMine has a teamRegion of its own beside Block's. A Luau table has one field of a name, so ShockMine's is
-- teamTopRegion.
local Core = require("../arc/Core")

local ContentRegions = {}

export type Region = { fallback: string?, lengths: { number }?, [number]: string }

local NONE: { Region } = {}

-- By class: each field, and the name of its region.
ContentRegions.regions = {
	["mindustry.world.blocks.campaign.Accelerator"] = {
		{ "arrowRegion", "@-launch-arrow", fallback = "launch-arrow" },
		{ "selectArrowRegion", "select-arrow-small" },
	},
	["mindustry.world.blocks.defense.AutoDoor"] = {
		{ "openRegion", "@-open" },
	},
	["mindustry.world.blocks.production.BeamDrill"] = {
		{ "laser", "@-beam", fallback = "drill-laser" },
		{ "laserEnd", "@-beam-end", fallback = "drill-laser-end" },
		{ "laserCenter", "@-beam-center", fallback = "drill-laser-center" },
		{ "laserBoost", "@-beam-boost", fallback = "drill-laser-boost" },
		{ "laserEndBoost", "@-beam-boost-end", fallback = "drill-laser-boost-end" },
		{ "laserCenterBoost", "@-beam-boost-center", fallback = "drill-laser-boost-center" },
		{ "topRegion", "@-top" },
		{ "glowRegion", "@-glow" },
	},
	["mindustry.world.blocks.power.BeamNode"] = {
		{ "laser", "@-beam", fallback = "power-beam" },
		{ "laserEnd", "@-beam-end", fallback = "power-beam-end" },
	},
	["mindustry.world.Block"] = {
		{ "customShadowRegion", "@-shadow" },
		{ "teamRegion", "@-team" },
	},
	["mindustry.world.blocks.defense.BuildTurret"] = {
		{ "baseRegion", "@-base", fallback = "block-@size" },
		{ "glowRegion", "@-glow" },
	},
	["mindustry.world.blocks.production.BurstDrill"] = {
		{ "topInvertRegion", "@-top-invert" },
		{ "glowRegion", "@-glow" },
		{ "arrowRegion", "@-arrow" },
		{ "arrowBlurRegion", "@-arrow-blur" },
	},
	["mindustry.world.blocks.logic.CanvasBlock"] = {
		{ "side1", "@-side1" },
		{ "side2", "@-side2" },
		{ "corner1", "@-corner1" },
		{ "corner2", "@-corner2" },
	},
	["mindustry.world.blocks.environment.CharacterOverlay"] = {
		{ "letterRegions", "character-overlay#", lengths = { 64 } },
	},
	["mindustry.world.blocks.environment.Cliff"] = {
		{ "cliffs", "cliffmask#", lengths = { 256 } },
	},
	["mindustry.world.blocks.liquid.Conduit"] = {
		{ "topRegions", "@-top-#", lengths = { 5 } },
		{ "botRegions", "@-bottom-#", fallback = "conduit-bottom-#", lengths = { 5 } },
		{ "capRegion", "@-cap" },
	},
	["mindustry.world.blocks.distribution.Conveyor"] = {
		{ "regions", "@-#1-#2", lengths = { 7, 4 } },
	},
	["mindustry.world.blocks.storage.CoreBlock"] = {
		{ "thruster1", "@-thruster1", fallback = "clear-effect" },
		{ "thruster2", "@-thruster2", fallback = "clear-effect" },
	},
	["mindustry.world.blocks.distribution.DirectionBridge"] = {
		{ "bridgeRegion", "@-bridge" },
		{ "bridgeBotRegion", "@-bridge-bottom" },
		{ "bridgeLiquidRegion", "@-bridge-liquid" },
		{ "arrowRegion", "@-arrow" },
		{ "dirRegion", "@-dir" },
	},
	["mindustry.world.blocks.distribution.DirectionLiquidBridge"] = {
		{ "bottomRegion", "@-bottom" },
	},
	["mindustry.world.blocks.distribution.DirectionalUnloader"] = {
		{ "centerRegion", "@-center", fallback = "unloader-center" },
		{ "topRegion", "@-top" },
		{ "arrowRegion", "@-arrow" },
	},
	["mindustry.world.blocks.defense.Door"] = {
		{ "openRegion", "@-open" },
	},
	["mindustry.world.blocks.production.Drill"] = {
		{ "rimRegion", "@-rim" },
		{ "rotatorRegion", "@-rotator" },
		{ "topRegion", "@-top" },
		{ "itemRegion", "@-item", fallback = "drill-item-@size" },
	},
	["mindustry.world.blocks.distribution.Duct"] = {
		{ "topRegions", "@-top-#", lengths = { 5 } },
		{ "botRegions", "@-bottom-#", fallback = "duct-bottom-#", lengths = { 5 } },
		{ "capRegion", "@-cap" },
	},
	["mindustry.world.blocks.distribution.DuctJunction"] = {
		{ "bottomRegion", "@-bottom" },
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.distribution.DuctRouter"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.defense.ForceProjector"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.distribution.ItemBridge"] = {
		{ "endRegion", "@-end" },
		{ "bridgeRegion", "@-bridge" },
		{ "arrowRegion", "@-arrow" },
	},
	["mindustry.world.blocks.production.ItemIncinerator"] = {
		{ "liquidRegion", "@-liquid" },
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.campaign.LandingPad"] = {
		{ "podRegion", "@-pod", fallback = "advanced-launch-pad-pod" },
	},
	["mindustry.world.blocks.campaign.LaunchPad"] = {
		{ "lightRegion", "@-light" },
		{ "podRegion", "@-pod", fallback = "launchpod" },
		{ "previewRegion", "@-preview", fallback = "@" },
	},
	["mindustry.world.blocks.power.LightBlock"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.liquid.LiquidBlock"] = {
		{ "liquidRegion", "@-liquid" },
		{ "topRegion", "@-top" },
		{ "bottomRegion", "@-bottom" },
	},
	["mindustry.world.blocks.sandbox.LiquidSource"] = {
		{ "crossRegion", "cross" },
		{ "bottomRegion", "source-bottom" },
	},
	["mindustry.world.blocks.power.LongPowerNode"] = {
		{ "glow", "@-glow" },
	},
	["mindustry.world.blocks.distribution.MassDriver"] = {
		{ "baseRegion", "@-base" },
	},
	["mindustry.world.blocks.defense.MendProjector"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.power.NuclearReactor"] = {
		{ "topRegion", "@-top" },
		{ "lightsRegion", "@-lights" },
	},
	["mindustry.world.blocks.defense.OverdriveProjector"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.distribution.OverflowDuct"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.payloads.PayloadConveyor"] = {
		{ "topRegion", "@-top" },
		{ "edgeRegion", "@-edge" },
	},
	["mindustry.world.blocks.payloads.PayloadLoader"] = {
		{ "overRegion", "@-over" },
	},
	["mindustry.world.blocks.payloads.PayloadMassDriver"] = {
		{ "baseRegion", "@-base" },
		{ "capRegion", "@-cap" },
		{ "leftRegion", "@-left" },
		{ "rightRegion", "@-right" },
		{ "capOutlineRegion", "@-cap-outline" },
		{ "leftOutlineRegion", "@-left-outline" },
		{ "rightOutlineRegion", "@-right-outline" },
		{ "arrow", "bridge-arrow" },
	},
	["mindustry.world.blocks.payloads.PayloadRouter"] = {
		{ "overRegion", "@-over" },
	},
	["mindustry.world.blocks.defense.turrets.PointDefenseTurret"] = {
		{ "baseRegion", "@-base", fallback = "block-@size" },
	},
	["mindustry.world.blocks.power.PowerDiode"] = {
		{ "arrow", "@-arrow" },
	},
	["mindustry.world.blocks.power.PowerNode"] = {
		{ "laser", "@-laser", fallback = "laser" },
		{ "laserEnd", "@-laser-end", fallback = "laser-end" },
	},
	["mindustry.world.blocks.defense.Radar"] = {
		{ "baseRegion", "@-base" },
		{ "glowRegion", "@-glow" },
	},
	["mindustry.world.blocks.units.RepairTower"] = {
		{ "glow", "@-glow" },
	},
	["mindustry.world.blocks.units.RepairTurret"] = {
		{ "baseRegion", "@-base", fallback = "block-@size" },
		{ "laser", "laser-white" },
		{ "laserEnd", "laser-white-end" },
		{ "laserTop", "laser-top" },
		{ "laserTopEnd", "laser-top-end" },
	},
	["mindustry.world.blocks.environment.RuneOverlay"] = {
		{ "letterRegions", "@#", fallback = "rune-overlay#", lengths = { 109 } },
	},
	["mindustry.world.blocks.environment.SeaBush"] = {
		{ "botRegion", "@-bot", fallback = "@" },
		{ "centerRegion", "@-center" },
	},
	["mindustry.world.blocks.defense.ShieldWall"] = {
		{ "glowRegion", "@-glow" },
	},
	["mindustry.world.blocks.defense.ShockMine"] = {
		{ "teamTopRegion", "@-team-top" },
	},
	["mindustry.world.blocks.defense.ShockwaveTower"] = {
		{ "heatRegion", "@-heat" },
	},
	["mindustry.world.blocks.production.SolidPump"] = {
		{ "rotatorRegion", "@-rotator" },
	},
	["mindustry.world.blocks.distribution.Sorter"] = {
		{ "cross", "@-cross", fallback = "cross-full" },
	},
	["mindustry.world.blocks.distribution.StackConveyor"] = {
		{ "regions", "@-#", lengths = { 3 } },
		{ "edgeRegion", "@-edge" },
		{ "stackRegion", "@-stack" },
		{ "glowRegion", "@-glow" },
		{ "edgeGlowRegion", "@-edge-glow", fallback = "@-glow" },
	},
	["mindustry.world.blocks.distribution.StackRouter"] = {
		{ "glowRegion", "@-glow", fallback = "arrow-glow" },
	},
	["mindustry.world.blocks.environment.StaticWall"] = {
		{ "large", "@-large" },
	},
	["mindustry.world.blocks.logic.SwitchBlock"] = {
		{ "onRegion", "@-on" },
	},
	["mindustry.world.blocks.defense.TargetDummy"] = {
		{ "tetherEnd", "@-tether-end", fallback = "@" },
		{ "tether", "@-tether", fallback = "@" },
		{ "previewRegion", "@-preview", fallback = "@" },
	},
	["mindustry.world.blocks.defense.Thruster"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.logic.TileableLogicDisplay"] = {
		{ "tileRegion", "@-#", lengths = { 47 } },
		{ "backRegion", "@-back" },
	},
	["mindustry.world.blocks.defense.turrets.TractorBeamTurret"] = {
		{ "baseRegion", "@-base", fallback = "block-@size" },
		{ "laser", "@-laser" },
		{ "laserStart", "@-laser-start", fallback = "@-laser-end" },
		{ "laserEnd", "@-laser-end" },
	},
	["mindustry.world.blocks.environment.TreeBlock"] = {
		{ "shadow", "@-shadow" },
	},
	["mindustry.world.blocks.units.UnitAssembler"] = {
		{ "sideRegion1", "@-side1" },
		{ "sideRegion2", "@-side2" },
	},
	["mindustry.world.blocks.units.UnitAssemblerModule"] = {
		{ "sideRegion1", "@-side1" },
		{ "sideRegion2", "@-side2" },
	},
	["mindustry.world.blocks.units.UnitCargoUnloadPoint"] = {
		{ "topRegion", "@-top" },
	},
	["mindustry.world.blocks.storage.Unloader"] = {
		{ "centerRegion", "@-center", fallback = "unloader-center" },
	},
	["mindustry.world.blocks.power.VariableReactor"] = {
		{ "lightsRegion", "@-lights" },
	},
	["mindustry.world.blocks.production.WallCrafter"] = {
		{ "topRegion", "@-top" },
		{ "rotatorBottomRegion", "@-rotator-bottom" },
		{ "rotatorRegion", "@-rotator" },
	},
} :: { [string]: { Region } }

-- The regions by class module, made on first use: the classes are loaded by then.
local byClass: { [any]: { Region } }? = nil

local function classes(): { [any]: { Region } }
	if byClass == nil then
		local ContentData = (require :: any)("../content/ContentData")
		local found = {}
		for name, regions in ContentRegions.regions do
			local class = ContentData.module(name) or error(`ContentRegions: {name} isn't ported`)
			found[class] = regions
		end
		byClass = found
	end
	return byClass :: { [any]: { Region } }
end

local function named(name: string, content: any, first: number?, second: number?): string
	local out = string.gsub(name, "[@#]%w*", function(key: string): string
		if key == "@size" then
			return tostring(content.size)
		elseif string.sub(key, 1, 1) == "@" then
			return content.name .. string.sub(key, 2)
		elseif key == "#2" then
			return tostring(second)
		end
		return tostring(first)
	end)
	return out
end

local function find(region: Region, content: any, first: number?, second: number?): any
	local name = named(region[2], content, first, second)
	if region.fallback ~= nil then
		return Core.atlas:find(name, named(region.fallback, content, first, second))
	end
	return Core.atlas:find(name)
end

function ContentRegions.loadRegions(content: any)
	local byClass = classes()
	local class = getmetatable(content)
	while class ~= nil do
		for _, region in byClass[class] or NONE do
			local lengths = region.lengths
			local value: any
			if lengths == nil then
				value = find(region, content)
			else
				value = table.create(lengths[1])
				for i = 0, lengths[1] - 1 do
					if lengths[2] == nil then
						value[i + 1] = find(region, content, i)
					else
						local row = table.create(lengths[2])
						for j = 0, lengths[2] - 1 do
							row[j + 1] = find(region, content, i, j)
						end
						value[i + 1] = row
					end
				end
			end
			content[region[1]] = value
		end
		class = getmetatable(class)
	end
end

return ContentRegions
