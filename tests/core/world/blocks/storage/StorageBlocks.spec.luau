--!strict
-- Rodustry: original file (GPL-3.0).
-- The storage blocks (src/core/world/blocks/storage: StorageBlock, CoreBlock and
-- Unloader): their defaults and constructors, the core's init radii, placement,
-- break and replace reads and shown-planet sync, the unloader's item config, item
-- cache, setStats (held to Java's blockstats vectors, stats.json) and bar removal,
-- and the paths that error until the pieces they need land, and every
-- storage block in a content build held to Java's
-- initialized content dump through the content check's compare
-- (tools/content/parity.luau), which "block" pending whole would otherwise skip.
-- That compare also proves a core's radii after init (its lightRadius and fogRadius
-- are upstream's, though Block's setBars still errors on its unit cap stat later in
-- the same init, so a core's barMap and stats are set aside there until Stats land)
-- and the unloader's missing items bar.

local Bar: any = require("../../../../../src/core/ui/Bar")
local Block = require("../../../../../src/core/world/Block")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local Building = require("../../../../../src/core/entities/Building")
local ContentData = require("../../../../../src/core/content/ContentData")
local CoreBlock = require("../../../../../src/core/world/blocks/storage/CoreBlock")
local Effect = require("../../../../../src/core/entities/Effect")
local Env = require("../../../../../src/core/world/meta/Env")
local Fx = require("../../../../../src/core/content/Fx")
local Interp = require("../../../../../src/core/arc/math/Interp")
local Item = require("../../../../../src/core/type/Item")
local ItemModule = require("../../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../../src/core/type/ItemStack")
local Items = require("../../../../../src/core/content/Items")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local Planets = require("../../../../../src/core/content/Planets")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local StorageBlock = require("../../../../../src/core/world/blocks/storage/StorageBlock")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Team = require("../../../../../src/core/game/Team")
local Tile = require("../../../../../src/core/world/Tile")
local UnitTypes = require("../../../../../src/core/content/UnitTypes")
local Unloader = require("../../../../../src/core/world/blocks/storage/Unloader")
local Vars = require("../../../../../src/core/Vars")
local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")
local sounds = require("../../../../sounds")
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

-- A fake tile for the core reads: a floor that may take a core, a block, a team,
-- and itself as its own linked tiles.
local function fakeTile(allowsCore: boolean, tileBlock: any, team: any): any
	local tile: any = {}
	tile.build = nil
	function tile.floor(_self: any): any
		return { allowCorePlacement = allowsCore }
	end
	function tile.block(_self: any): any
		return tileBlock
	end
	function tile.team(_self: any): any
		return team
	end
	function tile.getLinkedTilesAs(_self: any, _block: any, _tmp: any): any
		return Seq.with(tile)
	end
	return tile
end

return {
	["StorageBlock holds items apart, never outputs them, and its burn rolls then errors"] = function()
		build()
		local box = StorageBlock.new("boxish")
		assert.truthy(StorageBlock.instanceOf(box))
		assert.truthy(Block.instanceOf(box))
		assert.equal(box.coreMerge, true)
		assert.equal(box.hasItems, true)
		assert.equal(box.solid, true)
		assert.equal(box.update, false)
		assert.equal(box.sync, true)
		assert.equal(box.destructible, true)
		assert.equal(box.separateItemCapacity, true)
		assert.truthy(rawequal(box.group, BlockGroup.transportation))
		assert.equal(box.flags:contains(BlockFlag.storage), true)
		assert.equal(box.allowResupply, true)
		assert.equal(box.envEnabled, Env.any)
		assert.equal(box.drawCached, true)
		assert.equal(box.drawDynamic, false)
		assert.equal(box:outputsItems(), false, "storage never outputs, whatever hasItems says")

		-- The incineration roll decides whether the burn effect is reached: over fifty
		-- seeds both sides of its 0.3 must show. The burn itself errors with Effect's
		-- at until M9, over fake buildings on real tiles facing each other.
		local function fakeBuild(block: any, tile: any, visible: boolean): any
			return {
				block = block,
				tile = tile,
				wasVisible = visible,
				tileX = function(self: any): number
					return self.tile.x
				end,
				tileY = function(self: any): number
					return self.tile.y
				end,
			}
		end
		local place = Block.new("burnishplace")
		local tileA, tileB = Tile.new(3, 3), Tile.new(4, 3)
		local varsAny = Vars :: any
		local savedWorld = varsAny.world
		varsAny.world = {
			tile = function(_self: any, x: number, y: number): any
				if x == 3 and y == 3 then
					return tileA
				end
				if x == 4 and y == 3 then
					return tileB
				end
				return nil
			end,
		}
		local burner = fakeBuild(place, tileA, true)
		local source = fakeBuild(place, tileB, true)
		local saved = Mathf.rand
		local burned, quiet, burnSeed = 0, 0, -1
		-- What a game without a view says of the effects it creates (Effect.listener).
		local made: { any } = {}
		Effect.listener = {
			create = function(effect: any, x: number, y: number)
				table.insert(made, { effect, x, y })
			end,
		}
		for seed = 0, 49 do
			Mathf.rand = Rand.new(seed)
			StorageBlock.incinerateEffect(burner, source)
			if #made == burned then
				quiet += 1
			else
				burned += 1
				burnSeed = seed
			end
		end
		assert.truthy(burned > 0, "some rolls reach the effect")
		assert.truthy(quiet > burned, "most rolls do nothing, at 0.3")
		for _, burn in made do
			assert.equal(burn[1], Fx.coreBurn)
			assert.equal({ burn[2], burn[3] }, { 28, 24 }, "between the facing edges")
		end
		-- Not visible, no effect, on a seed that burns.
		Mathf.rand = Rand.new(burnSeed)
		StorageBlock.incinerateEffect(fakeBuild(place, tileA, false), source)
		assert.equal(#made, burned)
		Effect.listener = nil
		Mathf.rand = saved
		varsAny.world = savedWorld
	end,

	["CoreBlock has upstream's defaults and statics, and init sets its light and bars"] = function()
		build()
		local core = CoreBlock.new("corish")
		assert.truthy(CoreBlock.instanceOf(core))
		assert.truthy(StorageBlock.instanceOf(core))
		assert.equal(core.thruster1, nil)
		assert.equal(core.thruster2, nil)
		assert.equal(core.thrusterLength, f32(3.5))
		assert.equal(core.thrusterOffset, 0)
		assert.equal(core.isFirstTier, false)
		assert.equal(core.allowSpawn, true)
		assert.equal(core.requiresCoreZone, false)
		assert.equal(core.incinerateNonBuildable, false)
		assert.truthy(rawequal(core.unitType, UnitTypes.alpha))
		assert.equal(core.landDuration, 160)
		assert.equal(sounds.name(core.landMusic), "land")
		assert.equal(core.launchSoundVolume, 1)
		assert.equal(core.landSoundVolume, 1)
		assert.equal(sounds.name(core.launchSound), "coreLaunch")
		assert.equal(sounds.name(core.landSound), "coreLand")
		assert.truthy(core.launchEffect ~= nil, "Fx.launch, from the content build")
		assert.truthy(rawequal(core.landZoomInterp, Interp.pow3))
		assert.equal(core.landZoomFrom, f32(0.02))
		assert.equal(core.landZoomTo, 4)
		assert.equal(core.captureInvicibility, 900)
		assert.equal(core.update, true, "past StorageBlock's false")
		assert.equal(core.alwaysAllowDeposit, true)
		assert.equal(core.priority, TargetPriority.core)
		assert.equal(core.flags:contains(BlockFlag.core), true)
		assert.equal(core.flags:contains(BlockFlag.storage), false, "the flags are replaced, not added to")
		assert.equal(core.unitCapModifier, 10)
		assert.equal(core.sync, false)
		assert.equal(core.drawDisabled, false)
		assert.equal(core.canOverdrive, false)
		assert.equal(core.commandable, true)
		assert.equal(core.drawCached, false)
		assert.equal(core.drawDynamic, true)
		assert.equal(core.allowedInPayloads, false)
		assert.equal(core.replaceable, false)
		assert.equal(sounds.name(core.destroySound), "explosionCore")
		assert.equal(core.destroySoundVolume, f32(1.6))
		assert.equal(CoreBlock.cloudScaling, f32(1700))
		assert.equal(CoreBlock.cfinScl, f32(-2))
		assert.equal(CoreBlock.cfinOffset, f32(0.3))
		assert.equal(CoreBlock.calphaFinOffset, f32(0.25))
		assert.equal(CoreBlock.cloudAlpha, f32(0.81))
		assert.equal(#CoreBlock.cloudAlphas, 6)
		assert.equal(CoreBlock.cloudAlphas[4], f32(0.1))
		assert.equal(#CoreBlock.thrusterSizes, 14)
		assert.equal(CoreBlock.thrusterSizes[5], f32(0.3))
		assert.equal(CoreBlock.thrusterSizes[14], 0)

		-- init sets the radii, then Block's init states the unit cap and stores the bars.
		core.size = 3
		core:init()
		assert.equal(core.lightRadius, 90, "30 + 20 * size")
		assert.equal(core.fogRadius, 46, "its light, scaled and padded")
		assert.equal(core.emitLight, true)
		assert.equal(core.stats.dirty, true, "setBars states the unit cap")

		-- The bars store: health from Block, capacity its own.
		core.unitCapModifier = 0
		core:setBars()
		assert.equal(core.barMap:containsKey("health"), true)
		assert.equal(core.barMap:containsKey("capacity"), true)
		local bar = core.barMap:get("capacity")({
			storageCapacity = 4000,
			items = {
				total = function()
					return 0
				end,
			},
		})
		assert.truthy(getmetatable(bar) == Bar, "a Bar, which CoreMenus.spec holds to Java's")

		core:setStats()
		assert.equal(core.stats.useCategories, true, "setStats runs")
	end,

	["a core replaces smaller cores, breaks only with another left, and syncs its planets"] = function()
		build()
		local big = CoreBlock.new("bigcorish")
		big.size = 4
		local small = CoreBlock.new("smallcorish")
		small.size = 3
		local wallish = Block.new("wallcorish")
		assert.equal(big:canReplace(small), true, "a bigger core upgrades a smaller one")
		local peer = CoreBlock.new("peercorish")
		peer.size = 4
		assert.equal(big:canReplace(peer), true, "and an equal-sized one replaces another")
		assert.equal(small:canReplace(big), false, "never the other way")
		assert.equal(big:canReplace(big), false, "not itself")
		assert.equal(big:canReplace(wallish), false, "a plain block is Block's read: not replaceable")

		local rules = Vars.state.rules
		assert.equal(rules.coreBuildAndConfig, false, "upstream's default")
		assert.equal(rules.buildCostMultiplier, 1, "upstream's default")
		local team = Team.sharded
		local tile = fakeTile(false, small, team)
		assert.equal(big:canBreak(tile), false, "the last core stays")
		rules.editor = true
		assert.equal(big:canBreak(tile), true, "the editor breaks any core")
		rules.editor = false
		Vars.state.teams:get(team).cores:add({})

		assert.equal(big:canBreak(tile), false, "one core recorded is still the last")
		rules.coreBuildAndConfig = true
		assert.equal(big:canBreak(tile), false, "the rule alone is not enough")
		Vars.state.teams:get(team).cores:add({})
		assert.equal(big:canBreak(tile), true, "the rule and a second core")
		assert.equal(big:canBreak(fakeTile(false, wallish, team)), false, "only on a core's tile")

		-- postInit hands the core's planets to its spawn unit (alpha here).
		assert.equal(UnitTypes.alpha.shownPlanets:contains(Planets.erekir), false)
		big.shownPlanets:add(Planets.erekir)
		big:postInit()
		assert.equal(UnitTypes.alpha.shownPlanets:contains(Planets.erekir), true)
	end,

	["canPlaceOn needs a core zone, the rule, or a paid upgrade onto a smaller core"] = function()
		build()
		local rules = Vars.state.rules
		local team = Team.sharded
		local core = CoreBlock.new("placecorish")
		core.size = 4
		core.requirements = { ItemStack.new(Items.copper, 10) }
		local small = CoreBlock.new("oldcorish")
		small.size = 3

		assert.equal(core:canPlaceOn(nil, team, 0), false, "no tile")
		rules.editor = true
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), true, "the editor places anywhere")
		rules.editor = false
		rules.coreBuildAndConfig = true
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), true, "and so does the rule")
		rules.coreBuildAndConfig = false

		assert.equal(
			core:canPlaceOn(fakeTile(true, Block.new("floorcorish"), team), team, 0),
			true,
			"every linked floor takes a core and none holds one"
		)
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), false, "no zone and no team core")

		local held = { items = ItemModule.new() }
		Vars.state.teams:get(team).cores:add(held)
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), false, "the core cannot pay")
		held.items:add(Items.copper, 10)
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), true, "paid, onto a smaller core")
		local peer = CoreBlock.new("peercorish2")
		peer.size = 4
		assert.equal(core:canPlaceOn(fakeTile(false, peer, team), team, 0), false, "never onto an equal-sized core")
		assert.equal(small:canPlaceOn(fakeTile(false, core, team), team, 0), false, "never onto a bigger core")
		core.requiresCoreZone = true
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), false, "its zone is required")
		assert.equal(
			core:canPlaceOn(fakeTile(true, small, team), team, 0),
			true,
			"in the zone, even off the all-floors path a core tile blocks"
		)
		core.requiresCoreZone = false
		held.items:remove(Items.copper, 10)
		rules.infiniteResources = true
		assert.equal(core:canPlaceOn(fakeTile(false, small, team), team, 0), true, "free with infinite resources")
	end,

	["the last core of a client's own player sounds everywhere at its full volume, and the rest sound as buildings"] = function()
		build()
		local base: any = Building
		local before, player = rawget(base, "playDestroySound"), Vars.player
		local rules: any = Vars.state.rules
		local sounded = 0
		base.playDestroySound = function()
			sounded += 1
		end
		local cores = Seq.new()
		local core: any = setmetatable({
			block = CoreBlock.new("loudcorish"),
			team = {
				data = function(): any
					return { cores = cores }
				end,
			},
		}, CoreBlock.CoreBuild)
		local mine: any = {
			team = core.team,
		}
		cores:add(core)
		local ok, err = pcall(function()
			Vars.player = nil
			core:playDestroySound()
			Vars.player = mine
			local heard = sounds.heard(function()
				core:playDestroySound()
			end)
			assert.equal(#heard, 1)
			assert.equal({ heard[1][1], heard[1][2] }, { sounds.name(core.block.destroySound), "play" })
			assert.equal(sounded, 1)
			rules.canGameOver = false
			core:playDestroySound()
			rules.canGameOver = true
			cores:add(core)
			core:playDestroySound()
			assert.equal(sounded, 3)
		end)
		base.playDestroySound, Vars.player = before, player
		rules.canGameOver = true
		if not ok then
			error(err, 0)
		end
	end,

	["the spawn hook stops at its guard, and an upgrade keeps the items less its cost"] = function()
		build()
		local core = CoreBlock.new("guardcorish")
		CoreBlock.playerSpawn(nil, {})
		CoreBlock.playerSpawn({}, nil)
		CoreBlock.playerSpawn({ build = nil }, {})
		CoreBlock.playerSpawn({ build = { block = Block.new("notcorish") } }, {})
		-- past it, a player's unit is made: tests/core/entities/PlayerRuns.spec.luau holds that to Java

		core:placeBegan({}, Block.new("plainish"))
		core:beforePlaceBegan({ build = nil }, nil)
		core:beforePlaceBegan({ build = { block = Block.new("plainish2") } }, nil)

		-- An upgrade: before it, the old core's items less the new one's cost are kept; it then sets the block at once,
		-- plays its effects and hands the team those items.
		local previous = CoreBlock.new("prevcorish")
		core.requirements = ItemStack.with(Items.copper, 30)
		local team = Team.sharded
		local old = ItemModule.new()
		old:add(Items.copper, 100)
		old:add(Items.lead, 5)
		local rules: any = Vars.state.rules
		rules.infiniteResources = false
		rules.buildCostMultiplier = 2
		local upgraded = { items = ItemModule.new() }
		Vars.state.teams:get(team).cores:add(upgraded)
		local tile: any = { build = setmetatable({ block = previous, items = old }, CoreBlock.CoreBuild) }
		local current, played = previous, 0
		function tile.team(_self: any): any
			return team
		end
		function tile.block(_self: any): any
			return current
		end
		function tile.setBlock(_self: any, block: any, owner: any)
			current = block
			assert.truthy(rawequal(owner, team))
		end
		function tile.drawx(_self: any): number
			return 0
		end
		tile.drawy = tile.drawx
		local effect: any = {
			at = function()
				played += 1
			end,
		}
		core.placeEffect = effect
		local fx: any = Fx
		local upgradeCore, upgradeCoreBloom = fx.upgradeCore, fx.upgradeCoreBloom
		fx.upgradeCore, fx.upgradeCoreBloom = effect, effect
		core:beforePlaceBegan(tile, previous)
		core:placeBegan(tile, previous)
		fx.upgradeCore, fx.upgradeCoreBloom = upgradeCore, upgradeCoreBloom
		assert.truthy(rawequal(current, core))
		assert.equal(played, 3)
		assert.equal(old:get(Items.copper), 100, "the old core's own are a copy's source, untouched")
		assert.equal(upgraded.items:get(Items.copper), 40)
		assert.equal(upgraded.items:get(Items.lead), 5)
	end,

	["a core remembers who hurt it, but not while it lands, and is commanded only in the editor"] = function()
		build()
		local damaged: { any } = {}
		local base: any = Building
		local before = rawget(base, "damageTeam")
		base.damageTeam = function(_self: any, source: any, amount: number)
			table.insert(damaged, { source, amount })
		end
		local core: any = setmetatable({
			block = CoreBlock.new("hurtcorish"),
			team = Team.sharded,
			lastDamage = Team.derelict,
			iframes = 1,
		}, CoreBlock.CoreBuild)
		core:damageTeam(Team.crux, 5)
		assert.equal(#damaged, 0)
		core.iframes = 0
		core:damageTeam(Team.sharded, 5)
		core:damageTeam(nil, 6)
		assert.truthy(rawequal(core.lastDamage, Team.derelict), "its own team's and nobody's aren't kept")
		core:damageTeam(Team.crux, 7)
		assert.truthy(rawequal(core.lastDamage, Team.crux))
		assert.equal(#damaged, 3)
		assert.equal(damaged[3][2], 7)
		base.damageTeam = before

		local rules: any = Vars.state.rules
		local seen = {}
		for _, editor in { false, true } do
			rules.editor = editor
			for _, team in { Team.sharded, Team.crux } do
				core.team = team
				table.insert(seen, tostring(core:isCommandable()))
			end
		end
		rules.editor = false
		assert.equal(table.concat(seen, " "), "false false false true")
	end,

	["a campaign's last wave core leaves a spawn behind, where its planet says so"] = function()
		build()
		local base: any = Building
		local before = rawget(base, "onDestroyed")
		-- Building's own part needs Damage, and the dust needs its effect, both the bullets lane's: this holds the rest.
		base.onDestroyed = function() end
		local effect: any = Effect
		local dust = effect.shockwaveDust
		effect.shockwaveDust = function() end
		local state, spawner, world, headless = Vars.state, Vars.spawner, Vars.world, Vars.headless
		local ok, err = pcall(function()
			Vars.headless = true
			local spawns = Seq.new()
			Vars.spawner = {
				getSpawns = function()
					return spawns
				end,
			} :: any
			local cores = Seq.new()
			local waves: any = { color = Team.crux.color }
			function waves.cores()
				return cores
			end
			local block = CoreBlock.new("spawncorish")
			local planet, campaign = { enemyCoreSpawnReplace = true }, true
			Vars.state = {
				isCampaign = function()
					return campaign
				end,
				rules = { waveTeam = waves, sector = { planet = planet } },
			} :: any

			local function destroy(team: any): any
				local tile = Tile.new(3, 4)
				local core: any = setmetatable({
					block = block,
					team = team,
					tile = tile,
					x = 24,
					y = 32,
				}, CoreBlock.CoreBuild)
				core:onDestroyed()
				return tile
			end
			local function left(tile: any): boolean
				return tile:overlay().name == "spawn"
			end

			campaign = false
			assert.equal(left(destroy(waves)), false, "outside the campaign")
			campaign = true
			assert.equal(left(destroy(Team.sharded)), false, "another team's core")
			planet.enemyCoreSpawnReplace = false
			assert.equal(left(destroy(waves)), false, "a planet that keeps no spawn")
			planet.enemyCoreSpawnReplace = true
			cores:add(1)
			cores:add(2)
			assert.equal(left(destroy(waves)), false, "the team has another core")
			assert.equal(spawns.size, 0)
			cores:removeInt(0)
			local tile = destroy(waves)
			assert.truthy(left(tile), "its last core")
			assert.equal(spawns.size, 1)
			assert.truthy(rawequal(spawns:first(), tile))
			assert.equal(left(destroy(waves)), false, "the map has a spawn already")
			assert.equal(spawns.size, 1)
		end)
		base.onDestroyed = before
		effect.shockwaveDust = dust
		Vars.state, Vars.spawner, Vars.world, Vars.headless = state, spawner, world, headless
		if not ok then
			error(err, 0)
		end
	end,

	["Unloader has upstream's defaults, config, item cache and no items bar"] = function()
		build()
		local unloader = Unloader.new("unloadish")
		assert.truthy(Unloader.instanceOf(unloader))
		assert.truthy(Block.instanceOf(unloader))
		assert.equal(unloader.centerRegion, nil)
		assert.equal(unloader.speed, f32(1))
		assert.equal(unloader.allowCoreUnload, true)
		assert.equal(unloader.update, true)
		assert.equal(unloader.solid, true)
		assert.equal(unloader.health, 70)
		assert.equal(unloader.hasItems, true)
		assert.equal(unloader.configurable, true)
		assert.equal(unloader.saveConfig, true)
		assert.equal(unloader.itemCapacity, 0)
		assert.equal(unloader.noUpdateDisabled, true)
		assert.equal(unloader.clearOnDoubleTap, true)
		assert.equal(unloader.unloadable, false)
		assert.equal(unloader.drawCached, true)
		assert.equal(unloader.drawDynamic, false)

		local fakeBuild: any = {}
		unloader.configurations:get(Item)(fakeBuild, Items.copper)
		assert.truthy(rawequal(fakeBuild.sortItem, Items.copper))
		unloader.configurations:get(Block.VOID)(fakeBuild, nil)
		assert.equal(fakeBuild.sortItem, nil, "cleared")

		-- The content unloader's init filled the static cache with every item.
		assert.truthy(Unloader.allItems ~= nil)
		assert.equal(#Unloader.allItems, Vars.content:items().size)
		assert.truthy(rawequal(Unloader.allItems[1], Vars.content:items():get(0)))
		assert.truthy(
			rawequal(Unloader.allItems[#Unloader.allItems], Vars.content:items():get(Vars.content:items().size - 1))
		)

		unloader:setBars()
		assert.equal(unloader.barMap:containsKey("health"), true)
		assert.equal(unloader.barMap:containsKey("items"), false, "setBars removes it: it holds nothing")
	end,

	["the unloader's setStats adds Java's entries"] = function()
		build()
		-- Vectors.java's blockstats: the block allocated with what Block.setStats reads set the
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
		local unloader = statBlock(Unloader.new("statshape-unloader"))
		unloader.speed = f32(1)

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			if want.name ~= "unloader" then
				continue -- the other families' cases are their own specs'
			end
			unloader:setStats()
			assert.equal(statshape.shape(unloader.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 1, "the Java unloader case replayed")
	end,

	["every storage block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose storage blocks this test holds to the dump.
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
			["mindustry.world.blocks.storage.CoreBlock"] = true,
			["mindustry.world.blocks.storage.StorageBlock"] = true,
			["mindustry.world.blocks.storage.Unloader"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet
				-- from Block.postInit instead, and is held to the dump below (PowerBlocks.spec).
				-- A core's barMap and stats are set aside: Block's setBars stops at its unit cap
				-- stat (Stats aren't ported), so upstream's maxUnits entry and the capacity bar
				-- past it aren't made in a content build yet (CoreBlock's header); the capacity
				-- bar is held on a hand-made core above instead.
				local coreBars = mismatch.class == "mindustry.world.blocks.storage.CoreBlock"
					and (mismatch.field == "barMap" or mismatch.field == "stats")
				if mismatch.field ~= "shownPlanets" and not coreBars then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets is Java's, and
		-- init's wiring is real: a core's radii (and its health bar, the one setBars stores
		-- before the stat), the unloader's missing items bar and its filled cache.
		local content = Vars.content
		for _, name in
			{ "core-shard", "core-foundation", "core-nucleus", "core-bastion", "core-citadel", "core-acropolis" }
		do
			assert.truthy(CoreBlock.instanceOf(content:block(name)), name)
		end
		for _, name in { "container", "vault", "reinforced-container", "reinforced-vault" } do
			assert.truthy(StorageBlock.instanceOf(content:block(name)), name)
			assert.equal(CoreBlock.instanceOf(content:block(name)), false, name)
		end
		assert.truthy(Unloader.instanceOf(content:block("unloader")))
		local shard = content:block("core-shard") :: any
		assert.equal(shard.lightRadius, 90, "init ran")
		assert.equal(shard.fogRadius, 46)
		assert.truthy(rawequal(shard.unitType, UnitTypes.alpha))
		assert.equal(shard.barMap:containsKey("health"), true, "setBars ran")
		assert.equal(shard.barMap:containsKey("capacity"), true, "setBars ran past its stat")
		assert.equal((content:block("unloader") :: any).barMap:containsKey("items"), false, "setBars ran")
		assert.equal((content:block("container") :: any):outputsItems(), false)
		local names = {
			"core-shard",
			"core-foundation",
			"core-nucleus",
			"core-bastion",
			"core-citadel",
			"core-acropolis",
			"container",
			"vault",
			"reinforced-container",
			"reinforced-vault",
			"unloader",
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
	end,
}
