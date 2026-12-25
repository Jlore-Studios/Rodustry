--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes processors' programs up, as fuzz.luau makes bases up (parity/README.md, "Made-up programs"): every operation and condition, on
-- numbers, text, contents, buildings, units and null, with jumps to and fro, memory, messages, sensors and rules. Java says what is right.
--
--   lune run tools/parity/programs <first seed> <how many>
--
-- It writes build/fuzz/scenarios/programs-<seed>.json, or into the folder that RODUSTRY_PARITY names, the same ones for the same seeds. What to
-- do with them is what fuzz.luau says. What a processor saves has all its variables.
local fs = require("@lune/fs")
local process = require("@lune/process")
local writing = require("./writing")

type Object = { [string]: any }

local OUT = `{process.env.RODUSTRY_PARITY or "build/fuzz"}/scenarios`

local function words(text: string): { string }
	return string.split(text, " ")
end
local function chance(p: number): boolean
	return math.random() < p
end
local function pick(list: { any }): any
	return list[math.random(#list)]
end

local BINARY = words(
	"add sub mul div idiv mod emod pow equal notEqual land lessThan lessThanEq greaterThan greaterThanEq strictEqual shl shr ushr or and xor max min angle angleDiff len noise logn"
)
local UNARY = words("not abs sign log log10 floor ceil round sqrt rand sin cos tan asin acos atan")
local CONDITIONS = words("equal notEqual lessThan lessThanEq greaterThan greaterThanEq strictEqual always")
local PROPERTIES = words(
	"totalItems firstItem totalLiquids totalPower itemCapacity liquidCapacity powerCapacity powerNetStored powerNetCapacity powerNetIn powerNetOut ammo ammoCapacity currentAmmoType memoryCapacity health maxHealth heat shield armor efficiency progress timescale rotation x y velocityX velocityY shootX shootY cameraX cameraY cameraWidth cameraHeight displayWidth displayHeight bufferSize operations size solid dead range shooting boosting mineX mineY mining buildX buildY pingX pingY building breaking speed team type flag flying controlled controller name payloadCount payloadType totalPayload payloadCapacity maxUnits id selectedBlock selectedRotation enabled config color"
)
local CONTENTS = words(
	"@copper @lead @silicon @water @slag @cryofluid @duo @conveyor @router @memory-cell @dagger @flare @poly @burning @sharded @crux @scrap"
)
local NUMBERS = words(
	"0 1 2 3 7 -1 -3 0.5 -0.25 1.5 8 10 16 31 32 33 63 64 90 180 360 100 255 1000 65535 4294967296 -2147483649 1e15 0x1F %ff0000 0.0000001 0.0000009 123456.789"
)
local GLOBALS = words(
	"@time @tick @second @minute @links @ipt @thisx @thisy @this @counter @unit @pi @e @mapw @maph @wave @unitCount @itemCount @blockCount"
)
local TEXTS = { '"one"', '"two"', '"a {0} b {1}"', '""', '"copper"', '"[red]x"', '"\\n"' }
local VARIABLES = words("a b c d e f g h")
-- what is linked: the name before its number, as a program knows it
local LINKED: { [string]: string } = {
	["memory-cell"] = "cell",
	["memory-bank"] = "bank",
	message = "message",
	switch = "switch",
	sorter = "sorter",
	["container"] = "container",
	duo = "duo",
	mender = "mender",
	battery = "battery",
	["solar-panel"] = "panel",
	illuminator = "illuminator",
	["unloader"] = "unloader",
	conveyor = "conveyor",
	["silicon-smelter"] = "smelter",
	["logic-display"] = "display",
	["ground-factory"] = "factory",
}
local KINDS: { string } = {}
for name in LINKED do
	table.insert(KINDS, name)
end
table.sort(KINDS)

local SIZES: { [string]: number } = {
	["memory-bank"] = 2,
	container = 2,
	["silicon-smelter"] = 3,
	["logic-display"] = 3,
	["ground-factory"] = 3,
}

local function program(links: { string }, world: boolean, seed: number): string
	local length = math.random(6, 45)
	local out: { string } = {}
	local function value(): string
		local r = math.random()
		return if r < 0.5
			then pick(VARIABLES)
			elseif r < 0.72 then pick(NUMBERS)
			elseif r < 0.8 then pick(GLOBALS)
			elseif r < 0.86 then pick(CONTENTS)
			elseif r < 0.9 then pick(TEXTS)
			elseif r < 0.93 then pick(words("null true false"))
			elseif #links > 0 then pick(links)
			else "null"
	end
	-- where a result goes: now and then where none can
	local function into(): string
		return if chance(0.96) then pick(VARIABLES) else pick(words("@counter @unit 5 @copper _"))
	end
	local function linked(what: string): string
		local fit = {}
		for _, link in links do
			if string.find(link, what) then
				table.insert(fit, link)
			end
		end
		return if #fit > 0 and chance(0.92) then pick(fit) else pick(VARIABLES)
	end
	local steps: { () -> string } = {
		function()
			return `set {into()} {value()}`
		end,
		function()
			return `op {pick(BINARY)} {into()} {value()} {value()}`
		end,
		function()
			return `op {pick(BINARY)} {into()} {pick(VARIABLES)} {pick(NUMBERS)}`
		end,
		function()
			return `op {pick(UNARY)} {into()} {value()} 0`
		end,
		function()
			return `jump {math.random(0, length - 1)} {pick(CONDITIONS)} {value()} {value()}`
		end,
		function()
			return `jump {if chance(0.05) then -1 else math.random(0, length - 1)} {pick(CONDITIONS)} {pick(VARIABLES)} {value()}`
		end,
		function()
			return `select {into()} {pick(CONDITIONS)} {value()} {value()} {value()} {value()}`
		end,
		function()
			local what = if #links > 0 and chance(0.7) then pick(links) else value()
			return `sensor {into()} {what} {if chance(0.7) then "@" .. pick(PROPERTIES) else value()}`
		end,
		function()
			return `sensor {into()} {value()} {pick(CONTENTS)}`
		end,
		function()
			return `read {into()} {linked("^[cbm]")} {if chance(0.7) then tostring(math.random(-1, 65)) else value()}`
		end,
		function()
			return `write {value()} {linked("^[cb]")} {if chance(0.7) then tostring(math.random(-1, 65)) else value()}`
		end,
		function()
			return `print {value()}`
		end,
		function()
			return pick({ `format {value()}`, `printchar {math.random(30, 130)}`, `printflush {linked("^message")}` })
		end,
		function()
			return `getlink {into()} {if chance(0.7) then tostring(math.random(-1, 9)) else value()}`
		end,
		function()
			return `lookup {pick(words("block unit item liquid team"))} {into()} {if chance(0.7)
				then tostring(math.random(-1, 40))
				else value()}`
		end,
		function()
			return pick({
				`packcolor {into()} {value()} {value()} 0.5 1`,
				-- of one that was packed: the last bits of a sine may differ (LogicOp.luau)
				`packcolor h {value()} {value()} 0.5 1\nunpackcolor {into()} {into()} {into()} {into()} h`,
			})
		end,
		function()
			return pick({
				`control enabled {if #links > 0 then pick(links) else "a"} {value()} 0 0 0`,
				`control config {if #links > 0 then pick(links) else "a"} {value()} 0 0 0`,
				`control shoot {linked("^duo")} {value()} {value()} {value()} 0`,
				`control shootp {linked("^duo")} {value()} {value()} 0 0`,
				`control color {linked("^illuminator")} {value()} 0 0 0`,
			})
		end,
		function()
			return pick({
				`radar {pick(words("enemy ally any ground flying"))} any any {pick(
					words("distance health shield armor maxHealth")
				)} {linked("^duo")} {math.random(0, 1)} {into()}`,
				`ubind {pick(words("@dagger @flare @mono @nova a e"))}`,
				`ucontrol {pick(words("move approach flag target idle"))} {value()} {value()} {value()} 0 0`,
				`uradar enemy any any distance 0 1 {into()}`,
			})
		end,
		function()
			return pick({ "wait 0.05", `wait {value()}`, "noop", "end", "stop" })
		end,
	}
	local WORLD: { () -> string } = {
		function()
			return pick({
				`setrule solarMultiplier {math.random(0, 30) / 10} 0 0 0 0`,
				`setrule lighting {value()} 0 0 0 0`,
				`setrule ambientLight {value()} 0 0 0 0`,
				`setrule unitCap {math.random(0, 20)} 0 0 0 0`,
				`setrule waveSpacing {math.random(1, 100)} 0 0 0 0`,
				`setrule wave {math.random(0, 30)} 0 0 0 0`,
				`setrule currentWaveTime {math.random(0, 30)} 0 0 0 0`,
				`setrule dropZoneRadius {math.random(0, 30)} 0 0 0 0`,
				`setrule enemyCoreBuildRadius {math.random(0, 30)} 0 0 0 0`,
				`setrule dragMultiplier {math.random(1, 30) / 10} 0 0 0 0`,
				`setrule {pick(
					words(
						"buildSpeed unitHealth unitBuildSpeed unitMineSpeed unitCost unitDamage blockHealth blockDamage"
					)
				)} {math.random(1, 30) / 10} {pick(words("@sharded @crux"))} 0 0 0`,
				`setrule {pick(words("ban unban"))} {pick(CONTENTS)} 0 0 0 0`,
			})
		end,
		function()
			return pick({
				`getblock {pick(words("floor ore block building"))} {into()} {math.random(-2, 42)} {math.random(-2, 42)}`,
				`getflag {into()} "{pick(words("one two"))}"`,
				`setflag "{pick(words("one two"))}" {value()}`,
				`fetch {pick(words("unit player core build unitCount playerCount coreCount buildCount"))} {into()} {pick(
					words("@sharded @crux a")
				)} {math.random(-1, 4)} {pick(words("@conveyor @dagger @duo"))}`,
				`setrate {math.random(1, 40)}`,
				`weathersense {into()} @rain`,
				`setprop {if chance(0.5) then "@health" else "@copper"} {if #links > 0 then pick(links) else "a"} {math.random(
					1,
					40
				)}`,
			})
		end,
	}
	for at = 1, length do
		if at <= 4 and chance(0.6) then
			table.insert(out, `set {pick(VARIABLES)} {value()}`)
		else
			table.insert(out, if world and chance(0.3) then pick(WORLD)() else pick(steps)())
		end
	end
	if #out == 0 then
		table.insert(out, `set a {seed}`)
	end
	return table.concat(out, "\n")
end

local function make(seed: number): Object
	math.randomseed(seed * 7919 + 13)
	local size = 40
	local blocks: { Object } = {
		{ block = "core-shard", x = 5, y = 5, items = { copper = 500, silicon = 200, lead = 300 } },
		{ block = "core-shard", x = 35, y = 35, team = "crux" },
	}
	local actions: { Object } = {}
	local at, row = 3, 10
	local ticks = math.random(8, 24) * 10
	for _ = 1, math.random(3, 7) do
		local world = chance(0.3)
		local kind = if world then "world-processor" else pick(words("micro-processor logic-processor hyper-processor"))
		local names, counts, places = {}, {}, {}
		local x, y = at, row
		for _ = 1, math.random(1, 7) do
			local block = pick(KINDS)
			local wide = SIZES[block] or 1
			local record: Object = { block = block, x = x + (wide - 1) // 2, y = y + 4 + (wide - 1) // 2, rotation = 0 }
			if block == "container" then
				record.items = { copper = math.random(1, 200), scrap = math.random(1, 50) }
			elseif block == "duo" then
				record.ammo = { graphite = math.random(1, 20) }
			elseif block == "sorter" or block == "unloader" then
				record.config = if chance(0.6) then { item = pick(words("copper lead")) } else nil
			elseif block == "message" then
				record.config = if chance(0.5) then "hello" else nil
			elseif block == "switch" then
				record.config = chance(0.5)
			end
			if x + wide < size - 2 then
				table.insert(blocks, record)
				counts[block] = (counts[block] or 0) + 1
				table.insert(names, `{LINKED[block]}{counts[block]}`)
				table.insert(places, { record.x, record.y })
				x += wide
			end
		end
		local record: Object =
			{ block = kind, x = at + 1, y = row + 1, config = { code = program(names, world, seed) } }
		if kind == "hyper-processor" then
			record.liquids = { cryofluid = 60 }
		end
		table.insert(blocks, record)
		for i, place in places do
			table.insert(actions, {
				tick = (i - 1) // 4 + 1,
				["do"] = "config",
				x = record.x,
				y = record.y,
				config = { pos = place },
				ifThere = true,
			})
		end
		at += 13
		if at > 28 then
			at, row = 3, row + 9
		end
		if row > 28 then
			break
		end
	end
	local units = {}
	for _ = 1, math.random(0, 6) do
		table.insert(units, {
			type = pick(words("dagger flare mono nova")),
			x = math.random(3, 36),
			y = math.random(3, 8),
			rotation = math.random(0, 359),
			team = if chance(0.3) then "crux" else nil,
		})
	end
	if chance(0.3) then
		table.insert(actions, { tick = math.random(20, ticks - 10), ["do"] = "reload" })
	end
	table.sort(actions, function(a, b)
		return a.tick < b.tick
	end)
	local probe: Object = {}
	for _, name in KINDS do
		probe[name] = { "saved" }
	end
	for _, name in words("micro-processor logic-processor hyper-processor world-processor") do
		probe[name] = { "saved" }
	end
	return {
		about = "Made up by tools/parity/programs.luau.",
		map = { width = size, height = size, floor = "stone" },
		rules = { canGameOver = false, waves = chance(0.3), lighting = chance(0.4), allowEditWorldProcessors = true },
		blocks = blocks,
		units = units,
		actions = actions,
		step = if chance(0.25) then { 1, 2, 1, 3 } else nil,
		ticks = ticks,
		sample = 10,
		metrics = words("unitList builds cores rand lastId wave"),
		probe = probe,
	}
end

fs.writeDir(OUT)
local first, count = tonumber(process.args[1]) or 1, tonumber(process.args[2]) or 1
for seed = first, first + count - 1 do
	writing.write(`{OUT}/programs-{seed}.json`, make(seed))
end
print(`{count} worlds in {OUT}`)
