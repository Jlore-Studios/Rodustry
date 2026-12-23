--!strict
-- Rodustry: original file (GPL-3.0).
-- The walls and doors (src/core/world/blocks/defense: Wall, ShieldWall, Door, AutoDoor, Thruster): their
-- defaults and constructors, Wall's and ShieldWall's init draw flags, Door's config registration and plan
-- region, each wall's setStats held to Java's stats vectors by shape, and every wall block in a content
-- build held to Java's initialized content dump through the
-- content check's compare (tools/content/parity.luau), which "block" pending whole would otherwise skip.
-- Block.postInit's planet auto-assign and UnlockableContent.isOnPlanet are exercised by thruster, which
-- is in no tech tree, so its shownPlanets is compared with the dump directly (the check's tree-based
-- expected list is empty for it).

local assert = require("../../../../assert")
local AutoDoor = require("../../../../../src/core/world/blocks/defense/AutoDoor")
local Block = require("../../../../../src/core/world/Block")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local Blocks = require("../../../../../src/core/content/Blocks")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ContentData = require("../../../../../src/core/content/ContentData")
local Core: any = require("../../../../../src/core/arc/Core")
local Door = require("../../../../../src/core/world/blocks/defense/Door")
local Env = require("../../../../../src/core/world/meta/Env")
local Fx = require("../../../../../src/core/content/Fx")
local Num = require("../../../../../src/core/java/Num")
local Pal = require("../../../../../src/core/graphics/Pal")
local Planets = require("../../../../../src/core/content/Planets")
local ShieldWall = require("../../../../../src/core/world/blocks/defense/ShieldWall")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Team = require("../../../../../src/core/game/Team")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local Thruster = require("../../../../../src/core/world/blocks/defense/Thruster")
local TileBitmask = require("../../../../../src/core/world/blocks/TileBitmask")
local Vars = require("../../../../../src/core/Vars")
local Wall = require("../../../../../src/core/world/blocks/defense/Wall")
local drawn = require("../../../../drawn")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")
local statshape = require("../../../../statshape")

local f32 = Num.f32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function initializedBlock(name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile("data/upstream/content/initialized/block.json")).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no block {name} in the initialized dump`, 2)
end

return {
	["Wall has upstream's defaults and constructor values"] = function()
		Vars.init()
		local wall = Wall.new("plain")
		assert.equal(wall.lightningChance, f32(-1))
		assert.equal(wall.lightningDamage, 20)
		assert.equal(wall.lightningLength, 17)
		assert.truthy(rawequal(wall.lightningColor, Pal.surge))
		assert.equal(wall.chanceDeflect, f32(-1))
		assert.equal(wall.flashHit, false)
		assert.truthy(rawequal(wall.flashColor, Color.white))
		assert.equal(wall.autotile, false)
		assert.equal(wall.solid, true)
		assert.equal(wall.destructible, true)
		assert.equal(wall.group, BlockGroup.walls)
		assert.equal(wall.buildCostMultiplier, 6)
		assert.equal(wall.canOverdrive, false)
		assert.equal(wall.drawDisabled, false)
		assert.equal(wall.crushDamageMultiplier, 5)
		assert.equal(wall.priority, TargetPriority.wall)
		assert.equal(wall.envEnabled, Env.any)
		assert.truthy(Wall.instanceOf(wall))
		assert.equal(ShieldWall.instanceOf(wall), false)
		wall:setStats()
		assert.equal(wall.stats.useCategories, true, "setStats runs")
		drawn.withAtlas({ "wallish1" }, function()
			local wallish = Wall.new("wallish")
			wallish:load()
			assert.equal(wallish.autotileRegions, nil)
			assert.equal(wallish:icons()[1].name, "wallish1", "the first variant, where there is none without")
			Core.atlas:addRegion("wallish", Texture.new("wallish", 32, 32), 0, 0, 32, 32)
			assert.equal(wallish:icons()[1].name, "wallish")

			-- None of the game's walls tile, so Java's have no case of it: a region by the walls around.
			wallish.autotile, wallish.autotileRegions = true, {}
			for i = 1, 47 do
				wallish.autotileRegions[i] =
					Core.atlas:addRegion(`tiled{i}`, Texture.new(`tiled{i}`, 32, 32), 0, 0, 32, 32)
			end
			local list = Core.batch
			for _, bits in { 0, 7, 255 } do
				local placed = wallish:newBuilding()
				placed.block, placed.x, placed.y, placed.autotileBits = wallish, 24, 40, bits
				list:begin()
				placed:drawCached()
				list:finish()
				assert.equal(list.count, 1)
				local got = drawn.command(list, 0)
				assert.equal(got[2], `tiled{TileBitmask.values[bits + 1] + 1}`)
				assert.equal({ got[3], got[4] }, { 24 - 16, 40 - 16 })
			end
		end)
	end,

	["Wall's init caches the block and only draws a flashing wall dynamically"] = function()
		build()
		local plain = Wall.new("plain-wall")
		plain:init()
		assert.equal(plain.drawDynamic, false, "no flash: nothing to draw each frame")
		assert.equal(plain.drawCached, true)
		local flashing = Wall.new("flashing-wall")
		flashing.flashHit = true
		flashing:init()
		assert.equal(flashing.drawDynamic, true, "flashHit keeps Block's dynamic drawing")
		assert.equal(flashing.drawCached, true)
	end,

	["ShieldWall adds the shield numbers and draws dynamically again"] = function()
		build()
		local wall = ShieldWall.new("shielded")
		assert.truthy(ShieldWall.instanceOf(wall))
		assert.truthy(Wall.instanceOf(wall), "a ShieldWall is a Wall")
		assert.equal(wall.shieldHealth, 900)
		assert.equal(wall.breakCooldown, 600)
		assert.equal(wall.regenSpeed, 2)
		assert.equal(wall.glowColor:toString(), Color.valueOf("ff7531"):aFloat(f32(0.5)):toString())
		assert.equal(wall.glowColor.a, f32(0.5))
		assert.equal(wall.glowMag, f32(0.6))
		assert.equal(wall.glowScl, 8)
		assert.equal(wall.update, true)
		wall:init()
		assert.equal(wall.drawDynamic, true, "its init turns Wall's cached-only drawing back on")
		assert.equal(wall.drawCached, true)
		wall:setStats()
		assert.equal(wall.stats.useCategories, true, "setStats runs")
	end,

	["Door takes a timer, registers its boolean config, and plans with the open region"] = function()
		build()
		local door = Door.new("doorish")
		assert.truthy(Door.instanceOf(door))
		assert.truthy(Wall.instanceOf(door))
		assert.equal(door.timerToggle, 1, "Block's own timer took 0")
		assert.equal(door.timers, 2)
		assert.truthy(rawequal(door.openfx, Fx.dooropen))
		assert.truthy(rawequal(door.closefx, Fx.doorclose))
		assert.equal(door.chainEffect, false)
		assert.equal(door.solid, false)
		assert.equal(door.solidifes, true)
		assert.equal(door.consumesTap, true)
		assert.equal(door.configurations:containsKey(Block.BOOLEAN), true, "Boolean.class is Block.BOOLEAN")
		assert.truthy(rawequal(door:newBuilding().open, false), "its building starts closed")
		door.openRegion = "open"
		door.region = "base"
		assert.equal(door:getPlanRegion({ config = true }, nil), "open")
		assert.equal(door:getPlanRegion({ config = false }, nil), "base")
		assert.equal(door:getPlanRegion({}, nil), "base")
		assert.equal(Door.doorQueue.size, 0)
	end,

	["a door shows a hand to those who may open it"] = function()
		build()
		local door = Blocks.door
		local player = Vars.player
		local cursors = {}
		for _, own in { Team.sharded, Team.derelict, Team.crux } do
			local built = door:newBuilding():create(door, own)
			for _, team in { Team.sharded, Team.crux, Team.derelict } do
				Vars.player = {
					team = function()
						return team
					end,
				} :: any
				table.insert(cursors, built:getCursor():toString())
			end
		end
		Vars.player = player
		assert.equal(cursors, { "hand", "arrow", "arrow", "hand", "hand", "hand", "arrow", "hand", "arrow" })
	end,

	["AutoDoor passes its team, checks the ground, and its remote opens only its own"] = function()
		build()
		local door = AutoDoor.new("auto")
		assert.truthy(AutoDoor.instanceOf(door))
		assert.equal(Door.instanceOf(door), false, "an AutoDoor is a Wall, not a Door")
		assert.equal(door.timerToggle, 1)
		assert.equal(door.timers, 2)
		assert.equal(door.checkInterval, 20)
		assert.equal(door.triggerMargin, 12)
		assert.truthy(rawequal(door.openfx, Fx.dooropen))
		assert.equal(door.solid, false)
		assert.equal(door.solidifes, true)
		assert.equal(door.update, true)
		assert.equal(door.teamPassable, true)
		assert.equal(door.noUpdateDisabled, true)
		assert.equal(door.drawDisabled, true, "on again after Wall turned it off")
		local grounded = {
			type = { allowLegStep = false },
			isGrounded = function(_self: any): boolean
				return true
			end,
		}
		assert.equal(AutoDoor.groundCheck(grounded), true)
		grounded.type.allowLegStep = true
		assert.equal(AutoDoor.groundCheck(grounded), false, "leg-stepping units walk over it instead")
		AutoDoor.autoDoorToggle(nil, true)
		AutoDoor.autoDoorToggle({}, true)
		AutoDoor.autoDoorToggle(
			{ build = {
				setOpen = function()
					error("not an AutoDoorBuild")
				end,
			} },
			true
		)
		local opened: boolean? = nil
		local build_: any = door:newBuilding()
		build_.setOpen = function(_self: any, open: boolean)
			opened = open
		end
		AutoDoor.autoDoorToggle({ build = build_ }, true)
		assert.equal(opened, true)
		assert.equal(AutoDoor.units.size, 0)
	end,

	["Thruster rotates without quick-rotate"] = function()
		Vars.init()
		local thruster = Thruster.new("pusher")
		assert.truthy(Thruster.instanceOf(thruster))
		assert.truthy(Wall.instanceOf(thruster))
		assert.equal(thruster.rotate, true)
		assert.equal(thruster.quickRotate, false)
		assert.equal(thruster.topRegion, nil)
		thruster.region, thruster.topRegion = "base", "top"
		assert.equal(thruster:icons(), { "base", "top" })
	end,

	["isOnPlanet reads shownPlanets, with the sun and no planet open to all"] = function()
		build()
		local copper = Vars.content:item("copper")
		assert.truthy(copper ~= nil)
		assert.equal(copper:isOnPlanet(nil), true)
		assert.equal(copper:isOnPlanet(Planets.sun), true)
		assert.equal(copper:isOnPlanet(Planets.serpulo), true)
		assert.equal(copper:isOnPlanet(Planets.erekir), false, "copper is not shown on Erekir")
		local beryllium = Vars.content:item("beryllium")
		assert.equal(beryllium:isOnPlanet(Planets.erekir), true)
		assert.equal(beryllium:isOnPlanet(Planets.serpulo), false)
		local fresh = Wall.new("unplaced-wall")
		assert.equal(fresh.shownPlanets:isEmpty(), true)
		assert.equal(fresh:isOnPlanet(Planets.erekir), true, "no planets set: it is on all of them")
	end,

	["every wall block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose walls this test holds to the dump.
		local skip = {
			bullet = true,
			effect = true,
			item = true,
			liquid = true,
			planet = true,
			sector = true,
			status = true,
			techtree = true,
			unit = true,
			unitCommand = true,
			unitStance = true,
			weather = true,
		}
		local ours = {
			["mindustry.world.blocks.defense.AutoDoor"] = true,
			["mindustry.world.blocks.defense.Door"] = true,
			["mindustry.world.blocks.defense.ShieldWall"] = true,
			["mindustry.world.blocks.defense.Thruster"] = true,
			["mindustry.world.blocks.defense.Wall"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree (thruster) gets its
				-- planet from Block.postInit instead, and is held to the dump below.
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, the holder fields are set, and each block's
		-- shownPlanets (trees and postInit's auto-assign together) is Java's.
		local content = Vars.content
		assert.truthy(rawequal(Blocks.copperWall, content:block("copper-wall")))
		assert.truthy(Wall.instanceOf(Blocks.copperWall))
		assert.truthy(ShieldWall.instanceOf(Blocks.shieldedWall))
		assert.truthy(Door.instanceOf(Blocks.door))
		assert.truthy(AutoDoor.instanceOf(Blocks.blastDoor))
		assert.truthy(Thruster.instanceOf(Blocks.thruster))
		assert.equal(Blocks.phaseWall.drawDynamic, true, "phase walls flash when hit")
		assert.equal(Blocks.copperWall.drawDynamic, false)
		assert.equal(Blocks.shieldedWall.shieldHealth, 900)
		assert.equal(Blocks.door.timerToggle, 1)
		local names = {
			"copper-wall",
			"copper-wall-large",
			"titanium-wall",
			"titanium-wall-large",
			"plastanium-wall",
			"plastanium-wall-large",
			"thorium-wall",
			"thorium-wall-large",
			"phase-wall",
			"phase-wall-large",
			"surge-wall",
			"surge-wall-large",
			"door",
			"door-large",
			"scrap-wall",
			"scrap-wall-large",
			"scrap-wall-huge",
			"scrap-wall-gigantic",
			"thruster",
			"beryllium-wall",
			"beryllium-wall-large",
			"tungsten-wall",
			"tungsten-wall-large",
			"blast-door",
			"reinforced-surge-wall",
			"reinforced-surge-wall-large",
			"carbide-wall",
			"carbide-wall-large",
			"shielded-wall",
		}
		for _, name in names do
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end
		assert.truthy(Blocks.thruster.shownPlanets:contains(Planets.serpulo), "postInit assigned it")
	end,

	["each wall's setStats adds Java's entries"] = function()
		build()
		-- Vectors.java's blockstats: each block allocated with what Block.setStats reads set the
		-- same way (size 2, no requirements or consumers, items and liquids held, not synthetic).
		local function statBlock(block: any): any
			block.size = 2
			block.update = false
			block.destructible = false
			block.requirements = {}
			block.consumers = {}
			block.hasItems = true
			block.itemCapacity = 10
			block.hasLiquids = true
			block.liquidCapacity = 20
			block.instantTransfer = false
			return block
		end
		local byName: { [string]: any } = {}
		local wall = statBlock(Wall.new("statshape-wall"))
		wall.chanceDeflect = f32(0.1)
		wall.lightningChance = f32(0.05)
		byName.wall = wall
		byName.wallBare = statBlock(Wall.new("statshape-wall-bare"))
		byName.shieldWall = statBlock(ShieldWall.new("statshape-shield-wall"))

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			local block = byName[want.name]
			if block == nil then
				continue -- the other families' cases are their own specs'
			end
			block:setStats()
			assert.equal(statshape.shape(block.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 3, "every Java wall case replayed")

		-- Door and its kin inherit Wall's setStats, as Java's do.
		local door = statBlock(Door.new("statshape-door"))
		door.chanceDeflect = f32(0.1)
		door.lightningChance = f32(0.05)
		door:setStats()
		assert.truthy(
			string.find(statshape.shape(door.stats), "baseDeflectChance:1", 1, true) ~= nil,
			"a door's stats are a wall's"
		)
	end,
}
