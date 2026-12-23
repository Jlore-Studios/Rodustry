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

export type Region = { field: string, name: string, fallback: string?, lengths: { number }? }

local NONE: { Region } = {}

-- By class: each field, and the name of its region.
ContentRegions.regions = {
	["mindustry.world.blocks.campaign.Accelerator"] = {
		{ field = "arrowRegion", name = "@-launch-arrow", fallback = "launch-arrow" },
		{ field = "selectArrowRegion", name = "select-arrow-small" },
	},
	["mindustry.world.blocks.defense.AutoDoor"] = {
		{ field = "openRegion", name = "@-open" },
	},
	["mindustry.world.blocks.production.BeamDrill"] = {
		{ field = "laser", name = "@-beam", fallback = "drill-laser" },
		{ field = "laserEnd", name = "@-beam-end", fallback = "drill-laser-end" },
		{ field = "laserCenter", name = "@-beam-center", fallback = "drill-laser-center" },
		{ field = "laserBoost", name = "@-beam-boost", fallback = "drill-laser-boost" },
		{ field = "laserEndBoost", name = "@-beam-boost-end", fallback = "drill-laser-boost-end" },
		{ field = "laserCenterBoost", name = "@-beam-boost-center", fallback = "drill-laser-boost-center" },
		{ field = "topRegion", name = "@-top" },
		{ field = "glowRegion", name = "@-glow" },
	},
	["mindustry.world.blocks.power.BeamNode"] = {
		{ field = "laser", name = "@-beam", fallback = "power-beam" },
		{ field = "laserEnd", name = "@-beam-end", fallback = "power-beam-end" },
	},
	["mindustry.world.Block"] = {
		{ field = "customShadowRegion", name = "@-shadow" },
		{ field = "teamRegion", name = "@-team" },
	},
	["mindustry.world.blocks.defense.BuildTurret"] = {
		{ field = "baseRegion", name = "@-base", fallback = "block-@size" },
		{ field = "glowRegion", name = "@-glow" },
	},
	["mindustry.world.blocks.production.BurstDrill"] = {
		{ field = "topInvertRegion", name = "@-top-invert" },
		{ field = "glowRegion", name = "@-glow" },
		{ field = "arrowRegion", name = "@-arrow" },
		{ field = "arrowBlurRegion", name = "@-arrow-blur" },
	},
	["mindustry.world.blocks.logic.CanvasBlock"] = {
		{ field = "side1", name = "@-side1" },
		{ field = "side2", name = "@-side2" },
		{ field = "corner1", name = "@-corner1" },
		{ field = "corner2", name = "@-corner2" },
	},
	["mindustry.world.blocks.environment.CharacterOverlay"] = {
		{ field = "letterRegions", name = "character-overlay#", lengths = { 64 } },
	},
	["mindustry.world.blocks.environment.Cliff"] = {
		{ field = "cliffs", name = "cliffmask#", lengths = { 256 } },
	},
	["mindustry.world.blocks.liquid.Conduit"] = {
		{ field = "topRegions", name = "@-top-#", lengths = { 5 } },
		{ field = "botRegions", name = "@-bottom-#", fallback = "conduit-bottom-#", lengths = { 5 } },
		{ field = "capRegion", name = "@-cap" },
	},
	["mindustry.world.blocks.distribution.Conveyor"] = {
		{ field = "regions", name = "@-#1-#2", lengths = { 7, 4 } },
	},
	["mindustry.world.blocks.storage.CoreBlock"] = {
		{ field = "thruster1", name = "@-thruster1", fallback = "clear-effect" },
		{ field = "thruster2", name = "@-thruster2", fallback = "clear-effect" },
	},
	["mindustry.world.blocks.distribution.DirectionBridge"] = {
		{ field = "bridgeRegion", name = "@-bridge" },
		{ field = "bridgeBotRegion", name = "@-bridge-bottom" },
		{ field = "bridgeLiquidRegion", name = "@-bridge-liquid" },
		{ field = "arrowRegion", name = "@-arrow" },
		{ field = "dirRegion", name = "@-dir" },
	},
	["mindustry.world.blocks.distribution.DirectionLiquidBridge"] = {
		{ field = "bottomRegion", name = "@-bottom" },
	},
	["mindustry.world.blocks.distribution.DirectionalUnloader"] = {
		{ field = "centerRegion", name = "@-center", fallback = "unloader-center" },
		{ field = "topRegion", name = "@-top" },
		{ field = "arrowRegion", name = "@-arrow" },
	},
	["mindustry.world.blocks.defense.Door"] = {
		{ field = "openRegion", name = "@-open" },
	},
	["mindustry.world.blocks.production.Drill"] = {
		{ field = "rimRegion", name = "@-rim" },
		{ field = "rotatorRegion", name = "@-rotator" },
		{ field = "topRegion", name = "@-top" },
		{ field = "itemRegion", name = "@-item", fallback = "drill-item-@size" },
	},
	["mindustry.world.blocks.distribution.Duct"] = {
		{ field = "topRegions", name = "@-top-#", lengths = { 5 } },
		{ field = "botRegions", name = "@-bottom-#", fallback = "duct-bottom-#", lengths = { 5 } },
		{ field = "capRegion", name = "@-cap" },
	},
	["mindustry.world.blocks.distribution.DuctJunction"] = {
		{ field = "bottomRegion", name = "@-bottom" },
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.distribution.DuctRouter"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.defense.ForceProjector"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.distribution.ItemBridge"] = {
		{ field = "endRegion", name = "@-end" },
		{ field = "bridgeRegion", name = "@-bridge" },
		{ field = "arrowRegion", name = "@-arrow" },
	},
	["mindustry.world.blocks.production.ItemIncinerator"] = {
		{ field = "liquidRegion", name = "@-liquid" },
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.campaign.LandingPad"] = {
		{ field = "podRegion", name = "@-pod", fallback = "advanced-launch-pad-pod" },
	},
	["mindustry.world.blocks.campaign.LaunchPad"] = {
		{ field = "lightRegion", name = "@-light" },
		{ field = "podRegion", name = "@-pod", fallback = "launchpod" },
		{ field = "previewRegion", name = "@-preview", fallback = "@" },
	},
	["mindustry.world.blocks.power.LightBlock"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.liquid.LiquidBlock"] = {
		{ field = "liquidRegion", name = "@-liquid" },
		{ field = "topRegion", name = "@-top" },
		{ field = "bottomRegion", name = "@-bottom" },
	},
	["mindustry.world.blocks.sandbox.LiquidSource"] = {
		{ field = "crossRegion", name = "cross" },
		{ field = "bottomRegion", name = "source-bottom" },
	},
	["mindustry.world.blocks.power.LongPowerNode"] = {
		{ field = "glow", name = "@-glow" },
	},
	["mindustry.world.blocks.distribution.MassDriver"] = {
		{ field = "baseRegion", name = "@-base" },
	},
	["mindustry.world.blocks.defense.MendProjector"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.power.NuclearReactor"] = {
		{ field = "topRegion", name = "@-top" },
		{ field = "lightsRegion", name = "@-lights" },
	},
	["mindustry.world.blocks.defense.OverdriveProjector"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.distribution.OverflowDuct"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.payloads.PayloadConveyor"] = {
		{ field = "topRegion", name = "@-top" },
		{ field = "edgeRegion", name = "@-edge" },
	},
	["mindustry.world.blocks.payloads.PayloadLoader"] = {
		{ field = "overRegion", name = "@-over" },
	},
	["mindustry.world.blocks.payloads.PayloadMassDriver"] = {
		{ field = "baseRegion", name = "@-base" },
		{ field = "capRegion", name = "@-cap" },
		{ field = "leftRegion", name = "@-left" },
		{ field = "rightRegion", name = "@-right" },
		{ field = "capOutlineRegion", name = "@-cap-outline" },
		{ field = "leftOutlineRegion", name = "@-left-outline" },
		{ field = "rightOutlineRegion", name = "@-right-outline" },
		{ field = "arrow", name = "bridge-arrow" },
	},
	["mindustry.world.blocks.payloads.PayloadRouter"] = {
		{ field = "overRegion", name = "@-over" },
	},
	["mindustry.world.blocks.defense.turrets.PointDefenseTurret"] = {
		{ field = "baseRegion", name = "@-base", fallback = "block-@size" },
	},
	["mindustry.world.blocks.power.PowerDiode"] = {
		{ field = "arrow", name = "@-arrow" },
	},
	["mindustry.world.blocks.power.PowerNode"] = {
		{ field = "laser", name = "@-laser", fallback = "laser" },
		{ field = "laserEnd", name = "@-laser-end", fallback = "laser-end" },
	},
	["mindustry.world.blocks.defense.Radar"] = {
		{ field = "baseRegion", name = "@-base" },
		{ field = "glowRegion", name = "@-glow" },
	},
	["mindustry.world.blocks.units.RepairTower"] = {
		{ field = "glow", name = "@-glow" },
	},
	["mindustry.world.blocks.units.RepairTurret"] = {
		{ field = "baseRegion", name = "@-base", fallback = "block-@size" },
		{ field = "laser", name = "laser-white" },
		{ field = "laserEnd", name = "laser-white-end" },
		{ field = "laserTop", name = "laser-top" },
		{ field = "laserTopEnd", name = "laser-top-end" },
	},
	["mindustry.world.blocks.environment.RuneOverlay"] = {
		{ field = "letterRegions", name = "@#", fallback = "rune-overlay#", lengths = { 109 } },
	},
	["mindustry.world.blocks.environment.SeaBush"] = {
		{ field = "botRegion", name = "@-bot", fallback = "@" },
		{ field = "centerRegion", name = "@-center" },
	},
	["mindustry.world.blocks.defense.ShieldWall"] = {
		{ field = "glowRegion", name = "@-glow" },
	},
	["mindustry.world.blocks.defense.ShockMine"] = {
		{ field = "teamTopRegion", name = "@-team-top" },
	},
	["mindustry.world.blocks.defense.ShockwaveTower"] = {
		{ field = "heatRegion", name = "@-heat" },
	},
	["mindustry.world.blocks.production.SolidPump"] = {
		{ field = "rotatorRegion", name = "@-rotator" },
	},
	["mindustry.world.blocks.distribution.Sorter"] = {
		{ field = "cross", name = "@-cross", fallback = "cross-full" },
	},
	["mindustry.world.blocks.distribution.StackConveyor"] = {
		{ field = "regions", name = "@-#", lengths = { 3 } },
		{ field = "edgeRegion", name = "@-edge" },
		{ field = "stackRegion", name = "@-stack" },
		{ field = "glowRegion", name = "@-glow" },
		{ field = "edgeGlowRegion", name = "@-edge-glow", fallback = "@-glow" },
	},
	["mindustry.world.blocks.distribution.StackRouter"] = {
		{ field = "glowRegion", name = "@-glow", fallback = "arrow-glow" },
	},
	["mindustry.world.blocks.environment.StaticWall"] = {
		{ field = "large", name = "@-large" },
	},
	["mindustry.world.blocks.logic.SwitchBlock"] = {
		{ field = "onRegion", name = "@-on" },
	},
	["mindustry.world.blocks.defense.TargetDummy"] = {
		{ field = "tetherEnd", name = "@-tether-end", fallback = "@" },
		{ field = "tether", name = "@-tether", fallback = "@" },
		{ field = "previewRegion", name = "@-preview", fallback = "@" },
	},
	["mindustry.world.blocks.defense.Thruster"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.logic.TileableLogicDisplay"] = {
		{ field = "tileRegion", name = "@-#", lengths = { 47 } },
		{ field = "backRegion", name = "@-back" },
	},
	["mindustry.world.blocks.defense.turrets.TractorBeamTurret"] = {
		{ field = "baseRegion", name = "@-base", fallback = "block-@size" },
		{ field = "laser", name = "@-laser" },
		{ field = "laserStart", name = "@-laser-start", fallback = "@-laser-end" },
		{ field = "laserEnd", name = "@-laser-end" },
	},
	["mindustry.world.blocks.environment.TreeBlock"] = {
		{ field = "shadow", name = "@-shadow" },
	},
	["mindustry.world.blocks.units.UnitAssembler"] = {
		{ field = "sideRegion1", name = "@-side1" },
		{ field = "sideRegion2", name = "@-side2" },
	},
	["mindustry.world.blocks.units.UnitAssemblerModule"] = {
		{ field = "sideRegion1", name = "@-side1" },
		{ field = "sideRegion2", name = "@-side2" },
	},
	["mindustry.world.blocks.units.UnitCargoUnloadPoint"] = {
		{ field = "topRegion", name = "@-top" },
	},
	["mindustry.world.blocks.storage.Unloader"] = {
		{ field = "centerRegion", name = "@-center", fallback = "unloader-center" },
	},
	["mindustry.world.blocks.power.VariableReactor"] = {
		{ field = "lightsRegion", name = "@-lights" },
	},
	["mindustry.world.blocks.production.WallCrafter"] = {
		{ field = "topRegion", name = "@-top" },
		{ field = "rotatorBottomRegion", name = "@-rotator-bottom" },
		{ field = "rotatorRegion", name = "@-rotator" },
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
	local name = named(region.name, content, first, second)
	if region.fallback ~= nil then
		return Core.atlas:find(name, named(region.fallback, content, first, second))
	end
	return Core.atlas:find(name)
end

function ContentRegions.loadRegions(content: any)
	local regionsOf = classes()
	local class = getmetatable(content)
	while class ~= nil do
		for _, region in regionsOf[class] or NONE do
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
			content[region.field] = value
		end
		class = getmetatable(class)
	end
end

return ContentRegions
