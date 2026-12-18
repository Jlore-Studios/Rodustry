--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/power/PowerTestFixture.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: fake buildings over real power modules; real tiles and blocks wait for PowerGenerator, Battery and PowerBlock.

-- The objects upstream's power tests share, with upstream's names: initializeDependencies,
-- createFakeProducerBlock, createFakeBattery, createFakeDirectConsumer and createFakeTile. This helper carries
-- the factories because PowerTestFixture.spec.luau's returned table is its tests, as tests/run.luau requires of a
-- spec; the spec proves the factories and PowerTests.spec.luau uses them, as upstream's subclasses use the
-- fixture they extend.
--
-- Partial, like the spec (port/status.json). Upstream stands each fake block on a real Tile and builds the base
-- content in initializeDependencies (Core.files, Groups, FileTree, ContentLoader.createBaseContent). Here a tile
-- is {x, y, build, block()} and a building is the Building surface PowerGraph reads (block, power, enabled,
-- shouldConsumePower, getPowerProduction, delta, cheating, shouldConsume, getPowerConnections, pos), holding a
-- real PowerModule and real ConsumePowers. That is the stand-in PowerGraph's slice used and HANDOFF.md records;
-- it lasts until PowerGenerator, Battery and PowerBlock are ported. The content, Groups and FileTree setup is
-- not run: the fakes need none of it, and a test that does (DirectConsumerTests' Items) will fail loudly on what
-- is missing. A PowerModule is born with its own graph, which stands in for upstream's
-- "if the block has power, a new PowerGraph adds the build".
--
-- All power tests run at a fixed delta of 0.5, as upstream's do. Upstream's @BeforeAll sets the provider for
-- the process; Lune specs share one process, so atDelta(fn) scopes it: it runs initializeDependencies, runs fn,
-- then puts a provider of 1 back. fakeBuild is Rodustry's, not upstream's: it is the
-- "block.newBuilding().init(...)" step createFakeTile performs, exposed so PowerGraph.spec.luau's graph tests
-- build the same fakes. Upstream names each fake block with System.nanoTime(); a counter serves here.

local ConsumePower = require("../../../../src/core/world/consumers/ConsumePower")
local PowerModule = require("../../../../src/core/world/modules/PowerModule")
local Time = require("../../../../src/core/arc/util/Time")

local Fixture = {}

function Fixture.initializeDependencies()
	Time.setDeltaProvider(function(): number
		return 0.5
	end)
end

-- Runs fn at the fixture's delta of 0.5, then puts a provider of 1 back.
function Fixture.atDelta(fn: () -> ())
	Fixture.initializeDependencies()
	local ok, err = pcall(fn)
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

-- Upstream: a PowerGenerator with a GeneratorBuild; its production is powerProduction times the build's
-- productionEfficiency, which a test sets to 1.
function Fixture.createFakeProducerBlock(producedPower: number): any
	return {
		name = fakeName("fakegen"),
		outputsPower = true,
		consumesPower = false,
		hasPower = true,
		consPower = nil,
		powerProduction = producedPower,
		health = 0,
	}
end

-- Upstream: a Battery whose consumePowerBuffered(capacity) makes a buffered ConsumePower.
function Fixture.createFakeBattery(capacity: number): any
	return {
		name = fakeName("fakebattery"),
		outputsPower = true,
		consumesPower = true,
		hasPower = true,
		consPower = ConsumePower.new(0, capacity, true),
		health = 0,
	}
end

-- Upstream: a PowerBlock whose consumePower(powerPerTick) makes a direct ConsumePower.
function Fixture.createFakeDirectConsumer(powerPerTick: number): any
	return {
		name = fakeName("fakedirectconsumer"),
		outputsPower = false,
		consumesPower = true,
		hasPower = true,
		consPower = ConsumePower.new(powerPerTick, 0, false),
		health = 0,
	}
end

-- Upstream: a Tile at (x, y) holding the block and its build, both with 100000 health. A producer block's build
-- is a generator build, with productionEfficiency 0 until a test sets it.
function Fixture.createFakeTile(x: number, y: number, block: any): any
	local build = Fixture.fakeBuild(block, {
		production = block.powerProduction or 0,
		productionEfficiency = if block.powerProduction ~= nil then 0 else nil,
	})
	block.health = 100000
	build.health = 100000
	return {
		x = x,
		y = y,
		build = build,
		blockField = block,
		block = function(self: any): any
			return self.blockField
		end,
	}
end

return Fixture
