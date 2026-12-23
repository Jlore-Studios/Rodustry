--!strict
-- Rodustry: original file (GPL-3.0).
-- The instructions on a live world against upstream's own answers (tools/extract/VectorsSystems.java, logicworld.json):
-- programs that find and command units, move items and payloads, plan buildings, damage, spawn, shoot, start waves and
-- draw markers, each with every unit, building, bullet and marker it left, and the random numbers it drew.
local assert = require("../../assert")
local Call = require("../../../src/core/gen/Call")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local fs = require("@lune/fs")
local GameState = require("../../../src/core/core/GameState")
local GlobalVars: any = require("../../../src/core/logic/GlobalVars")
local Groups: any = require("../../../src/core/gen/Groups")
local json = require("../../../tools/json")
local LAssembler = require("../../../src/core/logic/LAssembler")
local LExecutor = require("../../../src/core/logic/LExecutor")
local LogicAI: any = require("../../../src/core/ai/types/LogicAI")
local LogicFx: any = require("../../../src/core/logic/LogicFx")
local LVar = require("../../../src/core/logic/LVar")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Rand = require("../../../src/core/arc/math/Rand")
local Seq = require("../../../src/core/arc/struct/Seq")
local SpawnGroup: any = require("../../../src/core/game/SpawnGroup")
local StatusEffects: any = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local Turret: any = require("../../../src/core/world/blocks/defense/turrets/Turret")
local Vars: any = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/logicworld.json"))

local scratch = buffer.create(8)

local function bits(x: number): string
	if x ~= x then
		return "7ff8000000000000"
	end
	buffer.writef64(scratch, 0, x)
	return string.format("%08x%08x", buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

local function f(x: number): string
	if x ~= x then
		return "nan"
	end
	buffer.writef32(scratch, 0, x)
	return string.format("%08x", buffer.readu32(scratch, 0))
end

-- An instruction that never runs, so that the variables it names stay.
local NAMES = "\nquery rect building core box proc near found u"

local built: any = nil

local function withContent()
	Vars.init()
	Vars.headless = true
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	end
	Vars.content = built
	Vars.logicVars:init()
	Vars.logicVars:update()
	GlobalVars.rand:setSeed(7)
	Vars.initWorld()
end

-- Teams.updateTeamStats, or, until the game lane's port of it lands, the part of it that a world without units needs.
local function updateTeamStats()
	local teams = Vars.state.teams
	local ok, err = pcall(teams.updateTeamStats, teams)
	if ok then
		return
	elseif string.find(tostring(err), "not yet ported", 1, true) == nil or not Groups.unit:isEmpty() then
		error(err, 0)
	end
	teams.present:clear()
	for _, team in Team.all do
		local data = teams:get(team)
		if data.buildings.size > 0 then
			teams.present:add(data)
		end
	end
end

-- A marker's fields as Java's have them, by name: the numbers that Java has as ints and bytes among them.
local MARKER_INTS =
	{ flags = true, light = true, lineAlign = true, minimap = true, sides = true, textAlign = true, world = true }

local function markerText(marker: any, want: string): string
	-- The fields that Java's line names: what the port keeps beside them isn't Java's.
	local out = { string.match(want, "^marker %S+ (%S+)") :: string }
	for name in string.gmatch(want, " (%w+)=") do
		local v = marker[name]
		if v == nil then
			v = marker[name .. "Field"]
		end
		local text = if type(v) == "number"
			then if MARKER_INTS[name] then tostring(v) else f(v)
			elseif type(v) == "string" then "'" .. v
			elseif type(v) == "table" and v.r ~= nil then v:toString()
			elseif type(v) == "table" and v.x ~= nil then `{f(v.x)},{f(v.y)}`
			else tostring(v)
		table.insert(out, `{name}={text}`)
	end
	return table.concat(out, " ")
end

local function runSite(site: any)
	withContent()
	local exec: any = LExecutor.new()
	exec.team = Team.sharded
	exec.privileged = true
	local state = GameState.new()
	Vars.state = state
	state.rules.enemyCoreBuildRadius = 80
	Groups.clear()
	Time.clear()
	-- The clock runs on from world to world. In its first 90 ticks no unit could move an item.
	for _ = 1, 200 do
		Time.update()
	end
	local world = Vars.world
	world:loadGenerator(40, 40, function(tiles: any)
		for x = 0, 39 do
			for y = 0, 39 do
				local overlay = if x == 35 and y == 6
					then "spawn"
					elseif x // 4 == 3 and y // 4 == 3 then "ore-copper"
					elseif x // 4 == 4 and y // 4 == 3 then "ore-lead"
					else "air"
				tiles:set(
					x,
					y,
					Tile.new(
						x,
						y,
						built:block(if x > 30 then "sand-floor" else "stone"),
						built:block(overlay),
						built:block("air")
					)
				)
			end
		end
	end)
	local ids: { [any]: number } = {}
	local count = 0
	local function id(o: any): number
		local found = ids[o]
		if found == nil then
			found = count
			ids[o] = found
			count += 1
		end
		return found
	end

	local function thing(o: any): string
		if type(o) == "string" then
			return "'" .. o
		elseif LVar.isBuilding(o) then
			return `{o.block.name}@{o:tileX()},{o:tileY()}`
		elseif EntityProcess.is(o, "UnitComp") then
			return `{o.type.name}#{id(o)}`
		elseif EntityProcess.is(o, "BulletComp") then
			return `bullet#{id(o)}`
		elseif Tile.instanceOf(o) then
			return `tile@{o.x},{o.y}`
		elseif Seq.instanceOf(o) then
			return `list of {o.size}`
		end
		return LExecutor.PrintI.toString(o)
	end

	local function shown(v: any): string
		return if v.isobj then "=" .. thing(v.objval) else bits(v.numval)
	end

	local function planText(p: any): string
		return `{if p.breaking then "break" else "build"}:{p.x},{p.y},{p.rotation},{if p.block == nil
			then "null"
			else p.block.name},{if p.config == nil then "null" else thing(p.config)},{f(p.progress)},{p.initialized},{p.stuck}`
	end

	-- Java's class of a controller, by its module's methods.
	local function controllerName(controller: any): string
		for _, name in { "CommandAI", "GroundAI", "FlyingAI", "MissileAI" } do
			if (require :: any)("../../../src/core/ai/types/" .. name).instanceOf(controller) then
				return name
			end
		end
		return "?"
	end

	-- The effects that this step's effect instructions made: a headless game makes none, so these have their own.
	local effects: { string } = {}

	-- VectorsSystems.java's lines(). Java's markers of this step are read for the names of their fields.
	local markerWants: { [string]: string } = {}
	local function lines(): { string }
		local out: { string } = {}
		for _, u in Groups.unit do
			thing(u)
		end
		for _, u in Groups.unit do
			local t = {
				`{thing(u)} team={u.team.id} x={f(u.x)} y={f(u.y)} rotation={f(u.rotation)} health={f(u.health)}`,
				` shield={f(u.shield)} flag={bits(u.flag)} stack={u.stack.item.name}:{u.stack.amount}`,
				` mine={if u.mineTile == nil then "null" else `{u.mineTile.x},{u.mineTile.y}`} boss={u:isBoss()}`,
				` building={u.updateBuilding}`,
			}
			for _, plan in u.plans do
				table.insert(t, " plan=" .. planText(plan))
			end
			if EntityProcess.is(u, "PayloadComp") then
				for _, load in u.payloads do
					table.insert(t, " carries=" .. load:content().name)
				end
			end
			local ai = u.controller
			if LogicAI.instanceOf(ai) then
				table.insert(
					t,
					` logic control={ai.control.name} move={f(ai.moveX)},{f(ai.moveY)},{f(ai.moveRad)} timer={f(
						ai.controlTimer
					)} aim={ai.aimControl.name} {f(ai.posTarget:getX())},{f(ai.posTarget:getY())} main={thing(
						ai.mainTarget
					)}`
				)
				table.insert(t, ` boost={ai.boost} shoot={ai.shoot} by={thing(ai.controller)} own={planText(ai.plan)}`)
			else
				table.insert(t, " " .. controllerName(ai))
			end
			table.insert(out, table.concat(t))
		end
		for _, b in Groups.build do
			local t = { `{thing(b)} team={b.team.id} rotation={b.rotation} health={f(b.health)} enabled={b.enabled}` }
			if b.items ~= nil then
				b.items:each(function(item: any, amount: number)
					table.insert(t, ` {item.name}:{amount}`)
				end)
			end
			if b.liquids ~= nil then
				b.liquids:each(function(liquid: any, amount: number)
					table.insert(t, ` {liquid.name}:{f(amount)}`)
				end)
			end
			if b:getPayload() ~= nil then
				table.insert(t, " holds=" .. b:getPayload():content().name)
			end
			if Turret.instanceOf(b.block) then
				table.insert(
					t,
					` shoots={b.logicShooting} at={f(b.targetPos.x)},{f(b.targetPos.y)} control={f(b.logicControlTime)}`
				)
			end
			table.insert(out, table.concat(t))
		end
		for _, b in Groups.bullet do
			table.insert(
				out,
				`{thing(b)} team={b.team.id} x={f(b.x)} y={f(b.y)} rotation={f(b:rotation())} speed={f(b.vel:len())} damage={f(
					b.damage
				)} lifetime={f(b.lifetime)} aim={f(b.aimX)},{f(b.aimY)} owner={thing(b.owner)}`
			)
		end
		local markers = Vars.state.markers
		for i = -2, 39 do
			if markers:has(i) then
				local at = `marker {i} `
				local want = markerWants[at]
				table.insert(out, at .. (if want == nil then "" else markerText(markers:get(i), want)))
			end
		end
		local places = 0
		for _ in markers do
			places += 1
		end
		table.insert(out, `markers={markers:size()} shown={places}`)
		if exec.unit ~= nil then
			for _, v in exec.vars do
				table.insert(out, v.name .. (if v.constant then ":" else "=") .. shown(v))
			end
			table.insert(out, "unit " .. shown(exec.unit))
			if exec.textBuffer:length() > 0 then
				table.insert(out, "text " .. exec.textBuffer:toString())
			end
		end
		table.move(effects, 1, #effects, #out + 1, out)
		table.insert(out, `wave={Vars.state.wave} countdown={f(Vars.state.wavetime)}`)
		table.insert(out, string.format("random=%08x%08x", Mathf.rand:getState(0)))
		return out
	end

	local function again()
		Mathf.rand:setSeed(11)
		exec.counter.numval = 0
		for _ = 1, #exec.instructions - 1 do
			exec:runOnce()
		end
	end

	-- Those that its steps make, for the calls that take one.
	local made: { any } = {}

	-- An argument by its text: a building, a unit by its number, an item or liquid by name, or nothing.
	local function arg(text: string): any
		if text == "null" then
			return nil
		end
		local x, y = string.match(text, "^b(%d+),(%d+)$")
		if x ~= nil then
			return world:build(tonumber(x), tonumber(y))
		end
		local unit = string.match(text, "^u(%d)$")
		if unit ~= nil then
			return made[(tonumber(unit) :: number) + 1]
		end
		return built:item(text) or built:liquid(text)
	end

	local function places(text: string): { number }
		local out: { number } = {}
		for x, y in string.gmatch(text, "(%d+),(%d+)") do
			table.insert(out, Point2.pack(tonumber(x) :: number, tonumber(y) :: number))
		end
		return out
	end

	local function stacks(kind: string, text: string): { any }
		local out: { any } = {}
		for name, amount in string.gmatch(text, "(%a+)=([%d%.]+)") do
			table.insert(out, { [kind] = arg(name), amount = tonumber(amount) })
		end
		return out
	end

	-- How each of InputHandler's methods reads the text of its arguments.
	local function number(text: string): any
		return tonumber(text)
	end
	local function world8(text: string): any
		return (tonumber(text) :: number) * 8
	end
	local function bool(text: string): any
		return text == "true"
	end
	local function items(text: string): any
		return stacks("item", text)
	end
	local function liquids(text: string): any
		return stacks("liquid", text)
	end
	local CALLS: { [string]: { (text: string) -> any } } = {
		setItem = { arg, arg, number },
		setItems = { arg, items },
		setTileItems = { arg, number, places :: any },
		clearItems = { arg },
		setLiquid = { arg, arg, number },
		setLiquids = { arg, liquids },
		setTileLiquids = { arg, number, places :: any },
		clearLiquids = { arg },
		takeItems = { arg, arg, number, arg },
		pickedUnitPayload = { arg, arg },
		pickedBuildPayload = { arg, arg, bool },
		payloadDropped = { arg, world8, world8 },
		unitEnteredPayload = { arg, arg },
		unitBuildingControlSelect = { arg, arg },
	}

	local actions: { [string]: (step: any) -> () } = {
		place = function(step)
			Mathf.rand:setSeed(5)
			world:tile(step.x, step.y):setBlock(built:block(step.block), Team.all[step.team + 1], step.rotation)
		end,
		items = function(step)
			world:build(step.x, step.y).items:set(built:item(step.item), step.amount)
		end,
		health = function(step)
			local build = world:build(step.x, step.y)
			build.health = step.health
			Vars.indexer:notifyHealthChanged(build)
		end,
		unit = function(step)
			Mathf.rand:setSeed(9)
			table.insert(made, built:unit(step.type):spawn(Team.all[step.team + 1], step.x * 8, step.y * 8, 90))
		end,
		run = function(step)
			local bound = if exec.unit == nil then nil else exec.unit.objval
			local old = exec.vars
			exec:load(LAssembler.assemble(step.code .. NAMES, exec.privileged))
			exec.unit:setconst(bound)
			exec.thisv:setconst(world:build(8, 10))
			for _, v in exec.vars do
				for _, was in old do
					if not v.constant and was.name == v.name then
						v:set(was)
					end
				end
			end
			for _, instruction in exec.instructions do
				local entry = instruction.type
				if type(entry) == "table" and entry.effect ~= nil then
					local own = LogicFx.EffectEntry.new({
						at = function(_: any, x: number, y: number, rotation: number, color: any, data: any)
							table.insert(
								effects,
								`effect {f(x)},{f(y)} {f(rotation)} {color:toString()} {if data == nil
									then "null"
									else thing(data)}`
							)
						end,
					})
					own.rotateField = entry.rotateField
					instruction.type = own
				end
			end
			again()
		end,
		again = again,
		call = function(step)
			Mathf.rand:setSeed(13)
			local a = step.args
			if step.name == "transferItemToUnit" then
				Call.transferItemToUnit(arg(a[1]), 80, 90, arg(a[2]))
			elseif step.name == "transferItemTo" then
				Call.transferItemTo(arg(a[1]), arg(a[2]), tonumber(a[3]), 80, 90, arg(a[4]))
			else
				local values = {}
				for i, read in CALLS[step.name] do
					values[i] = read(a[i])
				end
				Call[step.name](table.unpack(values, 1, #a))
			end
		end,
		tick = function(step)
			for _ = 1, step.count_ do
				Time.update()
			end
			for _, u in Groups.unit do
				if LogicAI.instanceOf(u.controller) then
					u.controller.radars:clear()
					-- As if it had built some of it: a new plan starts again.
					u.controller.plan.progress = 0.25
					u.controller.plan.stuck = true
				end
			end
		end,
		privileged = function(step)
			exec.privileged = step.on
		end,
		rule = function(step)
			Vars.state.rules[step.name] = step.value
		end,
		group = function(step)
			local group = SpawnGroup.new(built:unit(step.type))
			group.unitAmount = step.amount
			group.max = step.amount
			group.unitScaling = SpawnGroup.never
			group.spawn = step.spawn
			group.begin = step.begin
			group.shields = 20
			group.effect = StatusEffects.boss
			if step.team >= 0 then
				group.team = Team.all[step.team + 1]
			end
			Vars.state.rules.spawns:add(group)
		end,
		noWaves = function()
			Vars.state.rules.spawns = Seq.new()
		end,
	}

	local last: { [string]: boolean } = {}
	for i, step in site.steps do
		local at = `{site.name}, step {i} ({step.code or step["do"]})`
		local ok, err = pcall(actions[step["do"]], step)
		if not ok then
			error(`{at}: {err}`, 0)
		end
		updateTeamStats()
		for _, line in step.new do
			local key = string.match(line, "^marker %S+ ")
			if key ~= nil then
				markerWants[key] = line
			end
		end
		local now = lines()
		local added: { string }, seen: { [string]: boolean } = {}, {}
		for _, line in now do
			seen[line] = true
			if not last[line] then
				table.insert(added, line)
			end
		end
		assert.equal(table.concat(added, "\n"), table.concat(step.new, "\n"), at)
		assert.equal(#now, step.count, at .. ": lines")
		last = seen
		table.clear(effects)
	end
end

-- What other lanes haven't landed yet. A world that needs one of these stops there, by its own error, and is compared up
-- to that step; once they land the errors are gone, and so is the wait. Any other error fails.
local WAITS = {
	"Block: not yet ported (ItemTurretBuild)",
	"UnitType: not yet ported (units (M9))",
	"BulletType: not yet ported (entities (M9))",
	"ContinuousBulletType: not yet ported (entities (M9))",
}

local function waits(err: string): boolean
	for _, wait in WAITS do
		if string.sub(err, -#wait) == wait then
			return true
		end
	end
	return false
end

local cases: { [string]: () -> () } = {}
for _, site in vectors.sites do
	cases[site.name] = function()
		local vars, delta, rand = table.clone(Vars), Time.delta, Mathf.rand
		Mathf.rand = Rand.new(1)
		Time.setDeltaProvider(function()
			return 1
		end)
		local ok, err = pcall(runSite, site)
		Groups.clear()
		Events.fire(EventType.ResetEvent.new())
		for key in table.clone(Vars) do
			Vars[key] = vars[key]
		end
		for key, was in vars do
			Vars[key] = was
		end
		Mathf.rand = rand
		Time.clear()
		Time.delta = delta
		if not ok and not waits(tostring(err)) then
			error(err, 0)
		end
	end
end

return cases
