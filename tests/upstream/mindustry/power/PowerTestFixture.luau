--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/power/PowerTestFixture.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: atDelta scopes the delta, and fakeBuild gives PowerGraph.spec its bare builds.

-- The objects upstream's power tests share, with upstream's names: initializeDependencies,
-- createFakeProducerBlock, createFakeBattery, createFakeDirectConsumer and createFakeTile. This helper carries
-- the factories because PowerTestFixture.spec.luau's returned table is its tests, as tests/run.luau requires of a
-- spec; the spec proves the factories, and upstream's tests use them, as its subclasses use the fixture they extend.
--
-- All power tests run at a fixed delta of 0.5, as upstream's do. Upstream's @BeforeAll sets the provider for
-- the process; Lune specs share one process, so atDelta(fn) scopes it: it runs initializeDependencies, runs fn,
-- then puts a provider of 1 back. Upstream names each fake block with System.nanoTime(); a counter serves here.
--
-- fakeBuild is Rodustry's, not upstream's: only the surface PowerGraph reads (block, power, enabled,
-- shouldConsumePower, getPowerProduction, delta, cheating, shouldConsume, getPowerConnections, pos), with every
-- answer a test can set, for PowerGraph.spec.luau's graph tests.

local Battery = require("../../../../src/core/world/blocks/power/Battery")
local Blocks = require("../../../../src/core/content/Blocks")
local ContentLoader = require("../../../../src/core/core/ContentLoader")
local GameState = require("../../../../src/core/core/GameState")
local Groups = require("../../../../src/core/gen/Groups")
local PowerBlock = require("../../../../src/core/world/blocks/power/PowerBlock")
local PowerGenerator = require("../../../../src/core/world/blocks/power/PowerGenerator")
local PowerGraph = require("../../../../src/core/world/blocks/power/PowerGraph")
local PowerModule = require("../../../../src/core/world/modules/PowerModule")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local latest = require("../../../latest")

local Fixture = {}

-- The content this fixture made: upstream makes it once per process, but another spec may have put its own there.
local made: any = nil

function Fixture.initializeDependencies()
	Vars.headless = true
	Groups.init()
	if Vars.content ~= made or not latest(made) then
		Vars.init()
		made = ContentLoader.new()
		Vars.content = made
		made:createBaseContent()
	end
	Vars.state = GameState.new()
	Time.setDeltaProvider(function(): number
		return 0.5
	end)
end

-- Runs fn at the fixture's delta of 0.5, then puts a provider of 1 back, and headless as it was.
function Fixture.atDelta(fn: () -> ())
	local headless = Vars.headless
	local ok, err = pcall(function()
		Fixture.initializeDependencies()
		fn()
	end)
	Vars.headless = headless
	Time.setDeltaProvider(function(): number
		return 1
	end)
	if not ok then
		error(err, 0)
	end
end

local nextPos = 0
local nextName = 0

-- A fake building: the surface PowerGraph reads. opts: production (getPowerProduction's base),
-- productionEfficiency (a generator build's: getPowerProduction is then production times it, and 0 while
-- disabled, as upstream's GeneratorBuild answers), shouldConsumePower (what upstream's updateConsumption
-- leaves), shouldConsume, cheat, enabled, status.
function Fixture.fakeBuild(block: any, opts: { [string]: any }?): any
	local o: { [string]: any } = opts or {}
	nextPos += 1
	local build = {
		block = block,
		power = PowerModule.new(),
		enabled = if o.enabled == nil then true else o.enabled,
		shouldConsumePower = if o.shouldConsumePower == nil then true else o.shouldConsumePower,
		production = o.production or 0,
		productionEfficiency = o.productionEfficiency,
		consumeWanted = if o.shouldConsume == nil then true else o.shouldConsume,
		cheat = o.cheat or false,
		health = 0,
		posValue = nextPos,
		connections = {} :: { any },
		getPowerProduction = function(self: any): number
			if self.productionEfficiency ~= nil then
				return if self.enabled then self.production * self.productionEfficiency else 0
			end
			return self.production
		end,
		delta = function(_self: any): number
			return Time.delta
		end,
		cheating = function(self: any): boolean
			return self.cheat
		end,
		shouldConsume = function(self: any): boolean
			return self.consumeWanted
		end,
		-- For an enabled fake whose only consumer is its ConsumePower, upstream's updateConsumption leaves
		-- shouldConsumePower true; a disabled build's is false.
		updateConsumption = function(self: any)
			self.shouldConsumePower = self.enabled
		end,
		pos = function(self: any): number
			return self.posValue
		end,
		getPowerConnections = function(self: any, out: any): any
			out:clear()
			for _, other in self.connections do
				out:add(other)
			end
			return out
		end,
	}
	if o.status ~= nil then
		build.power.status = o.status
	end
	return build
end

local function fakeName(prefix: string): string
	nextName += 1
	return prefix .. nextName
end

function Fixture.createFakeProducerBlock(producedPower: number): any
	local block = PowerGenerator.new(fakeName("fakegen"))
	block.powerProduction = producedPower
	return block
end

function Fixture.createFakeBattery(capacity: number): any
	local block = Battery.new(fakeName("fakebattery"))
	block:consumePowerBuffered(capacity)
	return block
end

function Fixture.createFakeDirectConsumer(powerPerTick: number): any
	local block = PowerBlock.new(fakeName("fakedirectconsumer"))
	block:consumePower(powerPerTick)
	return block
end

-- Creates a fake tile on the given location using the given block.
function Fixture.createFakeTile(x: number, y: number, block: any): any
	local tile = Tile.new(x, y)

	--workaround since init() is not called for custom blocks
	if #block.consumers == 0 then
		block:init()
	end

	-- Set as upstream does, past setBlock and setFloor, which would need the world.
	tile.blockField = block
	tile.floorField = Blocks.sand

	-- Simulate the "changed" method. Calling it would require half the game to be initialized.
	tile.build = block:newBuilding():init(tile, Team.sharded, false, 0)
	if block.hasPower then
		PowerGraph.new():add(tile.build)
	end

	-- Assign incredibly high health so the block does not get destroyed on e.g. burning Blast Compound
	block.health = 100000
	tile.build.health = 100000

	return tile
end

return Fixture
