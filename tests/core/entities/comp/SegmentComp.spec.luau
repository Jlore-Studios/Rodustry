--!strict
-- Rodustry: original file (GPL-3.0).
-- SegmentComp (src/core/entities/comp/SegmentComp.luau) on real units in a world: a chain that a type spawns, follows
-- its head, breaks and joins. No unit upstream is in segments, so Java makes no class of the comp and there is no run
-- of it to compare with: what is expected here is read off SegmentComp.java and UnitType.spawn.

local assert = require("../../../assert")
local savefiles = require("../../../savefiles")
local Angles = require("../../../../src/core/arc/math/Angles")
local Blocks = require("../../../../src/core/content/Blocks")
local CommandAI = require("../../../../src/core/ai/types/CommandAI")
local CrawlComp = require("../../../../src/core/entities/comp/CrawlComp")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local Groups = require("../../../../src/core/gen/Groups")
local PhysicsProcess = require("../../../../src/core/async/PhysicsProcess")
local SegmentComp = require("../../../../src/core/entities/comp/SegmentComp")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local Time = require("../../../../src/core/arc/util/Time")
local UnitComp = require("../../../../src/core/entities/comp/UnitComp")
local UnitTypes = require("../../../../src/core/content/UnitTypes")
local Vars = require("../../../../src/core/Vars")

local Segment: any =
	EntityProcess.define({ name = "SegmentUnit", value = { UnitComp, CrawlComp, SegmentComp }, serialize = false })

local SPACING = 10

-- Runs test on an empty map with renale made of `count` segments after its head, and puts the type back.
local function withChains(count: number, test: (type: any) -> ())
	Vars.logic:reset()
	savefiles.begin(1)
	Vars.world:loadGenerator(60, 60, function(tiles: any)
		for y = 0, 59 do
			for x = 0, 59 do
				tiles:set(x, y, Tile.new(x, y, Blocks.stone, Blocks.air, Blocks.air))
			end
		end
	end)
	-- A team without a core may have no units: the cap would kill them.
	Vars.state.rules.unitCap = 100
	local type: any = UnitTypes.renale
	local kept = {}
	for field, value in
		{
			constructor = Segment.create,
			sample = Segment.create(),
			segmentUnits = count,
			segmentSpacing = SPACING,
			segmentRotationRange = 40,
		} :: { [string]: any }
	do
		kept[field] = type[field]
		type[field] = value
	end
	local delta = Time.delta
	Time.delta = 1
	local ok, err = pcall(test, type)
	Time.delta = delta
	for field, value in kept do
		type[field] = value
	end
	if not ok then
		error(err, 0)
	end
end

-- A chain from its head to its last segment, checked both ways.
local function chain(head: any): { any }
	local out = { head }
	while out[#out].childSegment ~= nil do
		local child = out[#out].childSegment
		assert.equal(child.parentSegment, out[#out], `segment {#out}'s parent`)
		table.insert(out, child)
	end
	return out
end

local function spawn(type: any): { any }
	return chain(type:spawn(Team.sharded, 240, 240, 0))
end

local function distance(a: any, b: any): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

return savefiles.inGame({
	["a type spawns its segments in a line behind the head, about the place it is told"] = function()
		withChains(3, function(type)
			local called = {}
			local head = type:spawn(Team.sharded, 240, 240, 0, function(unit: any)
				table.insert(called, unit)
			end)
			local units = chain(head)
			assert.equal(#units, 4)
			assert.equal(Groups.unit:size(), 4)
			for i, unit in units do
				assert.equal(called[i], unit, `callback {i}`)
				assert.near(unit.x, 240 + SPACING * 3 / 2 - SPACING * (i - 1), 1e-3, `x of {i}`)
				assert.near(unit.y, 240, 1e-3, `y of {i}`)
			end
		end)
	end,

	["the end and the middle may be other types"] = function()
		withChains(3, function(type)
			local latum: any = UnitTypes.latum
			local constructor = latum.constructor
			latum.constructor = Segment.create
			type.segmentEndUnit = latum
			local names = {}
			for i, unit in spawn(type) do
				names[i] = unit.type.name
			end
			type.segmentEndUnit = nil
			latum.constructor = constructor
			assert.equal(table.concat(names, " "), "renale renale renale latum")
		end)
	end,

	["only the head is controlled, collides and is told what to do"] = function()
		withChains(2, function(type)
			local units = spawn(type)
			for i, unit in units do
				local head = i == 1
				assert.equal(unit:isHead(), head, `isHead {i}`)
				assert.equal(unit:shouldUpdateController(), head, `shouldUpdateController {i}`)
				assert.equal(unit:playerControllable(), head and type.playerControllable, `playerControllable {i}`)
				assert.equal(unit:ignoreSolids(), not head, `ignoreSolids {i}`)
				assert.equal(unit:collisionLayer(), if head then PhysicsProcess.layerLegs else -1, `layer {i}`)
				unit:setController(CommandAI.new())
				assert.equal(unit:isCommandable(), head, `isCommandable {i}`)
			end
			type.legPhysicsLayer = false
			local ground = units[1]:collisionLayer()
			units[1].elevation = 1
			local air = units[1]:collisionLayer()
			type.legPhysicsLayer = true
			assert.equal(ground, PhysicsProcess.layerGround)
			assert.equal(air, PhysicsProcess.layerFlying)
			assert.equal(units[1]:ignoreSolids(), true, "a head in the air")
		end)
	end,

	["segments follow the head, each its spacing behind the one before and within the range of its angle"] = function()
		withChains(4, function(type)
			-- Slower than a fifth of the type's speed, a segment turns by a part of the way to its parent.
			for _, speed in { 1, 0.1 } do
				local units = spawn(type)
				for tick = 1, 90 do
					-- What EntityCollisions does before the units move.
					for _, unit in units do
						unit:updateLastPosition()
					end
					units[1].rotation = tick * 3 % 360
					units[1].vel:trns(units[1].rotation, speed)
					for _, unit in units do
						unit:update()
					end
					for i = 2, #units do
						local unit, parent = units[i], units[i - 1]
						local at = `speed {speed}, tick {tick}, segment {i}`
						assert.near(distance(unit, parent), SPACING, 1e-2, `{at}: the space`)
						assert.near(
							Angles.angleDist(Angles.angle(unit.x, unit.y, parent.x, parent.y), unit.rotation),
							0,
							0.1, -- Arc's angle of a vector is an approximation
							`{at}: it faces its parent`
						)
						local lag = Angles.angleDist(unit.rotation, parent.rotation)
						-- How far the head went is known a tick later.
						if speed == 1 and tick > 1 then
							assert.equal(lag, 0, `{at}: the angle`)
						elseif tick > 1 then
							assert.truthy(lag > 0 and lag <= 40, `{at}: the angle, {lag}`)
						end
					end
				end
				for i, unit in units do
					assert.equal(unit.segmentIndex, i - 1)
					assert.equal(unit.headSegment, units[1])
					-- Vec2.isZero holds the length's square to its margin.
					assert.equal(unit:moving(), i > 1 or speed == 1, `{i} moves at speed {speed}`)
				end
			end

			-- A head that turns on the spot takes its segments along where the range between them ends.
			local units = spawn(type)
			-- A unit's first position counts as a move from the corner of the map.
			for _, unit in units do
				unit:updateLastPosition()
			end
			units[1].rotation = 90
			units[1]:update()
			for i, rotation in { 90, 50, 10, 0, 0 } do
				assert.near(units[i].rotation, rotation, 1e-3, `segment {i} after the turn`)
				assert.equal(units[i]:deltaLen(), 0)
				assert.equal(units[i]:moving(), false)
			end
		end)
	end,

	["a segment that dies breaks the chain, and the rest gets a head of its own"] = function()
		withChains(3, function(type)
			local units = spawn(type)
			units[1]:update()
			units[2]:remove()
			for i = 1, 4 do
				if i ~= 2 then
					units[i]:update()
				end
			end
			assert.equal(units[1].childSegment, nil)
			assert.equal(units[3].parentSegment, nil)
			assert.truthy(units[3]:isHead())
			assert.equal(units[3].segmentIndex, 0)
			assert.equal(units[4].segmentIndex, 1)
			assert.equal(units[4].headSegment, units[3])
		end)
	end,

	["a unit joins one chain at a time"] = function()
		withChains(2, function(type)
			local a, b = spawn(type), spawn(type)
			a[1]:addChild(a[1])
			assert.equal(a[1].childSegment, a[2], "not a child of its own")
			a[1]:addChild(b[2])
			assert.equal(a[2].parentSegment, nil, "the child it had is let go")
			assert.equal(b[1].childSegment, nil, "and the parent the new one had")
			assert.equal(#chain(a[1]), 3)
			local dagger = UnitTypes.dagger:create(Team.sharded)
			b[1]:addChild(dagger)
			assert.equal(b[1].childSegment, nil, "a unit without segments joins none")
			a[1]:addChild(dagger)
			assert.equal(a[1].childSegment, b[2], "and Java leaves the child a segment had")
			assert.equal(b[2].parentSegment, nil, "though not that child's parent")
		end)
	end,

	["a chain is saved by its parents' ids"] = function()
		withChains(2, function(type)
			local units = spawn(type)
			for i, unit in units do
				unit:beforeWrite()
				assert.equal(unit.parentId, if i == 1 then -1 else units[i - 1].id)
				unit.parentSegment, unit.childSegment = nil, nil
			end
			for _, unit in units do
				unit:afterReadAll()
			end
			assert.equal(#chain(units[1]), 3)

			units[3].parentId = 999999
			units[3]:afterSync()
			assert.equal(units[3].parentSegment, nil, "a parent that isn't there")
			assert.equal(units[3].parentId, -1)
			assert.equal(units[2].childSegment, units[3], "upstream leaves the parent's child")
		end)
	end,
})
