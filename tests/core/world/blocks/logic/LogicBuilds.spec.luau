--!strict
-- Rodustry: original file (GPL-3.0).
-- The buildings of world/blocks/logic against upstream's own (tools/extract/VectorsSystems.java, logicblocks.json):
-- worlds of processors, memory, messages, displays, switches and canvases, changed a step at a time, with all that each
-- building holds after every step, and the bytes it saves.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local json = require("../../../../../tools/json")
local Building: any = require("../../../../../src/core/entities/Building")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local CanvasBlock = require("../../../../../src/core/world/blocks/logic/CanvasBlock")
local ConstructBlock: any = require("../../../../../src/core/world/blocks/ConstructBlock")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local fs = require("@lune/fs")
local GlobalVars = require("../../../../../src/core/logic/GlobalVars")
local Groups: any = require("../../../../../src/core/gen/Groups")
local LAccess = require("../../../../../src/core/logic/LAccess")
local LExecutor = require("../../../../../src/core/logic/LExecutor")
local Logic = require("../../../../../src/core/core/Logic")
local LogicBlock = require("../../../../../src/core/world/blocks/logic/LogicBlock")
local LogicDisplay = require("../../../../../src/core/world/blocks/logic/LogicDisplay")
local LVar = require("../../../../../src/core/logic/LVar")
local MemoryBlock = require("../../../../../src/core/world/blocks/logic/MemoryBlock")
local MessageBlock = require("../../../../../src/core/world/blocks/logic/MessageBlock")
local Block = require("../../../../../src/core/world/Block")
local Obj = require("../../../../../src/core/java/Obj")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local SwitchBlock = require("../../../../../src/core/world/blocks/logic/SwitchBlock")
local Team = require("../../../../../src/core/game/Team")
local TileableLogicDisplay = require("../../../../../src/core/world/blocks/logic/TileableLogicDisplay")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")
local World = require("../../../../../src/core/core/World")
local Writes = require("../../../../../src/core/arc/util/io/Writes")

local vectors = json.decode(fs.readFile("data/upstream/vectors/logicblocks.json"))

local scratch = buffer.create(8)

local function bits(x: number): string
	if x ~= x then
		return "7ff8000000000000"
	end
	buffer.writef64(scratch, 0, x)
	return string.format("%08x%08x", buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

local function hex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

local function unhex(text: string): buffer
	return buffer.fromstring((string.gsub(text, "%x%x", function(pair)
		return string.char(tonumber(pair, 16) :: number)
	end)))
end

-- A variable's value, a building with its place.
local function value(v: any): string
	if not v.isobj then
		return bits(v.numval)
	elseif Building.instanceOf(v.objval, Building) then
		local b = v.objval
		return `={b.block.name}@{b:tileX()},{b:tileY()}`
	end
	return "=" .. LExecutor.PrintI.toString(v.objval)
end

local OWN_SENSES =
	{ LAccess.memoryCapacity, LAccess.bufferSize, LAccess.displayWidth, LAccess.displayHeight, LAccess.operations }
local LOGIC = { LogicBlock, MessageBlock, MemoryBlock, LogicDisplay, CanvasBlock, SwitchBlock }

local function isLogic(b: any): boolean
	for _, class: any in LOGIC do
		if class.instanceOf(b.block) then
			return true
		end
	end
	return false
end

-- VectorsSystems.java's state(Building).
-- The lines two states differ in: a processor's state is long.
local function differ(got: string, want: string): string
	local g, w = string.split(got, "\n"), string.split(want, "\n")
	local out = {}
	for i = 1, math.max(#g, #w) do
		if g[i] ~= w[i] then
			table.insert(out, `{w[i] or "nothing"} in Java, {g[i] or "nothing"} in Luau`)
		end
	end
	return table.concat(out, "\n    ")
end

local function stateOf(b: any): string
	local out = { `{b.block.name} enabled={b.enabled}` }
	local function add(text: string)
		table.insert(out, text)
	end
	if LogicBlock.instanceOf(b.block) then
		local executor = b.executor
		add(` code={Obj.hashCode(b.code)} accumulator={bits(b.accumulator)} ipt={b.ipt} tag={b.tag or "null"}`)
		add(` icon={b.iconTag} counter={if executor.counter == nil then "-" else value(executor.counter)}`)
		for _, link in b.links do
			add(`\nlink {link.name} {link.x} {link.y} {link.valid}`)
		end
		add(`\nlinks={#executor.links} {if b.linksVar == nil then "-" else value(b.linksVar)}`)
		for _, link in executor.links do
			add(` {link:tileX()},{link:tileY()}`)
		end
		local vars = {}
		for _, v in executor.vars do
			table.insert(vars, v.name .. (if v.constant then ":" else "=") .. value(v))
		end
		table.sort(vars)
		for _, v in vars do
			add("\n" .. v)
		end
		for _, i in executor.instructions do
			if getmetatable(i) == LExecutor.WaitI then
				add("\nwait " .. bits(i.curTime))
			end
		end
		add("\ntext=" .. executor.textBuffer:toString())
	elseif MessageBlock.instanceOf(b.block) then
		add(" message=" .. b.message:toString())
	elseif MemoryBlock.instanceOf(b.block) then
		local at, to = LVar.new("at"), LVar.new("to")
		for i = 0, 11 do
			at.numval = i
			b:readLVar(at, to)
			add(" " .. value(to))
		end
	elseif LogicDisplay.instanceOf(b.block) then
		local root = b.rootDisplay.tile
		-- Upstream picks the root of displays that don't fill a rectangle by the order of a set of identity hashes.
		local anyRoot = TileableLogicDisplay.instanceOf(b.block)
			and not b.rectangular
			and (b.tilesWidth > 1 or b.tilesHeight > 1)
		add(` index={b.index} operations={b.operations} root={if anyRoot then "any" else `{root.x},{root.y}`}`)
		for i = 0, math.min(b.commands.size, 8) - 1 do
			add(string.format(" %08x%08x", b.commands:get(i)))
		end
		if TileableLogicDisplay.instanceOf(b.block) then
			add(` tiles={b.tilesWidth}x{b.tilesHeight}+{b.originX},{b.originY} bits={b.bits}`)
			add(` rectangular={b.rectangular} needs={b.needsUpdate} near=`)
			local nears = {}
			for _, near in b.proximity do
				table.insert(nears, `{near:tileX()},{near:tileY()};`)
			end
			table.sort(nears)
			add(table.concat(nears))
		end
	elseif CanvasBlock.instanceOf(b.block) then
		add(` blending={b.blending} data={hex(b.data)}`)
	end
	if isLogic(b) then
		for _, access: any in OWN_SENSES do
			local d = b:sense(access)
			if d == d then
				add(` {access.name}={bits(d)}`)
			end
		end
	end
	return table.concat(out)
end

-- Runs fn as a server does: on a client, a tile that changes is the renderer's to draw again.
local function asServer(fn: () -> ())
	local headless = Vars.headless
	Vars.headless = true
	local ok, err = pcall(fn :: any)
	Vars.headless = headless
	if not ok then
		error(err, 0)
	end
end

-- Tile.setBlock, which takes away what stood there and tells the neighbours.
local function place(block: any, x: number, y: number, team: any): any
	local tile = Vars.world:tile(x, y)
	asServer(function()
		tile:setBlock(block, team, 0, function()
			return block:newBuilding()
		end)
	end)
	tile.build.efficiency = 1
	return tile.build
end

local CONFIGS: { { any } } = {
	{ "hex", Block.BYTE_ARRAY, unhex },
	{ "text", Block.STRING },
	{ "char", Block.CHARACTER },
	{ "bool", Block.BOOLEAN },
	{ "int", Block.INTEGER },
}

local built: any = nil

local function runSite(site: any)
	Vars.init()
	Vars.headless = true
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	end
	Vars.content = built
	Vars.logicVars:init()
	Vars.logicVars:update();
	(GlobalVars :: any).rand:setSeed(7)
	Groups.clear()
	LogicDisplay.displays:clear()
	local world: any = World.new()
	Vars.world = world
	world:resize(40, 40)
	world.tiles:fill()
	for _, tile in world.tiles do
		tile.floorField = built:block("stone")
		tile.overlayField = built:block("air")
		tile.blockField = built:block("air")
	end
	-- A server draws nothing, so its displays take no commands: this site is a client's.
	Vars.headless = string.sub(site.name, 1, 14) ~= "displays queue"
	Time.delta = 1

	local builds: { any } = {}
	local actions: { [string]: (step: any) -> () } = {
		place = function(step)
			local old = table.find(builds, world:build(step.x, step.y))
			if old ~= nil then
				table.remove(builds, old)
			end
			table.insert(builds, place(built:block(step.block), step.x, step.y, Team.all[step.team + 1]))
		end,
		remove = function(step)
			local b = world:build(step.x, step.y)
			table.remove(builds, table.find(builds, b))
			asServer(function()
				b.tile:remove()
			end)
		end,
		config = function(step)
			local b = world:build(step.x, step.y)
			for _, config in CONFIGS do
				local given = step[config[1]]
				if given ~= nil then
					b.block.configurations:get(config[2])(b, if config[3] ~= nil then config[3](given) else given)
				end
			end
		end,
		tick = function(step)
			for _ = 1, step.count do
				for _, b in builds do
					b.efficiency = 1
				end
				for _, b in builds do
					if b.updateTile ~= nil and isLogic(b) then
						b:updateTile()
					end
				end
			end
		end,
		rule = function(step)
			Vars.state.rules[step.name] = step.value
		end,
		team = function(step)
			world:build(step.x, step.y).team = Team.all[step.team + 1]
		end,
		disable = function(step)
			local b = world:build(step.x, step.y)
			b.enabled = false
			b.lastDisabler = world:build(step.bx, step.by)
		end,
		old = function(step)
			local b = world:build(step.x, step.y)
			b:read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(unhex(step.hex)))), step.revision)
			b:afterReadAll()
		end,
		reload = function(step)
			local old = world:build(step.x, step.y)
			local out = ByteArrayOutputStream.new()
			old:write(Writes.new(DataOutputStream.new(out)))
			assert.equal(hex(out:toByteArray()), step.hex, "the bytes it saves")
			local fresh = place(old.block, step.x, step.y, old.team)
			fresh:read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(unhex(step.hex)))), old:version())
			fresh:afterReadAll()
			builds[table.find(builds, old) :: number] = fresh
		end,
	}

	for i, step in site.steps do
		local at = `{site.name}, step {i} ({step["do"]})`
		local ok, err = pcall(actions[step["do"]], step)
		if not ok then
			error(`{at}: {err}`, 0)
		end
		assert.equal(#builds, #step.after, at)
		for j, want in step.after do
			local got = stateOf(builds[j])
			assert.truthy(got == want, `{at}: {differ(got, want)}`)
		end
	end
end

local cases: { [string]: () -> () } = {}
for _, site in vectors.sites do
	cases[site.name] = function()
		runSite(site)
	end
end

cases["what hits, shows and lifts a logic building"] = function()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	built = Vars.content
	local hurt = {}
	local damage = Building.damage
	Building.damage = function(self: any, amount: number)
		table.insert(hurt, `{self.block.name} {amount}`)
	end
	local expected = {
		-- collide, displayable and canPickup, each nil where Java's class doesn't override it. The rules don't allow
		-- editing the world's own.
		["micro-processor"] = "true true false",
		["world-processor"] = "false false false",
		["memory-cell"] = "true true false",
		["world-cell"] = "false false false",
		["message"] = "true nil false",
		["world-message"] = "false nil false",
		["switch"] = "true nil true",
		["world-switch"] = "false nil false",
	}
	local ok, err = pcall(function()
		for name, want in expected do
			local b = built:block(name):newBuilding():create(built:block(name), Team.sharded)
			local got = {}
			for _, method in { "collide", "displayable", "canPickup" } do
				-- A method only Building has is the world lane's.
				local own = b[method] ~= nil and b[method] ~= Building[method]
				table.insert(got, if own then tostring(b[method](b, nil)) else "nil")
			end
			assert.equal(table.concat(got, " "), want, name)
			b:damage(3)
		end
	end)
	Building.damage = damage
	if not ok then
		error(err, 0)
	end
	table.sort(hurt)
	assert.equal(hurt, { "memory-cell 3", "message 3", "micro-processor 3", "switch 3" }, "the world's own take none")
end

cases["a tap closes, links or toggles"] = function()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	built = Vars.content
	local done: { string } = {}
	local function make(name: string): any
		local b: any = built:block(name):newBuilding():create(built:block(name), Team.sharded)
		function b.deselect(_self: any)
			table.insert(done, "deselect")
		end
		function b.configure(_self: any, config: any)
			table.insert(done, `configure {config}`)
		end
		return b
	end
	local function did(want: { string }, message: string)
		assert.equal(done, want, message)
		table.clear(done)
	end

	local switch = make("switch")
	assert.equal(switch:configTapped(), false)
	switch.enabled = false
	assert.equal(switch:configTapped(), false)
	did({ "configure false", "configure true" }, "a switch turns to what it isn't")

	for _, name in { "message", "canvas" } do
		local b = make(name)
		assert.equal(b:onConfigureBuildTapped(b), false, name)
		did({ "deselect" }, `{name}: a tap on itself`)
		assert.equal(b:onConfigureBuildTapped(switch), true, name)
		did({}, `{name}: a tap elsewhere`)
	end
	local worlds = make("world-message")
	assert.equal(worlds:shouldShowConfigure(nil), false)
	assert.equal(worlds:onConfigureBuildTapped(switch), false)
	did({ "deselect" }, "one the rules lock")

	local processor = make("micro-processor")
	assert.equal(processor:shouldShowConfigure(nil), true)
	assert.equal(processor:onConfigureBuildTapped(processor), false)
	did({ "deselect" }, "a processor, on itself")
	function processor.validLink(_self: any, other: any): boolean
		return other == switch
	end
	function switch.pos(_self: any): number
		return 77
	end
	assert.equal(processor:onConfigureBuildTapped(switch), false)
	did({ "configure 77" }, "a processor, on what it can link")
end

local function emptyWorld()
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	built = Vars.content
	local world: any = World.new()
	Vars.world = world
	world:resize(20, 20)
	world.tiles:fill()
	for _, tile in world.tiles do
		tile.floorField = built:block("stone")
		tile.overlayField = built:block("air")
		tile.blockField = built:block("air")
	end
end

cases["a building that is being built is no link"] = function()
	emptyWorld()
	local processor = place(built:block("micro-processor"), 4, 4, Team.sharded)
	local router = place(built:block("router"), 6, 4, Team.sharded)
	local site = place(ConstructBlock.get(1), 6, 6, Team.sharded)
	for _ = 1, 2 do
		assert.equal(processor:validLink(router), true)
		assert.equal(processor:validLink(site), false)
	end
end

cases["a reset takes the displays away"] = function()
	emptyWorld()
	LogicDisplay.displays:clear()
	local first = place(built:block("logic-display"), 4, 4, Team.sharded)
	local second = place(built:block("logic-display"), 10, 10, Team.sharded)
	assert.equal({ first.index, second.index }, { 0, 1 })
	Logic.new():reset()
	-- Logic.reset clears the entity groups before it fires the event that empties the list, or a display would be left
	-- with an index into nothing, and fail when its tile is taken.
	assert.equal({ first.index, second.index }, { -1, -1 })
	assert.equal(LogicDisplay.displays.size, 0)
end

-- Each case puts back what it set: Vars' fields (its world, state, content and headless), the time a tick takes, the
-- buildings and the displays that wait to be drawn. Specs after this one run in the same process.
for name, case in cases do
	cases[name] = function()
		local vars, delta = table.clone(Vars), Time.delta
		local ok, err = pcall(case)
		-- Its displays leave the entity groups while they are still on the list, which each one's remove() takes it off.
		Groups.clear()
		for key in table.clone(Vars) do
			Vars[key] = vars[key]
		end
		for key, was in vars do
			Vars[key] = was
		end
		Time.delta = delta
		-- The groups first, as Logic.reset does: a display left in them would have an index into nothing.
		Groups.clear()
		LogicDisplay.displays:clear()
		if not ok then
			error(err, 0)
		end
	end
end

return keep({}, cases)
