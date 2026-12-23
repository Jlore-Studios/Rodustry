--!strict
-- Rodustry: original file (GPL-3.0).
-- What UnitType loads and draws, against upstream: every unit type's regions, and five units of each, of the type's own
-- class and in a random state, as the type is and with fields of its own (data/upstream/vectors/units-bodies.json, which
-- tools/extract/VectorsUnitsDraw.java writes). Colors, layers, regions and blendings match exactly, places within
-- tests/drawn.luau's tolerance.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local unitdraws = require("../../unitdraws")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local Fonts = require("../../../src/core/ui/Fonts") :: any
local ItemStack = require("../../../src/core/type/ItemStack")
local Leg = require("../../../src/core/entities/Leg")
local Num = require("../../../src/core/java/Num")
local Seq = require("../../../src/core/arc/struct/Seq")
local DrawPart = require("../../../src/core/entities/part/DrawPart")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Trail = require("../../../src/core/graphics/Trail")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local fromBits = Num.intBitsToFloat
local f32 = Num.f32
local put, value = unitdraws.put, unitdraws.value

local data: any = nil

local SPECIAL = {
	team = true,
	lastDrownFloor = true,
	stack = true,
	mineTile = true,
	legs = true,
	payload = true,
	trail = true,
	mounts = true,
}
-- The fields a case may set to null, which the file's null can't tell from one it leaves.
local NULLABLE = { "engineColor", "trailColor", "shieldColor" }

-- The Java's ProbePayload and ProbeAbility.
local Payload: any = {}
Payload.__index = Payload
function Payload.set(self: any, x: number, y: number, rotation: number)
	self.x, self.y, self.rotation = x, y, rotation
end
function Payload.draw(self: any)
	Draw.rect("beam", self.x, self.y, 9, 11, self.rotation)
end

local ability = {
	draw = function(_self: any, unit: any)
		Draw.rect("beam", unit.x, unit.y)
		Draw.color(0.2, 0.4, 0.6, 0.8)
		Draw.mixcol(Color.red, 0.5)
	end,
}

local function byName(kind: any, name: string): any
	local found = Vars.content:getByName(kind, name)
	assert.truthy(found ~= nil, name)
	return found
end

local function regionNames(regions: any): { any }
	local names = {}
	for i, region in regions or {} do
		names[i] = region.name
	end
	return names
end

-- Loads every type, with the view, the world and the colors that the Java's bodies() gave them, for body.
local function withBodies(body: () -> ())
	return function()
		if data == nil then
			data = json.decode(fs.readFile("data/upstream/vectors/units-bodies.json"))
		end
		unitdraws.view(data.regions, function()
			local undo: { () -> () } = {}
			for name, v in data.mapColors do
				local block = byName(ContentType.block, name)
				local was = block.mapColor
				block.mapColor = value(v)
				table.insert(undo, function()
					block.mapColor = was
				end)
			end
			for _, name in data.items do
				local item = byName(ContentType.item, name)
				local was = item.fullIcon
				item.fullIcon = Core.atlas:find("item-" .. name)
				table.insert(undo, function()
					item.fullIcon = was
				end)
			end
			local world = World.new()
			Vars.world = world
			world:resize(60, 60)
			world.tiles:fill()
			for at = 0, 3599 do
				local k = tonumber(string.sub(data.floors.map, at + 1, at + 1)) :: number
				world:tile(at % 60, at // 60).floorField = byName(ContentType.block, data.floors.names[k + 1])
			end
			Vars.player = {
				team = function()
					return Team.derelict
				end,
			}
			local delta, scl = Time.delta, Draw.sclField
			Time.delta = 1
			Draw.sclField = 0.25
			for _, case in data.types do
				local type_ = byName(ContentType.unit, case.type)
				local was = table.clone(type_)
				table.insert(undo, function()
					table.clear(type_)
					for name, v in was :: any do
						type_[name] = v
					end
				end)
				type_:loadIcon()
				type_:load()
			end
			local ok, why = pcall(body)
			for i = #undo, 1, -1 do
				undo[i]()
			end
			Time.delta, Draw.sclField = delta, scl
			if not ok then
				error(why, 0)
			end
		end)
	end
end

local function unitOf(type_: any, note: any): any
	local u = type_:create(Team.get(note.team))
	put(u, note, SPECIAL)
	if note.lastDrownFloor ~= nil then
		u.lastDrownFloor = byName(ContentType.block, note.lastDrownFloor)
	end
	u.stack = ItemStack.new(byName(ContentType.item, note.stack[1]), note.stack[2])
	if note.mineTile ~= nil then
		u.mineTile = Vars.world:tile(note.mineTile[1], note.mineTile[2])
	end
	if note.legs ~= nil then
		u.legs = {}
		for i, l in note.legs do
			local leg: any = Leg.new()
			leg.joint:set(fromBits(l[1]), fromBits(l[2]))
			leg.base:set(fromBits(l[3]), fromBits(l[4]))
			leg.moving, leg.stage = l[5], fromBits(l[6])
			u.legs[i] = leg
		end
	end
	if note.payload then
		u.payloads = Seq.with(setmetatable({}, Payload))
	end
	if note.trail ~= nil then
		u.trail = Trail.new(6)
		for _, p in note.trail do
			u.trail:update(fromBits(p[1]), fromBits(p[2]), fromBits(p[3]))
		end
	end
	if #note.mounts == 0 then
		u.mounts = {}
	end
	assert.equal(#u.mounts, #note.mounts)
	for i, mount in note.mounts do
		put(u.mounts[i], mount)
	end
	u.abilities = { ability, ability }
	return u
end

return keep({ Core, Vars }, {
	["every unit type loads the regions Java's does"] = withBodies(function()
		assert.equal(#data.types, 70)
		for _, case in data.types do
			local t = byName(ContentType.unit, case.type)
			local outlines = Seq.new()
			t:getRegionsToOutline(outlines)
			local treads = {}
			for i, frames in t.treadRegions or {} do
				treads[i] = regionNames(frames)
			end
			assert.equal({
				regions = regionNames({
					t.region,
					t.previewRegion,
					t.legRegion,
					t.jointRegion,
					t.baseJointRegion,
					t.footRegion,
					t.treadRegion,
					t.itemCircleRegion,
					t.legBaseRegion,
					t.baseRegion,
					t.cellRegion,
					t.mineLaserRegion,
					t.mineLaserEndRegion,
					t.softShadowRegion,
					t.outlineRegion,
					t.shadowRegion,
				}),
				wrecks = regionNames(t.wreckRegions),
				segments = regionNames(t.segmentRegions),
				segmentOutlines = regionNames(t.segmentOutlineRegions),
				segmentCells = regionNames(t.segmentCellRegions),
				treads = treads,
				outlines = regionNames(outlines:toArray()),
				clipSize = Num.floatToRawIntBits(t.clipSize),
			}, case.loaded, case.type)
		end
	end),

	["units of every type draw as Java's do"] = withBodies(function()
		assert.equal(#data.cases, 350)
		local wrong: { string } = {}
		for i, case in data.cases do
			local type_ = byName(ContentType.unit, case.type)
			local was = {}
			for name in case.fields do
				was[name] = type_[name]
			end
			local colors = {}
			if next(case.fields) ~= nil then
				for _, name in NULLABLE do
					colors[name] = type_[name]
					type_[name] = nil
				end
			end
			put(type_, case.fields)
			local u = unitOf(type_, case.unit)
			-- The builder's own drawing is the entities lane's, and these units build nothing.
			local built = 0
			u.drawBuilding = function()
				built += 1
			end

			unitdraws.start(case)
			Vars.state.rules.unitLight = case.light
			Draw.xscl = fromBits(case.xscl)
			local ok, why = pcall(function()
				type_:draw(u)
				assert.equal(built, if u:isAdded() and type_.buildSpeed > 0 then 1 else 0, "drawBuilding")
				assert.equal(u.shadowAlpha, fromBits(case.after[1]), "shadowAlpha")
				assert.equal(u.x, fromBits(case.after[2]), "x")
				assert.equal(u.y, fromBits(case.after[3]), "y")
				unitdraws.check(case.draws, "draws")
				type_:drawUnitSoftShadow(u, 0.5)
				type_:drawUnitSoftShadow(f32(u.x + 1), f32(u.y + 2), f32(u.rotation + 3), 0.25)
				unitdraws.check(case.shadows, "soft shadows")
			end)
			for name, v in was do
				type_[name] = v
			end
			for _, name in NULLABLE do
				if next(case.fields) ~= nil then
					type_[name] = colors[name]
				end
			end
			if not ok then
				table.insert(wrong, `{i}, {case.type}: {why}`)
				unitdraws.fresh()
				Draw.reset()
			end
		end
		assert.truthy(#wrong == 0, `{#wrong} units: {table.concat(wrong, "\n", 1, math.min(#wrong, 12))}`)
	end),

	["a unit hidden by fog, one under water and a segment"] = withBodies(function()
		local type_ = byName(ContentType.unit, "latum")
		local u = type_:create(Team.sharded)
		u.added, u.x, u.y, u.crawlTime = true, 100, 100, 7
		u.inFogTo = function(_self: any, team: any): boolean
			assert.equal(team, Team.derelict)
			return true
		end
		type_:draw(u)
		assert.equal(unitdraws.list.count, 0)

		-- No unit of the content is of these two components: what upstream's lines say is checked here.
		local dagger = byName(ContentType.unit, "dagger")
		local under = dagger:create(Team.sharded)
		under.x, under.y = 100, 100
		under.components = table.clone(under.components)
		under.components.UnderwaterMoveComp = true
		local floor = under:floorOn()
		local was = floor.mapColor
		floor.mapColor = Color.new(0.5, 0.25, 1, 1)
		dagger:drawUnitBody(under)
		floor.mapColor = was
		assert.equal(unitdraws.list.count, 1)
		local mixed = Color.toFloatBits(Num.f32(0.45), Num.f32(0.225), Num.f32(0.9), 1)
		assert.equal(unitdraws.list:mixColor(0), bit32.band(Num.floatToRawIntBits(mixed), 0xFFFFFFFF))

		-- A segment crawls with its head, as far behind it as its index, on its own layer.
		local function drawn(order: boolean, segment: boolean): ({ number }, number)
			unitdraws.fresh()
			local seg = type_:create(Team.sharded)
			seg.added, seg.x, seg.y, seg.crawlTime = true, 100, 100, 7
			if segment then
				seg.components = table.clone(seg.components)
				seg.components.SegmentComp = true
				seg.segmentIndex = 3
				seg.headSegment = { crawlTime = 11, components = { CrawlComp = true } }
			else
				seg.crawlTime = 11 + 3 * type_.segmentPhase * type_.segments
			end
			local layer = type_.segmentLayerOrder
			type_.segmentLayerOrder = order
			type_:drawCrawl(seg)
			local places = {}
			for i = 0, unitdraws.list.count - 1 do
				table.insert(places, (unitdraws.list:sprite(i)))
			end
			local z = 0
			type_.drawCrawl = function()
				z = Draw.z()
			end
			seg.abilities = {}
			seg.drawBuilding = function() end
			type_:draw(seg)
			type_.drawCrawl, type_.segmentLayerOrder = nil, layer
			return places, z
		end
		local places, high = drawn(true, true)
		local same = drawn(true, false)
		assert.truthy(#places > 0)
		assert.equal(places, same)
		local _, low = drawn(false, true)
		-- One that lost its head crawls by its own time.
		local lost = type_:create(Team.sharded)
		lost.components = table.clone(lost.components)
		lost.components.SegmentComp = true
		unitdraws.fresh()
		type_:drawCrawl(lost)
		assert.truthy(unitdraws.list.count > 0)
		assert.equal(high, f32(type_.groundLayer + f32(3 / 4000)))
		assert.equal(low, f32(f32(type_.groundLayer - f32(3 / 4000)) + f32(0.01)))
	end),

	["without linear filtering a large unit's soft shadow is the finer region"] = withBodies(function()
		Core.settings = {
			getBool = function(_self: any, name: string, def: boolean): boolean
				assert.equal(name, "linear")
				assert.equal(def, true)
				return false
			end,
		}
		local want = { dagger = "particle", fortress = "circle-shadow" }
		for name, region in want do
			local type_ = byName(ContentType.unit, name)
			local hitSize = type_.hitSize
			if name == "dagger" then
				type_.hitSize = 10
			end
			type_:load()
			type_.hitSize = hitSize
			assert.equal(type_.softShadowRegion, Core.atlas:find(region), name)
		end
		local square = byName(ContentType.unit, "dagger")
		square.squareShape = true
		square:load()
		assert.equal(square.softShadowRegion, Core.atlas:find("square-shadow"))
	end),

	["a part without a mount is drawn at rest"] = withBodies(function()
		local type_ = byName(ContentType.unit, "dagger")
		-- Upstream: params.set(0f, 0f, 0f, 0f, 0f, 0f, unit.x, unit.y, unit.rotation).
		local u = type_:create(Team.sharded)
		u.x, u.y, u.rotation, u.mounts = 100, 120, 35, {}
		u.drawBuilding = function() end
		local seen: { { number } } = {}
		local parts = type_.parts
		type_.parts = Seq.with({
			weaponIndex = 0,
			draw = function(_self: any, params: any)
				table.insert(seen, {
					params.warmup,
					params.reload,
					params.smoothReload,
					params.heat,
					params.recoil,
					params.charge,
					params.x,
					params.y,
					params.rotation,
				})
			end,
		})
		DrawPart.params:set(1, 2, 3, 4, 5, 6, 7, 8, 9)
		type_:draw(u)
		type_.parts = parts
		assert.equal(seen, { { 0, 0, 0, 0, 0, 0, 100, 120, 35 } })
	end),

	["the count of items is written for a local player's unit, but not over pixels"] = withBodies(function()
		local type_ = byName(ContentType.unit, "mono")
		local u = type_:create(Team.sharded)
		u.stack = ItemStack.new(byName(ContentType.item, "copper"), 3)
		u.itemTime = 1
		local mine = true
		u.isLocal = function()
			return mine
		end
		local outline, written = Fonts.outline, {}
		Fonts.outline = {
			draw = function(_self: any, text: string)
				table.insert(written, text)
			end,
		}
		type_:drawUnitItems(u)
		mine = false
		type_:drawUnitItems(u)
		mine = true
		unitdraws.renderer.pixelate = true
		type_:drawUnitItems(u)
		Fonts.outline = outline
		-- how and where is UnitScreens.spec's
		assert.equal(written, { "3" })
	end),
})
