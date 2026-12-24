--!strict
-- Rodustry: original file (GPL-3.0).
-- What the soak's players do, by a seed: they fly about their core, build next to what there is, set what they build, take it
-- apart, mine, shoot, carry items, command units, become units, copy a piece of the base as a schematic, vote and write. They know
-- what their client knows, and do it as upstream's client does, by Call and their unit's plans.
local Build = require("../../src/core/world/Build") :: any
local Block = require("../../src/core/world/Block") :: any
local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
local Call = require("../../src/core/gen/Call") :: any
local EntityProcess = require("../../src/core/entities/EntityProcess") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Item = require("../../src/core/type/Item") :: any
local Liquid = require("../../src/core/type/Liquid") :: any
local LogicBlock = require("../../src/core/world/blocks/logic/LogicBlock") :: any
local Point2 = require("../../src/core/arc/math/geom/Point2") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Schematics = require("../../src/core/game/Schematics") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local UnitCommand = require("../../src/core/ai/UnitCommand") :: any
local UnitType = require("../../src/core/type/UnitType") :: any
local Units = require("../../src/core/entities/Units") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any

local acts = {}

-- What a base is mostly made of. Half of what is built is one of these, the other half anything there is.
local COMMON = {
	"conveyor",
	"conveyor",
	"conveyor",
	"titanium-conveyor",
	"junction",
	"router",
	"bridge-conveyor",
	"sorter",
	"overflow-gate",
	"mechanical-drill",
	"mechanical-drill",
	"pneumatic-drill",
	"duo",
	"hail",
	"lancer",
	"mender",
	"copper-wall-large",
	"titanium-wall",
	"graphite-press",
	"silicon-smelter",
	"kiln",
	"power-node",
	"power-node",
	"combustion-generator",
	"solar-panel",
	"battery",
	"diode",
	"unloader",
	"container",
	"mechanical-pump",
	"conduit",
	"liquid-router",
	"bridge-conduit",
	"ground-factory",
	"air-factory",
	"additive-reconstructor",
	"door",
	"switch",
	"micro-processor",
	"message",
	"memory-cell",
	"payload-conveyor",
	"mass-driver",
	"force-projector",
	"overdrive-projector",
	"shock-mine",
}

local CODES = {
	'set n 0\nop add n n 1\nprint "wave"\nprint n\nprintflush message1\njump 1 always 0 0',
	"ubind @poly\nucontrol move 100 100 0 0 0\nsensor h @unit @health\ncontrol enabled switch1 h 0 0 0",
	"radar enemy any any distance duo1 1 t\ncontrol shootp duo1 t true 0 0",
	"write 1 cell1 0\nread r cell1 0\nop add r r 1\nwrite r cell1 1\nend",
}

local WORDS = { "iron", "west", "help", "core", "wave", "more", "duo", "here", "north" }

export type Player = { act: (ticks: number) -> (), done: { [string]: number }, busy: boolean }

-- busy: whether they do things. When they don't, they stay where they are and let everything go on.
function acts.new(seed: number): Player
	local rand = Rand.new(seed)
	local self: any = { busy = true, done = {} }
	local goalX, goalY, shooting, till = 0, 0, 0, 0
	local common: { any }? = nil
	local content: any = nil

	local function part(most: number): number
		return rand:randomInt(most - 1)
	end
	local function one(list: any): any
		if type(list) == "table" and list.size ~= nil then
			return if list.size == 0 then nil else list:get(part(list.size))
		end
		return if #list == 0 then nil else list[1 + part(#list)]
	end

	local function core(): any
		return Vars.player.team:core()
	end
	local function myBuildings(): any
		return Vars.player.team:data().buildings
	end
	local function near(): any
		local all = myBuildings()
		return if all == nil then nil else one(all)
	end

	local function blocks(): { any }
		if common == nil or content ~= Vars.content then
			content = Vars.content
			local found: { any } = {}
			for i, name in COMMON do
				found[i] = Vars.content:block(name)
			end
			common = found
		end
		return common :: any
	end
	local function block(): any
		local picked = if part(2) == 0 then one(blocks()) else one(Vars.content:blocks())
		if picked == nil or not picked:isPlaceable() or not picked:isVisible() then
			return nil
		end
		return picked
	end

	local function config(of: any): any
		if part(4) ~= 0 then
			return nil
		end
		if of.configurations:containsKey(Item) then
			return one(Vars.content:items())
		end
		return nil
	end

	local function plan(x: number, y: number, rotation: number, of: any): boolean
		if not Build.validPlace(of, Vars.player.team, x, y, rotation) then
			return false
		end
		Vars.player.unit:addBuild(BuildPlan.new(x, y, rotation, of, config(of)))
		return true
	end

	-- A thing next to another one, or over it.
	local function place(): boolean
		local at, of = near(), block()
		if at == nil or of == nil or not Vars.player:isBuilder() or Vars.player.unit.plans.size > 30 then
			return false
		end
		local reach = (at.block.size + of.size) // 2 + 1
		for _ = 1, 6 do
			local x = at.tile.x + part(2 * reach + 1) - reach
			local y = at.tile.y + part(2 * reach + 1) - reach
			if plan(x, y, part(4), of) then
				return true
			end
		end
		return false
	end

	-- A row of conveyors or conduits, that turns toward the core.
	local function line(): boolean
		local at, home = near(), core()
		if at == nil or home == nil or not Vars.player:isBuilder() or Vars.player.unit.plans.size > 60 then
			return false
		end
		local of = Vars.content:block(if part(4) == 0 then "conduit" else "conveyor")
		local x, y = at.tile.x, at.tile.y
		for _ = 1, 4 + part(16) do
			local dx, dy = home.tile.x - x, home.tile.y - y
			local rotation = if math.abs(dx) > math.abs(dy)
				then (if dx > 0 then 0 else 2)
				else (if dy > 0 then 1 else 3)
			x += if rotation == 0 then 1 elseif rotation == 2 then -1 else 0
			y += if rotation == 1 then 1 elseif rotation == 3 then -1 else 0
			plan(x, y, rotation, of)
		end
		return true
	end

	-- A drill on ore, near the core.
	local function drill(): boolean
		local home = core()
		if home == nil or not Vars.player:isBuilder() then
			return false
		end
		local of = Vars.content:block(if part(3) == 0 then "pneumatic-drill" else "mechanical-drill")
		for _ = 1, 40 do
			local x, y = home.tile.x + part(61) - 30, home.tile.y + part(61) - 30
			local tile = Vars.world:tile(x, y)
			if tile ~= nil and tile:drop() ~= nil and plan(x, y, 0, of) then
				return true
			end
		end
		return false
	end

	local function breaks(): boolean
		local at = near()
		if at == nil or not Vars.player:isBuilder() or at == core() then
			return false
		end
		for _ = 0, part(5) do
			if Build.validBreak(Vars.player.team, at.tile.x, at.tile.y) then
				Vars.player.unit:addBuild(BuildPlan.new(at.tile.x, at.tile.y))
			end
			at = one(at.proximity)
			if at == nil or at == core() then
				break
			end
		end
		return true
	end

	-- What a screen of the building's would set it to.
	local function value(build: any): (boolean, any)
		local of = build.block
		local configs = of.configurations
		if part(8) == 0 then
			return true, nil
		elseif LogicBlock.instanceOf(of) then
			return true, LogicBlock.compress(one(CODES), if part(2) == 0 then Seq.new() else build.links)
		elseif configs:containsKey(Item) then
			return true, one(Vars.content:items())
		elseif configs:containsKey(Liquid) then
			return true, one(Vars.content:liquids())
		elseif configs:containsKey(Block.POINT2_ARRAY) or configs:containsKey(Point2) then
			-- What it leads to, one of those near it.
			local to: any = nil
			Vars.indexer:eachBlock(
				Vars.player.team,
				build.x,
				build.y,
				of.range and of.range * 8 or 80,
				function(other: any): boolean
					return other ~= build and (other.block == of or other.power ~= nil)
				end,
				function(other: any)
					if to == nil or part(3) == 0 then
						to = other
					end
				end
			)
			return to ~= nil, if to ~= nil then to:pos() else nil
		elseif configs:containsKey(UnitType) then
			return true, if of.plans ~= nil and of.plans.size > 0 then of.plans:get(part(of.plans.size)).unit else nil
		elseif configs:containsKey(Block.BOOLEAN) then
			return true, part(2) == 0
		elseif configs:containsKey(Block.STRING) then
			return true, `{one(WORDS)} {part(100)}`
		elseif configs:containsKey(Block) then
			return true, one(blocks())
		elseif configs:containsKey(UnitCommand) then
			return true, UnitCommand.moveCommand
		elseif configs:containsKey(Block.INTEGER) then
			return true, part(16)
		end
		return false, nil
	end

	local function configure(): boolean
		for _ = 1, 8 do
			local at = near()
			if at ~= nil and at.block.configurable and Units.canInteract(Vars.player, at) then
				local ok, set = value(at)
				if ok then
					at:configure(set)
					return true
				end
			end
		end
		return false
	end

	local function schematic(): boolean
		local at = near()
		if at == nil or Vars.schematics == nil or not Vars.player:isBuilder() or Vars.player.unit.plans.size > 40 then
			return false
		end
		local x, y = at.tile.x, at.tile.y
		local made = Vars.schematics:create(x - 3, y - 3, x + 3, y + 3)
		if made.tiles.size == 0 then
			return false
		end
		-- As a player shares one: written, and read by another.
		local read = Schematics.readBase64(Vars.schematics:writeBase64(made))
		local toX, toY = x + part(31) - 15, y + part(31) - 15
		for _, planned in Vars.schematics:toPlans(read, toX, toY) do
			if Build.validPlace(planned.block, Vars.player.team, planned.x, planned.y, planned.rotation) then
				Vars.player.unit:addBuild(planned)
			end
		end
		return true
	end

	local function mine(): boolean
		local unit = Vars.player.unit
		if not EntityProcess.is(unit, "MinerComp") or unit.type.mineTier < 0 then
			return false
		end
		if part(4) == 0 then
			unit.mineTile = nil
			return true
		end
		for _ = 1, 30 do
			local tile = Vars.world:tileWorld(unit.x + part(140) - 70, unit.y + part(140) - 70)
			if tile ~= nil and unit:validMine(tile) then
				unit.mineTile = tile
				return true
			end
		end
		return false
	end

	local function mates(): { number }
		local ids = {}
		for _, unit in Groups.unit do
			if unit.team == Vars.player.team and not unit:isPlayer() and unit:isCommandable() and part(2) == 0 then
				table.insert(ids, unit.id)
			end
		end
		return ids
	end

	local function command(): boolean
		if part(4) == 0 then
			-- Where the units of a factory go, and what they do.
			local at = near()
			if at ~= nil and at:isCommandable() and at.team == Vars.player.team then
				Call.commandBuilding(
					Vars.player,
					{ at:pos() },
					Vec2.new(at.x + part(400) - 200, at.y + part(400) - 200)
				)
				return true
			end
		end
		local ids = mates()
		if #ids == 0 then
			return false
		end
		local how = part(5)
		if how == 0 then
			local first = Groups.unit:getByID(ids[1])
			Call.setUnitCommand(Vars.player, ids, one(first.type.commands))
		elseif how == 1 then
			local first = Groups.unit:getByID(ids[1])
			local stances = Seq.new()
			first.type:getUnitStances(first, stances)
			local stance = one(stances)
			if stance == nil then
				return false
			end
			Call.setUnitStance(Vars.player, ids, stance, part(2) == 0)
		else
			local enemy = Units.closestTarget(Vars.player.team, Vars.player.x, Vars.player.y, 2000)
			local x, y = Vars.player.x + part(800) - 400, Vars.player.y + part(800) - 400
			if enemy ~= nil and how == 2 then
				local isUnit = EntityProcess.is(enemy, "UnitComp")
				Call.commandUnits(
					Vars.player,
					ids,
					if isUnit then nil else enemy,
					if isUnit then enemy else nil,
					nil,
					part(3) == 0,
					true
				)
			else
				Call.commandUnits(Vars.player, ids, nil, nil, Vec2.new(x, y), part(3) == 0, true)
			end
		end
		return true
	end

	local function become(): boolean
		if part(3) == 0 then
			Call.unitClear(Vars.player)
			return true
		end
		local id = one(mates())
		local unit = if id ~= nil then Groups.unit:getByID(id) else nil
		if unit ~= nil and unit:playerControllable() then
			Call.unitControl(Vars.player, unit)
			return true
		end
		local at = near()
		if at ~= nil and at:canControlSelect(Vars.player.unit) then
			Call.buildingControlSelect(Vars.player, at)
			return true
		end
		return false
	end

	local function carry(): boolean
		local unit = Vars.player.unit
		if unit.stack.amount > 0 then
			local to = if part(3) == 0 then core() else near()
			if part(6) == 0 then
				Call.dropItem(part(360))
			elseif
				to ~= nil
				and to:acceptStack(unit:item(), unit.stack.amount, unit) > 0
				and to:interactable(unit.team)
			then
				goalX, goalY = to.x, to.y
				if Vars.player:within(to, Vars.itemTransferRange) then
					Call.transferInventory(Vars.player, to)
				end
			end
			return true
		end
		local from = if part(3) == 0 then near() else core()
		if from == nil or from.items == nil or not from.block.unloadable then
			return false
		end
		local item = if part(2) == 0 then from.items:first() else one(Vars.content:items())
		if item == nil or from.items:get(item) == 0 then
			return false
		end
		if not Vars.player:within(from, Vars.itemTransferRange) then
			goalX, goalY = from.x, from.y
			return true
		end
		Call.requestItem(Vars.player, from, item, 1 + part(30))
		return true
	end

	local function payload(): boolean
		local unit = Vars.player.unit
		if not EntityProcess.is(unit, "PayloadComp") then
			return false
		end
		if unit:hasPayload() and part(2) == 0 then
			Call.requestDropPayload(Vars.player, unit.x, unit.y)
			return true
		end
		local mate = Groups.unit:getByID(one(mates()) or -1)
		if part(2) == 0 and mate ~= nil and unit:canPickup(mate) then
			goalX, goalY = mate.x, mate.y
			Call.requestUnitPayload(Vars.player, mate)
			return true
		end
		local at = near()
		if at ~= nil and unit:canPickup(at) then
			goalX, goalY = at.x, at.y
			if unit:within(at, 60) then
				Call.requestBuildPayload(Vars.player, at)
			end
			return true
		end
		return false
	end

	local function rotate(): boolean
		local at = near()
		if at == nil or not at.block.rotate or not at.block.quickRotate then
			return false
		end
		Call.rotateBlock(Vars.player, at, part(2) == 0)
		return true
	end

	local function tap(): boolean
		local at = near()
		if at == nil then
			return false
		end
		Call.tileTap(Vars.player, at.tile)
		return true
	end

	local function someone(): string
		local names = {}
		for _, player in Groups.player do
			table.insert(names, player.name)
		end
		return if part(4) == 0 then "nobody" else tostring(one(names))
	end

	local function write(): boolean
		local lines = {
			"/help",
			"/sync",
			"/vote y",
			"/vote n",
			"/votekick",
			`/votekick {someone()} dull`,
			`{one(WORDS)}`,
			"/break",
			"/break y",
			"/break n",
		}
		Call.sendChatMessage(one(lines))
		return true
	end

	local function ping(): boolean
		Call.pingLocation(Vars.player, Vars.player.x, Vars.player.y, if part(2) == 0 then one(WORDS) else nil)
		return true
	end

	local function wave(): boolean
		if not Vars.player.admin or part(6) ~= 0 then
			return false
		end
		local Packets = require("../../src/core/net/Packets") :: any
		Call.adminRequest(Vars.player, Packets.AdminAction.wave, nil)
		return true
	end

	-- By name, with how often each is done.
	local WHAT: { { any } } = {
		{ "build", 14, place },
		{ "line", 5, line },
		{ "drill", 4, drill },
		{ "break", 4, breaks },
		{ "configure", 8, configure },
		{ "schematic", 1, schematic },
		{ "mine", 3, mine },
		{ "command", 3, command },
		{ "become", 1, become },
		{ "carry", 6, carry },
		{ "payload", 2, payload },
		{ "rotate", 3, rotate },
		{ "tap", 2, tap },
		{ "write", 1, write },
		{ "ping", 1, ping },
		{ "wave", 1, wave },
	}
	local total = 0
	for _, what in WHAT do
		total += what[2]
	end

	local function fly(ticks: number)
		local player, home = Vars.player, core()
		local unit = player.unit
		till -= ticks
		if till <= 0 then
			till = 60 + part(400)
			local at = if part(3) == 0 then near() else home
			if at ~= nil then
				goalX, goalY = at.x + part(240) - 120, at.y + part(240) - 120
			end
			shooting = part(3)
		end
		local move = Vec2.new(goalX - unit.x, goalY - unit.y)
		if self.busy and move:len() > 10 then
			unit:movePref(move:nor():scl(unit:speed()))
		else
			unit:movePref(Vec2.new(0, 0))
		end
		local aimX, aimY = goalX, goalY
		local enemy = Units.closestTarget(player.team, unit.x, unit.y, 300)
		if enemy ~= nil then
			aimX, aimY = enemy.x, enemy.y
		end
		player.shooting = self.busy and (enemy ~= nil or shooting == 0)
		player.boosting = shooting == 1
		unit:lookAt(unit:prefRotation())
		unit:aim(aimX, aimY, true)
		unit:controlWeapons(true, player.shooting)
		player.mouseX, player.mouseY = aimX, aimY
		unit.updateBuilding = true
	end

	function self.act(ticks: number)
		local player = Vars.player
		if player:dead() or player.team:core() == nil then
			return
		end
		fly(ticks)
		if not self.busy then
			return
		end
		-- Some three a second.
		if part(20) >= ticks then
			return
		end
		local at = part(total)
		for _, what in WHAT do
			at -= what[2]
			if at < 0 then
				if what[3]() then
					self.done[what[1]] = (self.done[what[1]] or 0) + 1
				end
				return
			end
		end
	end

	-- Nothing more of theirs is on its way: no plans, no mining.
	function self.rest()
		self.busy = false
		local unit = Vars.player.unit
		if unit ~= nil then
			if EntityProcess.is(unit, "BuilderComp") then
				unit.plans:clear()
			end
			if EntityProcess.is(unit, "MinerComp") then
				unit.mineTile = nil
			end
		end
	end
	return self
end

return acts
