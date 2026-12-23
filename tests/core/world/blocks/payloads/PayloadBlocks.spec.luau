--!strict
-- Rodustry: original file (GPL-3.0).
-- The payload blocks (src/core/world/blocks/payloads, and SingleBlockProducer):
-- the Payload defaults and their save flag, BuildPayload's and UnitPayload's
-- reads and header bytes, PayloadBlock's blends alignment read, each block's
-- defaults and constructors, BlockProducer's recipe consumer, the live config
-- handlers, PayloadLoader's init power swap, each setStats override held to
-- Java's blockstats vectors (stats.json), the paths that error until the
-- buildings, Groups and Units land, and every payload block in a content
-- build held to Java's initialized content dump through the content check's
-- compare (tools/content/parity.luau), which "block" pending whole would
-- otherwise skip. That compare also proves the inits ran: the conveyor's clip,
-- the loader's dynamic power (its usage held under usageFunc beside the hidden
-- superclass usage: parity's RENAMED), the mass driver's reference to its
-- transfer effect, and the constructor's consumer having its class again.

local Block = require("../../../../../src/core/world/Block")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local BlockProducer = require("../../../../../src/core/world/blocks/payloads/BlockProducer")
local Blocks = require("../../../../../src/core/content/Blocks")
local BuildPayload = require("../../../../../src/core/world/blocks/payloads/BuildPayload")
local Constructor = require("../../../../../src/core/world/blocks/payloads/Constructor")
local ConsumeItemDynamic = require("../../../../../src/core/world/consumers/ConsumeItemDynamic")
local ConsumePower = require("../../../../../src/core/world/consumers/ConsumePower")
local ConsumePowerDynamic = require("../../../../../src/core/world/consumers/ConsumePowerDynamic")
local ContentData = require("../../../../../src/core/content/ContentData")
local Core = require("../../../../../src/core/arc/Core")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local Env = require("../../../../../src/core/world/meta/Env")
local Events = require("../../../../../src/core/arc/Events")
local EventType = require("../../../../../src/core/game/EventType")
local Effect = require("../../../../../src/core/entities/Effect")
local Fx = require("../../../../../src/core/content/Fx")
local Layer = require("../../../../../src/core/graphics/Layer")
local Groups = require("../../../../../src/core/gen/Groups")
local Interp = require("../../../../../src/core/arc/math/Interp")
local ItemStack = require("../../../../../src/core/type/ItemStack")
local Items = require("../../../../../src/core/content/Items")
local EntityMapping = require("../../../../../src/core/gen/EntityMapping")
local Num = require("../../../../../src/core/java/Num")
local Payload = require("../../../../../src/core/world/blocks/payloads/Payload")
local PayloadBlock = require("../../../../../src/core/world/blocks/payloads/PayloadBlock")
local PayloadConveyor = require("../../../../../src/core/world/blocks/payloads/PayloadConveyor")
local PayloadDeconstructor = require("../../../../../src/core/world/blocks/payloads/PayloadDeconstructor")
local PayloadLoader = require("../../../../../src/core/world/blocks/payloads/PayloadLoader")
local PayloadMassDriver = require("../../../../../src/core/world/blocks/payloads/PayloadMassDriver")
local PayloadRouter = require("../../../../../src/core/world/blocks/payloads/PayloadRouter")
local PayloadSource = require("../../../../../src/core/world/blocks/payloads/PayloadSource")
local PayloadUnloader = require("../../../../../src/core/world/blocks/payloads/PayloadUnloader")
local PayloadVoid = require("../../../../../src/core/world/blocks/payloads/PayloadVoid")
local Planets = require("../../../../../src/core/content/Planets")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../../../../../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../../../../../src/core/arc/util/io/ReusableByteOutStream")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local SingleBlockProducer = require("../../../../../src/core/world/blocks/production/SingleBlockProducer")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Team = require("../../../../../src/core/game/Team")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../../src/core/arc/graphics/g2d/TextureAtlas")
local UnitPayload = require("../../../../../src/core/world/blocks/payloads/UnitPayload")
local Units = require("../../../../../src/core/entities/Units")
local UnitTypes = require("../../../../../src/core/content/UnitTypes")
local Vars = require("../../../../../src/core/Vars")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")
local Writes = require("../../../../../src/core/arc/util/io/Writes")
local assert = require("../../../../assert")
local keep = require("../../../../keep")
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

local function hex(buf: buffer): string
	local parts = {}
	for i = 0, buffer.len(buf) - 1 do
		table.insert(parts, string.format("%02X", buffer.readu8(buf, i)))
	end
	return table.concat(parts, " ")
end

-- Bytes written by hand, the way a save holds them, as a Reads over them.
local function readsOf(fill: (any) -> ()): any
	local out = ReusableByteOutStream.new()
	fill(Writes.new(DataOutputStream.new(out)))
	local instream = ReusableByteInStream.new()
	instream:setBytes(out:toByteArray())
	return Reads.new(DataInputStream.new(instream))
end

local function writesTo(): (any, () -> string)
	local out = ReusableByteOutStream.new()
	return Writes.new(DataOutputStream.new(out)), function(): string
		return hex(out:toByteArray())
	end
end

local function initializedBlock(name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile("data/upstream/content/initialized/block.json")).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no block {name} in the initialized dump`, 2)
end

-- A fake building for the blends read: a block, a rotation, a place, and one
-- neighbour (or none) whichever way it is asked.
local function fakeBuild(block: any, x: number, y: number, tx: number, ty: number, neighbour: any?): any
	local b: any = { block = block, x = x, y = y, rotation = 0 }
	function b.nearby(_self: any, _dx: number, _dy: number): any
		return neighbour
	end
	function b.tileX(_self: any): number
		return tx
	end
	function b.tileY(_self: any): number
		return ty
	end
	function b.front(_self: any): any
		return b.frontBuild
	end
	return b
end

local function feedBlock(size: number, rotate: boolean, outputFacing: boolean): any
	return { size = size, outputsPayload = true, rotate = rotate, outputFacing = outputFacing }
end

return keep({ Vars }, {
	["Payload's defaults fit by the tile, and its statics write and read the save flag"] = function()
		build()
		assert.equal(Payload.payloadUnit, 0)
		assert.equal(Payload.payloadBlock, 1)

		local fake: any = {}
		function fake.size(_self: any): number
			return 24
		end
		function fake.x(_self: any): number
			return 7
		end
		function fake.y(_self: any): number
			return -3
		end
		function fake.write(_self: any, w: any)
			w:i(0x01020304)
		end
		assert.equal(Payload.fits(fake, 3), true, "24 units is exactly 3 tiles")
		assert.equal(Payload.fits(fake, f32(2.99)), false)
		assert.equal(Payload.getX(fake), 7)
		assert.equal(Payload.getY(fake), -3)
		assert.equal(Payload.isDead(fake), false)
		assert.equal(Payload.dump(fake), false)
		assert.equal(Payload.rotation(fake), 0)
		Payload.update(fake, {}, {})
		Payload.destroyed(fake)
		Payload.remove(fake)

		local w, bytes = writesTo()
		Payload.write(nil, w)
		assert.equal(bytes(), "00", "no payload is one false byte")
		local w2, bytes2 = writesTo()
		Payload.write(fake, w2)
		assert.equal(bytes2(), "01 01 02 03 04", "the flag, then the payload's own bytes")

		assert.equal(
			Payload.read(readsOf(function(rw: any)
				rw:bool(false)
			end)),
			nil
		)
		assert.errors(function()
			Payload.read(readsOf(function(rw: any)
				rw:bool(true)
				rw:b(7)
			end))
		end, "Unknown payload type: 7")
		assert.errors(function()
			Payload.read(readsOf(function(rw: any)
				rw:bool(true)
				rw:b(Payload.payloadUnit)
				rw:b(100)
			end))
		end, "No type with ID 100 found.")
		-- A unit payload is its class's id and what the unit saves. A unit that mines nothing asks the world for no tile.
		Vars.world = {
			tile = function(): any
				return nil
			end,
		} :: any
		local flown: any = UnitPayload.new(UnitTypes.flare:create(Team.sharded))
		flown.unit.health = 17
		local wu, bytesu = writesTo()
		Payload.write(flown, wu)
		local landed: any = Payload.read(readsOf(function(rw: any)
			Payload.write(flown, rw)
		end))
		assert.truthy(UnitPayload.instanceOf(landed))
		assert.truthy(rawequal(landed.unit.type, UnitTypes.flare))
		assert.equal(landed.unit.health, 17)
		local wv, bytesv = writesTo()
		Payload.write(landed, wv)
		assert.equal(bytesv(), bytesu())
		-- The id's class is made and reads itself from what follows.
		EntityMapping.idMap[99] = function()
			return {
				read = function(unit: any, read: any)
					unit.was = read:s()
				end,
			}
		end
		local ok, err = pcall(function()
			local carried: any = Payload.read(readsOf(function(rw: any)
				rw:bool(true)
				rw:b(Payload.payloadUnit)
				rw:b(99)
				rw:s(1234)
			end))
			assert.truthy(UnitPayload.instanceOf(carried), "a unit payload")
			assert.equal(carried.unit.was, 1234)
			assert.errors(function()
				Payload.read(readsOf(function(rw: any)
					rw:bool(true)
					rw:b(Payload.payloadUnit)
					rw:b(100)
				end))
			end, "No type with ID 100 found.")
		end)
		EntityMapping.idMap[99] = nil :: any
		assert.truthy(ok, err)
		-- A block payload comes back as it was written, on the empty tile.
		local router = Vars.content:block("router") :: any
		local kept: any = BuildPayload.new(router, Team.sharded)
		kept.build.items:add(Items.copper, 1)
		kept.build.health = 17
		local w3, bytes3 = writesTo()
		Payload.write(kept, w3)
		local loaded: any = Payload.read(readsOf(function(rw: any)
			Payload.write(kept, rw)
		end))
		assert.truthy(rawequal(loaded:block(), router))
		assert.truthy(rawequal(loaded.build.team, Team.sharded), "the saved team, not derelict")
		assert.equal(loaded.build.items:get(Items.copper), 1)
		assert.truthy(rawequal(loaded.build.tile, Vars.emptyTile))
		local w4, bytes4 = writesTo()
		Payload.write(loaded, w4)
		assert.equal(bytes4(), bytes3())
	end,

	["BuildPayload reads its building and writes its header bytes"] = function()
		build()
		local router = Vars.content:block("router") :: any
		local calls = {}
		local heldBuild: any = { block = router, x = 11, y = -5, dead = false, tile = "somewhere" }
		function heldBuild.version(_self: any): number
			return 2
		end
		function heldBuild.writeAll(_self: any, w: any)
			w:i(77)
		end
		function heldBuild.remove(_self: any)
			table.insert(calls, "remove")
		end
		function heldBuild.dropped(_self: any)
			table.insert(calls, "dropped")
		end
		local holders: { any } = {}
		function heldBuild.updatePayload(_self: any, unitHolder: any?, buildingHolder: any?)
			table.insert(calls, "updatePayload")
			holders = { unitHolder or "none", buildingHolder or "none" }
		end
		function heldBuild.onDestroyed(self: any)
			table.insert(calls, `onDestroyed, dead {self.dead}`)
		end
		function heldBuild.set(_self: any, x: number, y: number)
			table.insert(calls, `set {x}, {y}`)
		end
		function heldBuild.afterDestroyed(_self: any)
			table.insert(calls, "afterDestroyed")
		end

		local payload = BuildPayload.new(heldBuild)
		assert.truthy(BuildPayload.instanceOf(payload))
		assert.truthy(rawequal(payload:block(), router))
		assert.truthy(rawequal(payload:content(), router))
		assert.truthy(rawequal(payload:requirements(), router.requirements))
		assert.equal(payload:buildTime(), router.buildTime)
		assert.equal(payload:size(), router.size * 8)
		assert.equal(payload:x(), 11)
		assert.equal(payload:getY(), -5)
		assert.equal(payload:isDead(), false)
		heldBuild.dead = true
		assert.equal(payload:isDead(), true)
		heldBuild.dead = false
		assert.equal(payload:dump(), false, "a block payload never dumps itself")
		assert.equal(payload:rotation(), 0)
		assert.equal(payload:fits(1), true)
		assert.equal(payload:fits(0), false)
		router.fullIcon = "iconish"
		assert.equal(payload:icon(), "iconish")
		router.fullIcon = nil

		local other = BuildPayload.new({ block = router })
		assert.equal(payload:contentEquals(other), true)
		assert.equal(payload:contentEquals(BuildPayload.new({ block = Vars.content:block("sorter") })), false)
		assert.equal(payload:contentEquals(UnitPayload.new({ type = {} })), false)
		assert.equal(payload:contentEquals(nil), false)

		payload:remove()
		assert.equal(calls[1], "remove")

		local placed: any = {}
		local tile: any = {}
		function tile.setBlock(_self: any, block: any, team: any, rotation: number, prov: () -> any)
			placed = { block = block, team = team, rotation = rotation, made = prov() }
		end
		heldBuild.team = "teamish"
		payload:place(tile)
		assert.truthy(rawequal(placed.block, router) and placed.rotation == 0 and rawequal(placed.made, heldBuild))
		assert.equal(calls[2], "dropped")

		local w, bytes = writesTo()
		payload:write(w)
		-- the block type byte, the block id as a short, the version byte, then the building's bytes.
		assert.equal(bytes(), string.format("01 %02X %02X 02 00 00 00 4D", router.id // 256, router.id % 256))

		-- In a unit that may not update it, update stops at its guard. Past the guard it parks the building on the
		-- empty tile, and the building updates knowing what holds it.
		payload:update({}, nil)
		assert.equal(heldBuild.tile, "somewhere", "the guard left it alone")
		assert.equal(#calls, 2)
		payload:update(nil, "a building")
		assert.truthy(rawequal(heldBuild.tile, Vars.emptyTile))
		assert.equal(heldBuild.tile.x, 32767 - 20)
		assert.equal(heldBuild.tile.y, 32767 - 20)
		assert.equal(calls[3], "updatePayload")
		assert.equal(holders[1], "none")
		assert.equal(holders[2], "a building")

		payload:destroyed()
		assert.equal(calls[4], "onDestroyed, dead true", "destroyed marks it dead first")
		assert.equal(calls[5], "afterDestroyed")
		payload:set(1, 2, 3)
		assert.equal(calls[6], "set 1, 2", "a block keeps its own rotation")
		local made: any = BuildPayload.new(router, Team.sharded)
		assert.truthy(rawequal(made:block(), router) and rawequal(made.build.team, Team.sharded))
		assert.truthy(rawequal(made.build.tile, Vars.emptyTile))
	end,

	["UnitPayload reads its unit, flashes its overlay, and writes its header bytes"] = function()
		build()
		local seen: any = {}
		local fakeType: any = { fullIcon = "unitish" }
		function fakeType.getTotalRequirements(_self: any): { any }
			return seen.reqs
		end
		function fakeType.getBuildTime(_self: any): number
			return 123
		end
		function fakeType.updatePayload(_self: any, unit: any, uh: any, bh: any)
			seen.updated = { unit = unit, uh = uh, bh = bh }
		end
		seen.reqs = { ItemStack.new(Items.copper, 4) }

		local unit: any = { type = fakeType, x = 3, y = 9, rotation = 45, hitSize = 12 }
		function unit.set(_self: any, x: number, y: number)
			unit.x, unit.y = x, y
		end
		function unit.classId(_self: any): number
			return 9
		end
		function unit.write(_self: any, w: any)
			w:i(55)
		end

		local payload = UnitPayload.new(unit)
		assert.truthy(UnitPayload.instanceOf(payload))
		assert.equal(UnitPayload.overlayDuration, 40)
		assert.equal(payload.overlayTime, 0)
		assert.equal(payload.overlayRegion, nil)
		assert.truthy(rawequal(payload:content(), fakeType))
		assert.truthy(rawequal(payload:requirements(), seen.reqs))
		assert.equal(payload:buildTime(), 123)
		assert.equal(payload:size(), 12)
		assert.equal(payload:rotation(), 45)
		assert.equal(payload:getX(), 3)
		assert.equal(payload:icon(), "unitish")
		assert.equal(payload:isDead(), false)
		assert.equal(payload:fits(f32(1.5)), true, "12 units is a tile and a half")
		assert.equal(payload:fits(1), false)

		payload:set(20, 21, 90)
		assert.equal(unit.x, 20)
		assert.equal(unit.rotation, 90)
		payload:update(nil, "holderish")
		assert.truthy(rawequal(seen.updated.unit, unit) and seen.updated.bh == "holderish")
		assert.equal(payload:contentEquals(UnitPayload.new({ type = fakeType })), true)
		assert.equal(payload:contentEquals(UnitPayload.new({ type = {} })), false)

		payload:showOverlay("regionish")
		assert.equal(payload.overlayRegion, "regionish")
		assert.equal(payload.overlayTime, 1)
		payload.overlayTime = 0.25
		payload:showOverlay(nil)
		assert.equal(payload.overlayTime, f32(0.25), "a nil icon does nothing")
		local drawable: any = {}
		function drawable.getRegion(_self: any): any
			return "drawnish"
		end
		-- Which a headless game's has none of.
		local headless = Vars.headless
		Vars.headless = true
		payload:showOverlay(drawable)
		Vars.headless = false
		assert.equal(payload.overlayRegion, "regionish")
		payload:showOverlay(drawable)
		Vars.headless = headless
		assert.equal(payload.overlayRegion, "drawnish")
		assert.equal(payload.overlayTime, 1)

		local w, bytes = writesTo()
		payload:write(w)
		assert.equal(bytes(), "00 09 00 00 00 37", "the unit type byte, the class id, then the unit")

		local dead = UnitPayload.new({ type = nil })
		assert.equal(dead:dump(), true, "a typeless payload dumps into nothing")
		dead:draw()
		dead:drawShadow(1)
	end,

	["UnitPayload dumps its unit where it may stand, and says why not"] = function()
		build()
		local calls, fired, solidAt = {}, {}, nil
		local dagger = UnitTypes.dagger
		local function unitAt(x: number, y: number): any
			local unit: any = { type = dagger, team = Team.sharded, x = x, y = y, rotation = 90, vel = Vec2.new() }
			function unit.solidity(_self: any): any
				return function(tx: number, ty: number): boolean
					solidAt = { tx, ty }
					return solidAt[1] == 5
				end
			end
			function unit.physicSize(_self: any): number
				return 8
			end
			function unit.add(_self: any)
				table.insert(calls, "add")
			end
			function unit.unloaded(_self: any)
				table.insert(calls, "unloaded")
			end
			return unit
		end
		Events.on(EventType.UnitUnloadEvent, function(e: any)
			table.insert(fired, e.unit)
		end)
		local count, searched, others = Units.count, nil, {}
		Units.count = function(x: number, y: number, width: number, filter: any): number
			searched = { x, y, width }
			local n = 0
			for _, other in others do
				if filter(other) then
					n += 1
				end
			end
			return n
		end
		local function other(grounded: boolean, legs: boolean): any
			return {
				type = { allowLegStep = legs },
				isGrounded = function()
					return grounded
				end,
			}
		end

		local ok, err = pcall(function()
			-- At the cap: it stays, and its warning shows.
			local cap = Vars.state.rules.unitCap
			Vars.state.rules.unitCap, Vars.state.rules.unitCapVariable = 0, false
			local held = UnitPayload.new(unitAt(80, 80))
			assert.equal(held:dump(), false)
			assert.equal(held.overlayTime, 1)
			assert.equal(held.overlayRegion, nil)
			assert.equal(solidAt, nil, "the cap comes first")
			Vars.state.rules.unitCap = cap + 10

			-- Its solidity is asked one unit ahead of it: 83.9 is tile 10 and 84.9 tile 11.
			assert.equal(UnitPayload.new(unitAt(80, 83.9)):dump(), true)
			assert.equal(solidAt[1], 10)
			assert.equal(solidAt[2], 11)
			assert.equal(#fired, 1)
			assert.equal(table.concat(calls, " "), "add unloaded")
			assert.equal(UnitPayload.new(unitAt(40, 80)):dump(), false, "tile 5 is solid")
			assert.equal(#fired, 1)

			-- Only a grounded unit that steps as it does is in its way.
			others = { other(false, false), other(true, true) }
			assert.equal(UnitPayload.new(unitAt(80, 80)):dump(), true)
			assert.equal(searched[1], 80)
			assert.equal(searched[3], f32(8 * f32(1.05)))
			table.insert(others, other(true, false))
			assert.equal(UnitPayload.new(unitAt(80, 80)):dump(), false)
			local flare = unitAt(80, 80)
			flare.type = UnitTypes.flare
			assert.equal(UnitPayload.new(flare):dump(), true, "a flying unit stacks")
			others = {}

			-- What it leaves with: a nudge of up to half a unit each way.
			local leaves = unitAt(80, 80)
			assert.equal(UnitPayload.new(leaves):dump(), true)
			assert.truthy(leaves.vel.x ~= 0 and math.abs(leaves.vel.x) <= 0.5)
			assert.truthy(leaves.vel.y ~= 0 and math.abs(leaves.vel.y) <= 0.5)

			-- A client leaves it to the server.
			local before, client = #calls, Vars.net.client
			Vars.net.client = function()
				return true
			end
			local dumped = UnitPayload.new(unitAt(80, 80)):dump()
			Vars.net.client = client
			assert.equal(dumped, true)
			assert.equal(#calls, before)
		end)
		Units.count = count
		if not ok then
			error(err, 0)
		end
	end,

	["PayloadBlock is upstream's payload base, and blends reads the alignment"] = function()
		build()
		local base = PayloadBlock.new("baseish")
		assert.truthy(PayloadBlock.instanceOf(base))
		assert.truthy(Block.instanceOf(base))
		assert.equal(base.payloadSpeed, f32(0.7))
		assert.equal(base.payloadRotateSpeed, 3)
		assert.equal(base.regionSuffix, "")
		assert.equal(base.topRegion, nil)
		assert.equal(base.outRegion, nil)
		assert.equal(base.inRegion, nil)
		assert.equal(base.update, true)
		assert.equal(base.sync, true)
		assert.truthy(rawequal(base.group, BlockGroup.payloads))
		assert.equal(base.acceptsUnitPayloads, true)
		assert.equal(base.envEnabled, Num.int32(bit32.bor(Env.terrestrial, Env.space, Env.underwater)))
		-- Its sprites are its own, else its mod's for its size, else the game's.
		local atlasBefore = Core.atlas
		local atlas = TextureAtlas.new()
		for _, name in
			{ "error", "baseish-top", "modish-factory-out-3-dark", "factory-top-3-dark", "factory-in-3-dark" }
		do
			atlas:addRegion(name, Texture.new(name, 96, 96), 0, 0, 96, 96)
		end
		atlas:setErrorRegion("error")
		Core.atlas = atlas
		base.size, base.regionSuffix = 3, "-dark"
		base:load()
		assert.equal(base.topRegion.name, "baseish-top")
		assert.equal(base.outRegion:found(), false)
		assert.equal(base.inRegion.name, "factory-in-3-dark")
		base.minfo.mod = { name = "modish" }
		base:load()
		assert.equal(base.topRegion.name, "baseish-top")
		assert.equal(base.outRegion.name, "modish-factory-out-3-dark")
		assert.equal(base.inRegion.name, "factory-in-3-dark")
		base.minfo.mod = nil
		base.size, base.regionSuffix = 1, ""
		Core.atlas = atlasBefore

		local mainSize = { size = 3 }
		-- Nobody there, or a neighbour that doesn't output payloads.
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, nil), 0), false)
		local quiet = fakeBuild({ size = 3, outputsPayload = false }, 48, 24, 6, 3)
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, quiet), 0), false)

		-- Same size, aligned, and not rotating: it feeds.
		local still = fakeBuild(feedBlock(3, false, true), 48, 24, 6, 3)
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, still), 0), true)
		-- Same size but offset by a tile: no alignment, no blend.
		local off = fakeBuild(feedBlock(3, false, true), 56, 24, 7, 3)
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, off), 0), false)
		-- Rotating and facing this block (west of it, facing east, rotation 0): it feeds.
		local facing = fakeBuild(feedBlock(3, true, true), 0, 24, 0, 3)
		facing.rotation = 0
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, facing), 2), true)
		-- Rotating and facing away, with outputFacing: it doesn't.
		local away = fakeBuild(feedBlock(3, true, true), 48, 24, 6, 3)
		away.rotation = 0
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, away), 0), false)
		-- Unless it doesn't care which way it faces.
		away.block = feedBlock(3, true, false)
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, away), 0), true)

		-- A smaller feeder lines up by centre distance, in Y when it faces
		-- east or west ((24 - 8) / 2 = 8 of slack), in X otherwise.
		local small = fakeBuild(feedBlock(1, false, true), 48, 32, 6, 4)
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, small), 0), true, "at the slack")
		small.y = 33
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, small), 0), false, "past the slack")
		small.y = 40
		small.x = 32
		small.rotation = 1
		assert.equal(PayloadBlock.blends(fakeBuild(mainSize, 24, 24, 3, 3, small), 0), true, "north-facing checks X")

		-- Below 0.55 the payload isn't read at all. From there it looks for units, and there are none here.
		PayloadBlock.pushOutput({}, f32(0.54))
		local sized = 0
		local pushed = {}
		function pushed.size(_self: any): number
			sized += 1
			return 24
		end
		function pushed.x(_self: any): number
			return 40
		end
		pushed.y = pushed.x
		Groups.init()
		PayloadBlock.pushOutput(pushed, f32(0.55))
		assert.equal(sized, 1)
	end,

	["BlockProducer eats the recipe scaled and cached; Constructor guards its recipe"] = function()
		build()
		local producer = BlockProducer.new("makeish")
		assert.truthy(BlockProducer.instanceOf(producer))
		assert.truthy(PayloadBlock.instanceOf(producer))
		assert.equal(producer.buildSpeed, f32(0.4))
		assert.equal(producer.size, 3)
		assert.equal(producer.outputsPayload, true)
		assert.equal(producer.hasItems, true)
		assert.equal(producer.solid, true)
		assert.equal(producer.hasPower, true)
		assert.equal(producer.acceptsUnitPayloads, false, "past PayloadBlock's true")
		assert.equal(producer.rotate, true)
		assert.equal(producer.regionRotated1, 1)
		assert.equal(#producer:icons(), 0, "the regions, all nil yet")

		-- The recipe consumer, over a fake producing building.
		local consumer = producer.consumeBuilder:get(0)
		assert.truthy(ConsumeItemDynamic.instanceOf(consumer))
		local recipeBlock: any = {
			requirements = { ItemStack.new(Items.copper, 3), ItemStack.new(Items.lead, 2) },
		}
		local fakeE: any = {}
		function fakeE.recipe(_self: any): any
			return fakeE.current
		end
		fakeE.current = recipeBlock
		local first = consumer.items(fakeE)
		assert.equal(#first, 2)
		assert.truthy(rawequal(first[1].item, Items.copper) and first[1].amount == 3)
		assert.equal(first[2].amount, 2)
		assert.truthy(rawequal(consumer.items(fakeE), first), "the clone is cached per recipe")
		local rules = Vars.state.rules
		rules.buildCostMultiplier = f32(1.5)
		local scaled = consumer.items(fakeE)
		assert.equal(scaled[1].amount, 5, "ceil of 3 * 1.5")
		assert.equal(scaled[2].amount, 3, "ceil of 2 * 1.5")
		fakeE.current = { requirements = { ItemStack.new(Items.coal, 1) } }
		local second = consumer.items(fakeE)
		assert.truthy(not rawequal(second, first) and rawequal(second[1].item, Items.coal))
		fakeE.current = nil
		assert.truthy(rawequal(consumer.items(fakeE), ItemStack.empty), "no recipe, no appetite")
		rules.buildCostMultiplier = 1

		producer:setBars()
		assert.equal(producer.barMap:containsKey("progress"), true)

		local maker = Constructor.new("pickish")
		assert.truthy(Constructor.instanceOf(maker))
		assert.truthy(BlockProducer.instanceOf(maker))
		assert.truthy(Seq.instanceOf(maker.filter))
		assert.equal(maker.filter.size, 0)
		assert.equal(maker.minBlockSize, 1)
		assert.equal(maker.maxBlockSize, 2)
		assert.equal(maker.configurable, true)
		assert.equal(maker.clearOnDoubleTap, true)

		local router = Vars.content:block("router")
		assert.equal(maker:canProduce(router), true, "a producible block with no planet set")
		assert.equal(maker:canProduce(Vars.content:block("salvo")), true, "size 2 is at the maximum, not past it")
		-- On a planet the block isn't shown on, the planet read refuses it.
		local planetRules = Vars.state.rules
		planetRules.planet = Planets.erekir
		assert.equal(maker:canProduce(router), false, "the router is not an Erekir block")
		planetRules.planet = nil
		local vault = Vars.content:block("vault")
		assert.equal(maker:canProduce(vault), false, "size 3 past the maximum of 2")
		-- A content core's coreZoneOnly visibility errors at the indexer
		-- before the core clause, so the clause is held on a hand-made one.
		local corish = (require :: any)("../../../../../src/core/world/blocks/storage/CoreBlock").new("corish")
		assert.equal(maker:canProduce(corish), false, "never a core")
		rules.bannedBlocks:add(router)
		assert.equal(maker:canProduce(router), false, "never a banned block")
		rules.bannedBlocks:remove(router)

		-- The config handler resets a changed recipe's progress, and keeps a
		-- recipe it can't produce out; the clear handler drops it.
		local tile: any = { recipeField = "oldish", progressField = 40 }
		maker.configurations:get(Block)(tile, vault)
		assert.equal(tile.progressField, 0)
		assert.equal(tile.recipeField, "oldish", "too big to take")
		maker.configurations:get(Block.VOID)(tile, nil)
		assert.equal(tile.recipeField, nil)
		-- Over every content block it reaches a stand-in, which has no
		-- isVisible to ask; it can only run once every block class lands.
		assert.errors(function()
			maker:getPlanConfigs(Seq.new())
		end)
	end,

	["the conveyor and router carry upstream's belt data"] = function()
		build()
		local belt = PayloadConveyor.new("beltish")
		assert.truthy(PayloadConveyor.instanceOf(belt))
		assert.truthy(Block.instanceOf(belt))
		assert.equal(PayloadBlock.instanceOf(belt), false, "a conveyor is a Block, not a PayloadBlock")
		assert.equal(belt.moveTime, 45)
		assert.equal(belt.moveForce, 201)
		assert.truthy(rawequal(belt.interp, Interp.pow5))
		assert.equal(belt.payloadLimit, 3)
		assert.equal(belt.pushUnits, true)
		assert.truthy(rawequal(belt.group, BlockGroup.payloads))
		assert.equal(belt.size, 3)
		assert.equal(belt.outputsPayload, true)
		assert.equal(belt.acceptsUnitPayloads, true)
		assert.equal(belt.priority, TargetPriority.transport)
		assert.equal(belt.underBullets, true)
		assert.equal(belt.envEnabled, Num.int32(bit32.bor(Env.terrestrial, Env.space, Env.underwater)))
		belt:init()
		assert.equal(belt.clipSize, f32(3 * 8 * f32(2.1)), "init's clip for oversize loads")
		local atlas = Core.atlas
		Core.atlas = {
			find = function(_self: any, name: string): string
				return `region {name}`
			end,
		} :: any
		local icons = belt:icons()
		Core.atlas = atlas
		assert.equal(table.concat(icons, ", "), `region {belt.name}-icon`)

		local sorter = PayloadRouter.new("sortish")
		assert.truthy(PayloadRouter.instanceOf(sorter))
		assert.truthy(PayloadConveyor.instanceOf(sorter))
		assert.equal(sorter.invert, false)
		assert.equal(sorter.overRegion, nil)
		assert.equal(sorter.outputFacing, false, "past the conveyor's true")
		assert.equal(sorter.configurable, true)
		assert.equal(sorter.clearOnDoubleTap, true)

		local tile: any = {}
		local dagger = Vars.content:unit("dagger")
		sorter.configurations:get(Block)(tile, Vars.content:block("router"))
		assert.truthy(rawequal(tile.sorted, Vars.content:block("router")))
		local UnitType = (require :: any)("../../../../../src/core/type/UnitType")
		sorter.configurations:get(UnitType)(tile, dagger)
		assert.truthy(rawequal(tile.sorted, dagger))
		sorter.configurations:get(Block.VOID)(tile, nil)
		assert.equal(tile.sorted, nil)

		assert.equal(sorter:canSort(dagger), true)
		local rules = Vars.state.rules
		rules.bannedUnits:add(dagger)
		assert.equal(sorter:canSort(dagger), false, "never a banned unit")
		rules.bannedUnits:remove(dagger)
		assert.equal(sorter:canSort(Vars.content:block("core-nucleus")), false, "too big, and a core besides")
		assert.equal(sorter:canSort(Vars.content:block("router")), true, "a sortable block")
		-- What a router's plan draws is held to Java's in tests/core/world/BlockRegions.spec.luau.
	end,

	["the deconstructor, loader and unloader hold upstream's data; init swaps the loader's power"] = function()
		build()
		local taker = PayloadDeconstructor.new("apartish")
		assert.truthy(PayloadDeconstructor.instanceOf(taker))
		assert.equal(taker.maxPayloadSize, 4)
		assert.equal(taker.deconstructSpeed, f32(2.5))
		assert.equal(taker.dumpRate, 4)
		assert.equal(taker.itemBuffer, 0)
		assert.equal(taker.outputsPayload, false)
		assert.equal(taker.acceptsPayload, true)
		assert.equal(taker.rotate, false)
		assert.equal(taker.size, 5)
		assert.equal(taker.payloadSpeed, 1, "past PayloadBlock's 0.7")
		assert.equal(taker.clipSize, 120)
		assert.equal(taker.itemCapacity, 100)
		taker:setBars()
		assert.equal(taker.barMap:containsKey("progress"), true)
		assert.equal(taker.barMap:containsKey("health"), true)

		local loader = PayloadLoader.new("loadish")
		assert.truthy(PayloadLoader.instanceOf(loader))
		assert.equal(loader.timerLoad, 1, "after Block's dump timer")
		assert.equal(loader.timers, 2)
		assert.equal(loader.loadTime, 2)
		assert.equal(loader.itemsLoaded, 8)
		assert.equal(loader.liquidsLoaded, 40)
		assert.equal(loader.maxBlockSize, 3)
		assert.equal(loader.maxPowerConsumption, 40)
		assert.equal(loader.loadPowerDynamic, true)
		assert.equal(loader.basePowerUse, 0, "init's to write")
		assert.equal(loader.hasLiquids, true)
		assert.equal(loader.liquidCapacity, 100)
		assert.equal(loader.canOverdrive, false)
		assert.equal(loader:outputsItems(), false)

		-- As the content definition does: a plain power use, which init
		-- reads as its base and replaces with the dynamic one.
		loader:consumePower(2)
		loader:init()
		assert.equal(loader.basePowerUse, 2)
		assert.truthy(ConsumePowerDynamic.instanceOf(loader.consPower))
		assert.equal(loader.consPower.displayedPowerUsage, 2)
		assert.equal(loader.consPower.usage, 0, "ConsumePower's hidden usage under the function")
		assert.equal(loader.consumeBuilder.size, 1, "the plain consumer was replaced, not kept")
		assert.truthy(rawequal(loader.consumeBuilder:get(0), loader.consPower))
		local usage = loader.consPower.usageFunc
		local fakeB: any = { exporting = false }
		function fakeB.shouldConsume(_self: any): boolean
			return fakeB.on
		end
		function fakeB.hasBattery(_self: any): boolean
			return fakeB.battery
		end
		fakeB.on, fakeB.battery = false, false
		assert.equal(usage(fakeB), 0, "nothing to load, nothing drawn")
		fakeB.on = true
		assert.equal(usage(fakeB), 2, "the base while loading")
		fakeB.battery = true
		assert.equal(usage(fakeB), 42, "base plus the charging draw")
		fakeB.exporting = true
		assert.equal(usage(fakeB), 2, "not while exporting")
		loader:setBars()
		assert.equal(loader.barMap:containsKey("progress"), true)

		local drainer = PayloadUnloader.new("drainish")
		assert.truthy(PayloadUnloader.instanceOf(drainer))
		assert.truthy(PayloadLoader.instanceOf(drainer))
		assert.equal(drainer.offloadSpeed, 4)
		assert.equal(drainer.maxPowerUnload, 80)
		assert.equal(drainer.outputsPower, true)
		assert.equal(drainer.outputsLiquid, true)
		assert.equal(drainer.loadPowerDynamic, false)
		assert.equal(drainer:outputsItems(), true, "past the loader's false")
		assert.equal(drainer:rotatedOutput(0, 0), false, "never, past its rotate")
		drainer:consumePower(2)
		drainer:init()
		assert.equal(drainer.basePowerUse, 0, "no swap without the dynamic flag")
		assert.truthy(ConsumePower.instanceOf(drainer.consPower))
		assert.equal(ConsumePowerDynamic.instanceOf(drainer.consPower), false)
		assert.equal(drainer.consPower.usage, 2)
	end,

	["the source makes what it's told; the void burns what it gets"] = function()
		build()
		local source = PayloadSource.new("freeish")
		assert.truthy(PayloadSource.instanceOf(source))
		assert.truthy(PayloadBlock.instanceOf(source))
		assert.equal(source.hasPower, false)
		assert.equal(source.selectionRows, 8)
		assert.equal(source.selectionColumns, 8)
		assert.equal(source.clipSize, 120)
		assert.equal(source.noUpdateDisabled, true)
		assert.equal(source.acceptsUnitPayloads, false, "past PayloadBlock's true")
		assert.equal(source.commandable, true)
		assert.equal(source.regionRotated1, 1)

		local dagger = Vars.content:unit("dagger")
		assert.equal(source:canProduce(dagger), true)
		local rules = Vars.state.rules
		rules.bannedUnits:add(dagger)
		assert.equal(source:canProduce(dagger), false)
		rules.bannedUnits:remove(dagger)
		assert.equal(source:canProduce(Vars.content:block("vault")), false, "size 3 is not under its own 3")
		assert.equal(source:canProduce(Vars.content:block("router")), true, "a producible block")

		local UnitType = (require :: any)("../../../../../src/core/type/UnitType")
		local make: any = { scl = 0.6, payload = "heldish" }
		source.configurations:get(UnitType)(make, dagger)
		assert.truthy(rawequal(make.unit, dagger))
		assert.equal(make.configBlock, nil)
		assert.equal(make.payload, nil, "a new pick drops the held payload")
		assert.equal(make.scl, 0)
		make.scl = 0.5
		source.configurations:get(UnitType)(make, dagger)
		assert.equal(make.scl, f32(0.5), "the same pick again changes nothing")
		source.configurations:get(Block)(make, Vars.content:block("vault"))
		assert.truthy(rawequal(make.unit, dagger), "a block it can't make changes nothing")
		source.configurations:get(Block.VOID)(make, nil)
		assert.equal(make.unit, nil)
		assert.equal(make.scl, 0)

		local void = PayloadVoid.new("burnish")
		assert.truthy(PayloadVoid.instanceOf(void))
		assert.truthy(rawequal(void.incinerateEffect, Fx.blastExplosion))
		assert.equal(sounds.name(void.incinerateSound), "unitExplode1")
		assert.equal(void.outputsPayload, false)
		assert.equal(void.acceptsPayload, true)
		assert.equal(void.rotate, false)
		assert.equal(void.payloadSpeed, f32(1.2))
		assert.equal(void.clipSize, 120)
		assert.equal(#void:icons(), 0, "the regions, all nil yet")
	end,

	["the payload mass driver links like upstream's, and SingleBlockProducer defaults to the router"] = function()
		build()
		local driver = PayloadMassDriver.new("throwish")
		assert.truthy(PayloadMassDriver.instanceOf(driver))
		assert.truthy(PayloadBlock.instanceOf(driver))
		assert.equal(driver.range, 100)
		assert.equal(driver.rotateSpeed, 5)
		assert.equal(driver.length, f32(89 / 8))
		assert.equal(driver.knockback, 5)
		assert.equal(driver.reload, 30)
		assert.equal(driver.chargeTime, 100)
		assert.equal(driver.maxPayloadSize, 3)
		assert.equal(driver.grabWidth, 8)
		assert.equal(driver.grabHeight, f32(11 / 4))
		assert.truthy(rawequal(driver.shootEffect, Fx.shootBig2))
		assert.truthy(rawequal(driver.smokeEffect, Fx.shootPayloadDriver))
		assert.truthy(rawequal(driver.receiveEffect, Fx.payloadReceive))
		assert.equal(sounds.name(driver.shootSound), "massdriver")
		assert.equal(driver.shootSoundVolume, f32(0.7))
		assert.equal(driver.shake, 3)
		assert.equal(driver.transferEffect.lifetime, 11, "an effect of its own")
		assert.equal(driver.transferEffect.clip, 600)
		assert.equal(driver.transferEffect.layer, Layer.flyingUnitLow - 1)
		assert.truthy(rawequal(Effect.get(driver.transferEffect.id), driver.transferEffect))
		assert.truthy(rawequal(driver.group, BlockGroup.units))
		assert.equal(driver.outlineIcon, true)
		assert.equal(driver.regionRotated1, 1)

		local state = PayloadMassDriver.PayloadDriverState
		assert.equal(state.idle.name, "idle")
		assert.equal(state.idle.ordinal, 0)
		assert.equal(state.shooting.ordinal, 2)
		assert.equal(#state.all, 3)
		assert.truthy(rawequal(state.all[2], state.accepting))

		local data = PayloadMassDriver.PayloadMassDriverData.new(1, 2, 3, 4, "payish")
		assert.equal(data.x, 1)
		assert.equal(data.oy, 4)
		assert.equal(data.payload, "payish")

		local tile: any = {}
		function tile.tileX(_self: any): number
			return 10
		end
		function tile.tileY(_self: any): number
			return 20
		end
		driver.configurations:get(Point2)(tile, Point2.new(1, -2))
		assert.equal(tile.link, Point2.pack(11, 18), "a point config is relative to the tile")
		driver.configurations:get(Block.INTEGER)(tile, 4242)
		assert.equal(tile.link, 4242, "an int config is the packed link itself")

		driver.baseRegion, driver.outRegion, driver.region = "baseish", "outish", "regionish"
		assert.equal(driver:icons()[1], "baseish")
		assert.equal(driver:icons()[3], "regionish")
		driver.leftRegion, driver.rightRegion, driver.capRegion = "leftish", "rightish", "capish"
		local outlined = Seq.new()
		driver:getRegionsToOutline(outlined)
		assert.equal(outlined.size, 3)
		assert.equal(outlined:get(0), "leftish")
		assert.equal(outlined:get(2), "capish")

		driver:init()
		assert.equal(driver.clipSize, 216, "init's clip runs past its range")

		local single = SingleBlockProducer.new("oneish")
		assert.truthy(SingleBlockProducer.instanceOf(single))
		assert.truthy(BlockProducer.instanceOf(single))
		assert.truthy(rawequal(single.result, Blocks.router), "the router until a result is named")
	end,

	["each block's setStats adds Java's entries"] = function()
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
		local maker = statBlock(Constructor.new("statshape-constructor"))
		maker.minBlockSize = 1
		maker.maxBlockSize = 2
		maker.buildSpeed = f32(0.4)
		byName.blockConstructor = maker
		local belt = statBlock(PayloadConveyor.new("statshape-payload-conveyor"))
		belt.payloadLimit = 3
		byName.payloadConveyor = belt
		local driver = statBlock(PayloadMassDriver.new("statshape-payload-mass-driver"))
		driver.maxPayloadSize = 3
		driver.chargeTime = 100
		driver.reload = 30
		driver.range = 100
		byName.payloadMassDriver = driver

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
		assert.equal(seen, 3, "every Java payload case replayed")

		-- The payload capacities' text.
		local function statValues(block: any, statName: string): any
			for _, entry in block.stats:toMap():entries() do
				for _, inner in entry.value:entries() do
					if inner.key.name == statName then
						return inner.value
					end
				end
			end
			return nil
		end
		for _, name in { "payloadConveyor", "payloadMassDriver" } do
			local capacityValues = statValues(byName[name], "payloadCapacity")
			assert.equal(capacityValues.size, 1, name)
			assert.equal(
				statshape.texts(byName[name].stats, "payloadCapacity"),
				{ { "3x3", " ???unit.blockssquared???" } },
				`{name}'s capacity`
			)
		end
	end,

	["every payload block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose payload blocks this test holds to the dump.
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
			["mindustry.world.blocks.payloads.BlockProducer"] = true,
			["mindustry.world.blocks.payloads.Constructor"] = true,
			["mindustry.world.blocks.payloads.PayloadBlock"] = true,
			["mindustry.world.blocks.payloads.PayloadConveyor"] = true,
			["mindustry.world.blocks.payloads.PayloadDeconstructor"] = true,
			["mindustry.world.blocks.payloads.PayloadLoader"] = true,
			["mindustry.world.blocks.payloads.PayloadMassDriver"] = true,
			["mindustry.world.blocks.payloads.PayloadRouter"] = true,
			["mindustry.world.blocks.payloads.PayloadSource"] = true,
			["mindustry.world.blocks.payloads.PayloadUnloader"] = true,
			["mindustry.world.blocks.payloads.PayloadVoid"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			-- The check expects the tech trees' planets; a block in no tree gets its planet
			-- from Block.postInit instead, and is held to the dump below (PowerBlocks.spec).
			if ours[mismatch.class] and mismatch.field ~= "shownPlanets" then
				table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets
		-- is Java's, and init's wiring is real: the loader's dynamic power
		-- and read base use, the constructor's consumer back in its class,
		-- and the mass driver's transfer effect out of the dump.
		local content = Vars.content
		for _, name in { "payload-conveyor", "reinforced-payload-conveyor" } do
			assert.truthy(PayloadConveyor.instanceOf(content:block(name)), name)
			assert.equal(PayloadRouter.instanceOf(content:block(name)), false, name)
		end
		for _, name in { "payload-router", "reinforced-payload-router" } do
			assert.truthy(PayloadRouter.instanceOf(content:block(name)), name)
		end
		for _, name in { "payload-mass-driver", "large-payload-mass-driver" } do
			assert.truthy(PayloadMassDriver.instanceOf(content:block(name)), name)
		end
		for _, name in { "small-deconstructor", "deconstructor" } do
			assert.truthy(PayloadDeconstructor.instanceOf(content:block(name)), name)
		end
		for _, name in { "constructor", "large-constructor" } do
			assert.truthy(Constructor.instanceOf(content:block(name)), name)
		end
		assert.truthy(PayloadLoader.instanceOf(content:block("payload-loader")))
		assert.equal(PayloadUnloader.instanceOf(content:block("payload-loader")), false)
		assert.truthy(PayloadUnloader.instanceOf(content:block("payload-unloader")))
		assert.truthy(PayloadSource.instanceOf(content:block("payload-source")))
		assert.truthy(PayloadVoid.instanceOf(content:block("payload-void")))

		local contentLoader = content:block("payload-loader") :: any
		assert.truthy(ConsumePowerDynamic.instanceOf(contentLoader.consPower), "init swapped its power")
		assert.equal(contentLoader.basePowerUse, 2, "read off the plain consumer it replaced")
		assert.equal(contentLoader.consPower.displayedPowerUsage, 2)
		assert.equal(contentLoader.timerLoad >= 1, true)
		local contentMaker = content:block("constructor") :: any
		assert.truthy(ConsumeItemDynamic.instanceOf(contentMaker.consumers[1]), "its consumer has its class")
		local contentDriver = content:block("payload-mass-driver") :: any
		assert.truthy(contentDriver.transferEffect ~= nil, "it has the dump's effect")
		assert.truthy(rawequal(contentDriver.transferEffect, ContentData.effects()[356]))

		local names = {
			"payload-conveyor",
			"payload-router",
			"reinforced-payload-conveyor",
			"reinforced-payload-router",
			"payload-mass-driver",
			"large-payload-mass-driver",
			"small-deconstructor",
			"deconstructor",
			"constructor",
			"large-constructor",
			"payload-loader",
			"payload-unloader",
			"payload-source",
			"payload-void",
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
})
