--!strict
-- scratch stand-in for the world lane's base. never committed.
local B: any = require("../src/core/entities/Building")
local C: any = require("../src/core/entities/comp/BuildingComp")
local Tile: any = require("../src/core/world/Tile")
local World: any = require("../src/core/core/World")
local Block: any = require("../src/core/world/Block")
local Edges: any = require("../src/core/world/Edges")
local Effect: any = require("../src/core/entities/Effect")
local Time: any = require("../src/core/arc/util/Time")
local Num: any = require("../src/core/java/Num")
local Mathf: any = require("../src/core/arc/math/Mathf")
local Geometry: any = require("../src/core/arc/math/geom/Geometry")
local ObjectSet: any = require("../src/core/arc/struct/ObjectSet")
local BlockStatus: any = require("../src/core/world/meta/BlockStatus")
local PowerNode: any = require("../src/core/world/blocks/power/PowerNode")
local PowerGraph: any = require("../src/core/world/blocks/power/PowerGraph")
local HeatBlock: any = require("../src/core/world/blocks/heat/HeatBlock")
local Color: any = require("../src/core/arc/graphics/Color")
local LAccess: any = require("../src/core/logic/LAccess")
local Seq: any = require("../src/core/arc/struct/Seq")
local TeamData: any = require("../src/core/game/Teams")
local QuadTree: any = require("../src/core/arc/math/geom/QuadTree")
local Rect: any = require("../src/core/arc/math/geom/Rect")
local Vars: any = require("../src/core/Vars")
local f32 = Num.f32
local _ = TeamData
Effect.at = function() end

function B.update(e: any)
	e.timeScaleDuration = f32(e.timeScaleDuration - Time.delta)
	if e.timeScaleDuration <= 0 then
		e.timeScale = 1
	end
	e:updateConsumption()
	if e.enabled or not e.block.noUpdateDisabled then
		e:updateTile()
	end
end
function B.updateTile() end
function B.acceptItem(e: any, _s: any, i: any)
	return e.block:consumesItem(i) and e.items:get(i) < e.block.itemCapacity
end
local crafter: any = require("../src/core/world/blocks/production/GenericCrafter")
if rawget(crafter, "buildClass") == nil then
	crafter.buildClass = B
end
B.timer = (require :: any)("../src/core/entities/comp/TimerComp").timer
function B.noSleep() end
function B.efficiencyScale()
	return 1
end
function B.shouldConsume(e: any)
	return e.enabled
end
function B.productionValid()
	return true
end
function B.warmup()
	return 0
end
function B.totalProgress()
	return Time.time
end
function B.consumeTriggerValid()
	return false
end
function B.ambientVolume(e: any)
	return e.efficiency
end
function B.isInsulated(e: any)
	return e.block.insulated
end
function B.config()
	return nil
end
function B.pickedUp() end
function B.dropped() end
function B.deselect() end
function B.onRemoved() end
function B.overwrote() end
function B.hitbox(e: any, r: any)
	r:setCentered(e.x, e.y, e.block.size * 8, e.block.size * 8)
end
function B.dst2(e: any, a: any, b: any)
	local x, y = a, b
	if b == nil then
		if a.worldx then
			x, y = a:worldx(), a:worldy()
			if a.getX then
				x, y = a:getX(), a:getY()
			end
		else
			x, y = a.x, a.y
		end
	end
	return Mathf.dst2(e.x, e.y, x, y)
end
function B.updateEfficiencyMultiplier(e: any)
	local s = e.efficiencyScale and e:efficiencyScale() or 1
	e.efficiency = f32(e.efficiency * s)
	e.optionalEfficiency = f32(e.optionalEfficiency * s)
end
function B.updateConsumption(e: any)
	local block = e.block
	if not block.hasConsumers or e:cheating() then
		e.potentialEfficiency = if e.enabled and e:productionValid() then 1 else 0
		e.optionalEfficiency = if e:shouldConsume() then e.potentialEfficiency else 0
		e.efficiency = e.optionalEfficiency
		e.shouldConsumePower = true
		e:updateEfficiencyMultiplier()
		return
	end
	if not e.enabled then
		e.potentialEfficiency, e.efficiency, e.optionalEfficiency = 0, 0, 0
		e.shouldConsumePower = false
		return
	end
	local update = e:shouldConsume() and e:productionValid()
	local min = 1
	e.efficiency, e.optionalEfficiency = 1, 1
	e.shouldConsumePower = true
	for _, cons in block.nonOptionalConsumers do
		local r = cons:efficiency(e)
		if cons ~= block.consPower and r <= f32(0.0000001) then
			e.shouldConsumePower = false
		end
		min = Num.min(min, r)
	end
	for _, cons in block.optionalConsumers do
		e.optionalEfficiency = Num.min(e.optionalEfficiency, cons:efficiency(e))
	end
	e.efficiency = min
	e.optionalEfficiency = Num.min(e.optionalEfficiency, min)
	e.potentialEfficiency = e.efficiency
	if not update then
		e.efficiency, e.optionalEfficiency = 0, 0
	end
	e:updateEfficiencyMultiplier()
	if update and e.efficiency > 0 then
		for _, cons in block.updateConsumers do
			cons:updateBuilding(e)
		end
	end
end
function B.consume(e: any)
	for _, cons in e.block.consumers do
		cons:trigger(e)
	end
end
function B.status(e: any)
	if not e.enabled then
		return BlockStatus.logicDisable
	end
	if not e:shouldConsume() then
		return BlockStatus.noOutput
	end
	if e.efficiency <= 0 or not e:productionValid() then
		return BlockStatus.noInput
	end
	return if (Vars.state.tick / 30) % 1 < e.efficiency then BlockStatus.active else BlockStatus.noInput
end
function B.applyBoost(e: any, i: number, d: number)
	if not e.block.canOverdrive then
		return
	end
	if i >= f32(e.timeScale - f32(0.001)) then
		e.timeScaleDuration = Num.max(e.timeScaleDuration, d)
	end
	e.timeScale = Num.max(e.timeScale, i)
end
function B.configure(e: any, v: any)
	e.block.lastConfig = v
	e:configured(nil, v)
end
function B.configureAny(e: any, v: any)
	e:configured(nil, v)
end
function B.configured(e: any, _b: any, v: any)
	local key = if type(v) == "number" then Block.INTEGER else Block.POINT2_ARRAY
	local f = e.block.configurations:get(key)
	if f then
		f(e, v)
	end
end
function B.control(e: any, t: any, p1: number)
	if t == LAccess.enabled then
		e.enabled = p1 ~= 0
	end
end
function B.sense(e: any, s: any): number
	local g = e.power and e.power.graph
	local cp = e.block.consPower
	if s == LAccess.color then
		return Color.toDoubleBits(e.team.color.r, e.team.color.g, e.team.color.b, 1)
	end
	if s == LAccess.efficiency then
		return e.efficiency
	end
	if s == LAccess.powerNetStored then
		return g and g:getLastPowerStored() or 0
	end
	if s == LAccess.powerNetCapacity then
		return g and g:getLastCapacity() or 0
	end
	if s == LAccess.powerNetIn then
		return g and f32(g:getLastScaledPowerIn() * 60) or 0
	end
	if s == LAccess.powerNetOut then
		return g and f32(g:getLastScaledPowerOut() * 60) or 0
	end
	if s == LAccess.powerCapacity then
		return cp and cp.capacity or 0
	end
	if s == LAccess.totalPower then
		return if g == nil or cp == nil then 0 else f32(e.power.status * (if cp.buffered then cp.capacity else 1))
	end
	return 0 / 0
end
function B.incrementDump(e: any, n: number)
	if n ~= 0 then
		e.cdump = (e.cdump + 1) % n
	end
end
function B.getLiquidDestination(e: any)
	return e
end
function B.canDumpLiquid()
	return true
end
function B.acceptLiquid(e: any, _s: any, l: any)
	return e.block.hasLiquids and e.block:consumesLiquid(l)
end
function B.handleLiquid(e: any, _s: any, l: any, a: number)
	e.liquids:add(l, a)
end
function B.transferLiquid(e: any, n: any, a: number, l: any)
	local flow = Num.min(f32(n.block.liquidCapacity - n.liquids:get(l)), a)
	if n:acceptLiquid(e, l) then
		n:handleLiquid(e, l, flow)
		e.liquids:remove(l, flow)
	end
end
function B.dumpLiquid(e: any, l: any)
	local dump = e.cdump
	if e.liquids:get(l) <= f32(0.0001) then
		return
	end
	for i = 0, e.proximity.size - 1 do
		e:incrementDump(e.proximity.size)
		local o = e.proximity:get((i + dump) % e.proximity.size)
		if o.block.hasLiquids and o.liquids then
			local of = f32(o.liquids:get(l) / o.block.liquidCapacity)
			local fr = f32(e.liquids:get(l) / e.block.liquidCapacity)
			if of < fr then
				e:transferLiquid(o, f32(f32(f32(fr - of) * e.block.liquidCapacity) / 2), l)
			end
		end
	end
end
function B.nearby(e: any, dx: number, dy: number)
	return Vars.world:build(e.tile.x + dx, e.tile.y + dy)
end
function B.front(e: any)
	local t, d = e.block.size // 2 + 1, Geometry.d4(e.rotation)
	return e:nearby(d.x * t, d.y * t)
end
function B.back(e: any)
	local t, d = e.block.size // 2 + 1, Geometry.d4(e.rotation + 2)
	return e:nearby(d.x * t, d.y * t)
end
function B.relativeTo(e: any, b: any)
	if math.abs(e.x - b.x) > math.abs(e.y - b.y) then
		if e.x <= b.x - 1 then
			return 0
		end
		if e.x >= b.x + 1 then
			return 2
		end
	else
		if e.y <= b.y - 1 then
			return 1
		end
		if e.y >= b.y + 1 then
			return 3
		end
	end
	return -1
end
function B.calculateHeat(e: any, side: any)
	for i = 1, 4 do
		side[i] = 0
	end
	local heat = 0
	for _, b in e.proximity do
		if b.team == e.team and b[HeatBlock] then
			if not b.block.rotate or (e:relativeTo(b) + 2) % 4 == b.rotation then
				local diff = f32(math.min(math.abs(b.x - e.x), math.abs(b.y - e.y)) / 8)
				local c = math.min(
					Num.toInt(e.block.size / 2 + b.block.size / 2 - diff),
					math.min(b.block.size, e.block.size)
				)
				local add = f32(f32(b:heat() / b.block.size) * c)
				local k = e:relativeTo(b) % 4 + 1
				side[k] = f32(side[k] + add)
				heat = f32(heat + add)
			end
		end
	end
	return heat
end
function B.placed(e: any)
	local b = e.block
	if (b.consumesPower or b.outputsPower) and b.hasPower and b.connectedPower then
		PowerNode.getNodeLinks(e.tile, b, e.team, function(o: any)
			if not o.power.links:contains(e:pos()) then
				o:configureAny(e:pos())
			end
		end)
	end
end
function B.afterPickedUp(e: any)
	if e.power then
		e.power.graph = PowerGraph.new()
		e.power.links:clear()
		if e.block.consPower and not e.block.consPower.buffered then
			e.power.status = 0
		end
	end
end
function B.getPowerConnections(e: any, out: any)
	local links = e.power and e.power.links
	out:clear()
	if not e.power then
		return out
	end
	for _, o in e.proximity do
		if
			o.power
			and o.team == e.team
			and not (e.block.consumesPower and o.block.consumesPower and not e.block.outputsPower and not o.block.outputsPower and not e.block.conductivePower and not o.block.conductivePower)
			and e:conductsTo(o)
			and o:conductsTo(e)
			and not links:contains(o:pos())
		then
			out:add(o)
		end
	end
	for i = 0, links.size - 1 do
		local b = Vars.world:build(links:get(i))
		if b and b.power and b.team == e.team then
			out:add(b)
		end
	end
	return out
end
function B.powerGraphRemoved(e: any)
	if not e.power then
		return
	end
	e.power.graph:remove(e)
	for i = 0, e.power.links.size - 1 do
		local b = Vars.world:build(e.power.links:get(i))
		if b and b.power then
			b.power.links:removeValue(e:pos())
		end
	end
	e.power.links:clear()
end
function B.updateProximity(e: any)
	local set: { any }, seen: any = {}, {}
	e.proximity:clear()
	for _, p in Edges.getEdges(e.block.size) do
		local o = Vars.world:build(e.tile.x + p.x, e.tile.y + p.y)
		if o == nil or o.team ~= e.team then
			continue
		end
		o.proximity:addUnique(e)
		if not seen[o] then
			seen[o] = true
			table.insert(set, o)
		end
	end
	for _, o in set do
		e.proximity:add(o)
	end
	e:onProximityAdded()
	e:onProximityUpdate()
	for _, o in set do
		o:onProximityUpdate()
	end
end
function B.onProximityUpdate() end
function B.removeFromProximity(e: any)
	e:onProximityRemoved()
	for _, p in Edges.getEdges(e.block.size) do
		local o = Vars.world:build(e.tile.x + p.x, e.tile.y + p.y)
		if o then
			o.proximity:remove(e, true)
		end
	end
	e.proximity:clear()
end
local function treeAdd(e: any, remove: boolean)
	local data = e.team:data()
	if data.buildingTree == nil then
		data.buildingTree = QuadTree.new(Rect.new(0, 0, Vars.world:unitWidth(), Vars.world:unitHeight()))
	end
	if remove then
		data.buildingTree:remove(e)
	else
		data.buildingTree:insert(e)
	end
end
function B.changeTeam(e: any, next: any)
	if e.team == next then
		return
	end
	treeAdd(e, true)
	e.team = next
	if e.power then
		local old = e.power.graph
		for _, o in e.proximity do
			if o.team ~= e.team and o.power and o.power.graph == old then
				PowerGraph.new():reflow(o)
			end
		end
		local i = 0
		while i < e.power.links.size do
			local o = Vars.world:build(e.power.links:get(i))
			if o and o.team ~= e.team and o.power and o.power.graph == old then
				e.power.links:removeIndex(i)
				o.power.links:removeValue(e:pos())
				PowerGraph.new():reflow(o)
				i -= 1
			end
			i += 1
		end
		PowerGraph.new():reflow(e)
		e:updatePowerGraph()
	end
	treeAdd(e, false)
	e:updateProximity()
end
local init = C.init
B.init = function(e: any, ...)
	if e.initialized and e.block.hasPower then
		e.power.init = false
		PowerGraph.new():add(e)
	end
	return init(e, ...)
end

function World.beginMapLoad(w: any)
	w.generating = true
end
function World.endMapLoad(w: any)
	w.generating = false
end
function Tile.fireChanged(_t: any)
	if not Vars.world.generating then
		Vars.world.tileChanges += 1
	end
end
function Tile.setFloor(t: any, f: any)
	t.floorField = f
	if t.build then
		t.build:onProximityUpdate()
	end
end
function Tile.nearby(t: any, a: any, b: any)
	if b ~= nil then
		return Vars.world:tile(t.x + a, t.y + b)
	end
	return Vars.world:tile(t.x + a.x, t.y + a.y)
end
function Tile.getLinkedTilesAs(t: any, block: any, cons: any)
	local seq = Seq.new()
	local o = -((block.size - 1) // 2)
	for dx = 0, block.size - 1 do
		for dy = 0, block.size - 1 do
			local x = Vars.world:tile(t.x + dx + o, t.y + dy + o)
			if x then
				seq:add(x)
			end
		end
	end
	if type(cons) == "function" then
		for _, x in seq do
			cons(x)
		end
		return nil
	end
	return seq
end
function Block.sumAttribute(b: any, attr: any, x: number, y: number)
	if attr == nil then
		return 0
	end
	return Vars.world:tile(x, y):getLinkedTilesAs(b, Block.tempTiles):sumf(function(o: any)
		return o:floor().attributes:get(attr)
	end)
end
function Tile.remove(t: any)
	t:setBlock(Vars.content:block("air"), t:team(), 0)
end
function Tile.setBlock(t: any, block: any, team: any, rot: number, prov: any)
	local w, air = Vars.world, Vars.content:block("air")
	t.changing = true
	if t.build then
		local b = t.build
		b:onRemoved()
		b:removeFromProximity()
		local o, cx, cy = -((b.block.size - 1) // 2), b:tileX(), b:tileY()
		for dx = 0, b.block.size - 1 do
			for dy = 0, b.block.size - 1 do
				local other = w:tile(cx + dx + o, cy + dy + o)
				if other and other ~= t then
					other.build = nil
					other.blockField = air
					other:fireChanged()
				end
			end
		end
	end
	t.blockField = block
	if t.build then
		local size = t.build.block.size
		treeAdd(t.build, true)
		t.build:remove()
		t.build = nil
		local set: { any }, seen: any = {}, {}
		for _, p in Edges.getEdges(size) do
			local o = w:build(t.x + p.x, t.y + p.y)
			if o and not seen[o] then
				seen[o] = true
				table.insert(set, o)
			end
		end
		for _, o in set do
			o:updateProximity()
		end
	end
	if block:hasBuilding() then
		t.build = (prov or function()
			return block:newBuilding()
		end)():init(t, team, block.update, rot % 4)
		t.build.team = team
	end
	if block.size > 1 then
		local o = -((block.size - 1) // 2)
		for dx = 0, block.size - 1 do
			for dy = 0, block.size - 1 do
				local other = w:tile(t.x + dx + o, t.y + dy + o)
				if other and other ~= t then
					if other.build then
						other:setBlock(air, team, 0)
					else
						other:fireChanged()
					end
					other.build = t.build
					other.blockField = block
				end
			end
		end
	end
	if t.build then
		treeAdd(t.build, false)
		t.build:updateProximity()
	end
	t:fireChanged()
	t.changing = false
end
return nil
