--!strict
-- Rodustry: original file (GPL-3.0).
-- A base in which power, liquids, heat and logic all run (docs/lanes/flows.md): plots of 24 by 12 tiles, each of one kind, on a map of
-- 288 by 216. One power network joins most of them, with solar panels, steam engines, reactors and batteries, and diodes to smaller ones.
-- For bench/pair by its path, and for `lune run tools/flows`.
local Api = require("../../src/api")
local base = require("../../bench/base")
local Canvas = require("../../bench/Canvas")
local LogicBlock: any = require("../../src/core/world/blocks/logic/LogicBlock")
local programs = require("./programs")
local Seq = require("../../src/core/arc/struct/Seq")
local Vars: any = require("../../src/core/Vars")

local WIDE, HIGH, ACROSS, ROWS = 24, 12, 12, 18
local TEAM = "sharded"

local canvas: Canvas.Canvas
local ground: { any } = {}

local function put(block: string, x: number, y: number, rotation: number?, finish: Canvas.Finish?)
	assert(canvas:put(TEAM, block, x, y, rotation, finish), `{block} has no room at {x}, {y}`)
end

-- What a building works on. Once a second it has as much of it as it takes, from nowhere, so that no source or belt is in the numbers.
local feeds: { { build: any, items: { any } } } = {}

local function fed(...: string): Canvas.Finish
	local names = { ... }
	return function(build: any)
		local items = {}
		for _, name in names do
			table.insert(items, Vars.content:item(name))
		end
		table.insert(feeds, { build = build, items = items })
	end
end

local function feed()
	for _, one in feeds do
		local build = one.build
		if build:isValid() then
			for _, item in one.items do
				while build:acceptItem(build, item) do
					build:handleItem(build, item)
				end
			end
		end
	end
end

local function liquid(name: string): Canvas.Finish
	return function(build: any)
		build:configured(nil, Vars.content:liquid(name))
	end
end

-- Fills it with a liquid, by its share.
local function filled(name: string, share: number): Canvas.Finish
	return function(build: any)
		build.liquids:add(Vars.content:liquid(name), build.block.liquidCapacity * share)
	end
end

-- A bridge that leads there.
local function leads(x: number, y: number): Canvas.Finish
	return function(build: any)
		build:configured(nil, Vars.world:tile(x, y):pos())
	end
end

type Plot = (x: number, y: number, number: number) -> ()

-- Eighteen large panels, and six batteries of which each second plot's are nearly full.
local function solar(x: number, y: number, number: number)
	for row = 0, 2 do
		for i = 0, 5 do
			put("solar-panel-large", x + 3 + i * 3, y + row * 3)
		end
	end
	for i = 0, 5 do
		put("battery", x + 3 + i, y + 9, 0, function(build: any)
			build.power.status = if number % 2 == 0 then 1 else 0.3
		end)
	end
end

-- Steam engines on both sides of a line of routers, that water comes along.
local function steam(x: number, y: number)
	put("liquid-source", x + 3, y + 4, 0, liquid("water"))
	for i = 0, 15 do
		put(if i % 4 == 3 then "conduit" else "liquid-router", x + 4 + i, y + 4, 0)
	end
	for i = 0, 7 do
		for _, at in { 2, 5 } do
			put("steam-generator", x + 4 + i * 2, y + at, 0, fed("coal"))
		end
	end
end

-- Pumps on a pond, two long conduits, a tank, bridges, and what drinks. The first plot's pumps give more than is drunk, the second's less.
local function pumps(x: number, y: number, number: number)
	table.insert(ground, { x = x + 3, y = y, x2 = x + 6, y2 = y + 9, floor = "deep-water" })
	for row = 0, 1 do
		local at = y + row * 5
		put("rotary-pump", x + 3, at + 1)
		put("rotary-pump", x + 3, at + 3)
		put("liquid-router", x + 5, at + 2)
		for i = 6, 11 do
			put(if row == 0 then "conduit" else "pulse-conduit", x + i, at + 2, 0)
		end
		put("bridge-conduit", x + 12, at + 2, 0, leads(x + 15, at + 2))
		put("bridge-conduit", x + 15, at + 2)
		put("liquid-tank", x + 16, at + 1)
		put("liquid-router", x + 19, at + 2)
		put("liquid-router", x + 20, at + 2)
		if number % 2 == 0 then
			put("cultivator", x + 19, at + 3)
			put("cultivator", x + 19, at)
		else
			for _, by in { at + 3, at + 1 } do
				put("liquid-void", x + 20, by)
			end
		end
	end
end

-- Reactors that cryofluid keeps cool, which mixers make of water and titanium.
local function reactors(x: number, y: number)
	for i = 0, 2 do
		local at = x + 3 + i * 6
		put("thorium-reactor", at, y, 0, fed("thorium"))
		put("liquid-router", at + 1, y + 3)
		put("liquid-router", at, y + 3)
		put("cryofluid-mixer", at, y + 4, 0, fed("titanium"))
		put("liquid-router", at, y + 6)
		put("water-extractor", at, y + 7)
		put("water-extractor", at + 1, y + 9)
		put("liquid-router", at + 2, y + 8)
		put("liquid-router", at + 1, y + 6)
	end
end

-- Laser drills on ore with water, and what takes their ore away.
local function drills(x: number, y: number, number: number)
	local ore = if number % 2 == 0 then "ore-copper" else "ore-titanium"
	table.insert(ground, { x = x + 3, y = y, x2 = x + 20, y2 = y + 9, overlay = ore })
	put("liquid-source", x + 3, y + 3, 0, liquid("water"))
	for i = 0, 15 do
		put(if i % 6 == 5 then "bridge-conduit" else "conduit", x + 4 + i, y + 3, 0)
	end
	for i = 0, 4 do
		put("laser-drill", x + 4 + i * 3, y)
		put("laser-drill", x + 4 + i * 3, y + 4)
		put(if number % 3 == 2 then "titanium-wall" else "item-void", x + 5 + i * 3, y + 7)
	end
end

-- Small consumers, many of them: menders, pulverizers, lights, lancers, and some that do nothing for want of what they work on.
local function consumers(x: number, y: number, number: number)
	for i = 0, 8 do
		put("mender", x + 3 + i * 2, y)
		put("pulverizer", x + 3 + i * 2, y + 2, 0, fed("scrap"))
		put("item-void", x + 3 + i * 2, y + 3)
		put("illuminator", x + 4 + i * 2, y + 3)
		put(if i % 3 == number % 3 then "arc" else "pulverizer", x + 3 + i * 2, y + 5)
	end
	for i = 0, 5 do
		put("silicon-smelter", x + 3 + i * 3, y + 7, 0, if i % 2 == 0 then fed("coal", "sand") else nil)
		if i % 2 == 0 then
			put("item-void", x + 3 + i * 3, y + 9)
		else
			put("lancer", x + 3 + i * 3, y + 9)
		end
	end
end

-- Heaters, routers and redirectors, to what needs heat. The heat needs a while to come.
local function heat(x: number, y: number, number: number)
	for i = 0, 1 do
		local at = x + 3 + i * 9
		for row = 0, 2 do
			put("electric-heater", at, y + row * 2, 0)
		end
		put("heat-redirector", at + 2, y, 0)
		put("heat-redirector", at + 2, y + 3, 0)
		put("heat-router", at + 5, y, 0)
		if number % 2 == 0 then
			put("carbide-crucible", at + 5, y + 3, 0, fed("tungsten", "graphite"))
			put("item-void", at + 8, y + 5)
		else
			put("atmospheric-concentrator", at + 5, y + 3)
			put("reinforced-conduit", at + 6, y + 6, 1)
			put("reinforced-liquid-router", at + 6, y + 7)
			put("liquid-void", at + 6, y + 8)
		end
	end
end

-- Another network, that has diodes from the large one and more to do than it makes.
local function diodes(x: number, y: number)
	-- the back is at the left
	for i = 0, 1 do
		put("battery", x + 3, y + i * 6, 0, base.charge)
		put("diode", x + 4, y + i * 6, 0)
		put("battery", x + 5, y + i * 6)
	end
	for i = 0, 13 do
		put("combustion-generator", x + 7 + i, y, 0, fed(if i % 2 == 0 then "coal" else "spore-pod"))
		put("battery", x + 7 + i, y + 3)
		put("pulverizer", x + 7 + i, y + 5)
	end
	-- not of the large one: it reaches as far as the batteries behind the diodes
	put("power-node", x + 6, y + 2, 0, function(build: any)
		for i = 0, 8 do
			build:configured(
				nil,
				Vars.world:tile(x + 7 + i, y + (if i % 3 == 0 then 0 elseif i % 3 == 1 then 3 else 5)):pos()
			)
		end
	end)
end

-- A conduit that ends in the open, and pools that somebody left.
local function leaks(x: number, y: number, number: number)
	for i = 0, 2 do
		put("liquid-source", x + 3, y + i * 3, 0, liquid(if (i + number) % 3 == 0 then "oil" else "water"))
		for k = 1, 9 do
			put("conduit", x + 3 + k, y + i * 3, 0)
		end
		put("liquid-container", x + 16, y + i * 3, 0, filled("water", 0.6))
		put("liquid-router", x + 18, y + i * 3, 0, filled("water", 0.6))
		put("liquid-container", x + 19, y + i * 3, 0, filled("water", 0.6))
	end
end

-- The processor's program, with its links, as a client configures one.
local function program(code: string, parts: { { x: number, y: number } }): Canvas.Finish
	return function(build: any)
		local links = Seq.new()
		local counts: { [string]: number } = {}
		for _, at in parts do
			local other = Vars.world:build(at.x, at.y)
			local name = LogicBlock.getLinkName(other.block)
			counts[name] = (counts[name] or 0) + 1
			links:add(
				LogicBlock.LogicLink.new(
					other:tileX() - build:tileX(),
					other:tileY() - build:tileY(),
					name .. counts[name],
					true
				)
			)
		end
		build:configured(nil, LogicBlock.compress(code, links))
	end
end

-- Four processors, each with its program and what that is about.
local function logic(x: number, y: number, number: number)
	for i = 0, 3 do
		local at = x + 3 + i * 5
		local one = programs[(number * 4 + i) % #programs + 1]
		local parts: { { x: number, y: number } } = {}
		for k, block in one.parts do
			local px, py = at + (k - 1) % 2 * 2, y + 4 + (k - 1) // 2 * 2
			put(
				block,
				px,
				py,
				0,
				if block == "container" then base.stock({ copper = 120, lead = 80, silicon = 40 }) else nil
			)
			table.insert(parts, { x = px, y = py })
		end
		put(
			({ "micro-processor", "logic-processor", "logic-processor" })[(number + i) % 3 + 1],
			at,
			y,
			0,
			program(one.code, parts)
		)
	end
end

local ORDER: { Plot } = {
	solar,
	consumers,
	pumps,
	drills,
	steam,
	consumers,
	logic,
	reactors,
	solar,
	drills,
	heat,
	pumps,
	consumers,
	diodes,
	logic,
	solar,
	consumers,
	leaks,
	drills,
}

return table.freeze({
	about = "power, liquids, heat and logic: 216 plots",
	seed = 414,
	warm = 240,
	ticks = 150,

	start = function(seed: number): Api.World
		local width, height = WIDE * ACROSS, HIGH * ROWS + 12
		canvas = Canvas.new(width, height)
		table.clear(ground)
		table.clear(feeds)
		canvas:put(
			TEAM,
			"core-foundation",
			2,
			height - 8,
			0,
			base.stock({ copper = 1000, lead = 1000, silicon = 1000 })
		)
		canvas:put("crux", "core-shard", width - 6, height - 8)
		for number = 0, ACROSS * ROWS - 1 do
			local x, y = number % ACROSS * WIDE, number // ACROSS * HIGH
			ORDER[number % #ORDER + 1](x, y, number)
			-- Each is in reach of the ones beside it and above it.
			put("surge-tower", x, y + 4)
			put("power-node-large", x, y + 7)
			-- More, where there is room, as each has fifteen links.
			local more = 0
			for i = 3, 20 do
				if more < 4 and canvas:put(TEAM, "power-node-large", x + i, y + 10) then
					more += 1
				end
			end
		end
		local world = Api.createWorld({
			map = { width = width, height = height, ground = ground, blocks = canvas.blocks },
			mode = "attack",
			rules = { waves = false, canGameOver = false, disableUnitCap = true },
			planets = { "serpulo", "erekir" },
			seed = seed,
		})
		canvas:finish()
		-- What a player's nodes link to by themselves, once all stand.
		for number = 0, ACROSS * ROWS - 1 do
			local x, y = number % ACROSS * WIDE, number // ACROSS * HIGH
			base.link(Vars.world:build(x, y + 7))
			for i = 3, 21 do
				local build = Vars.world:build(x + i, y + 11)
				if build ~= nil and build.block.name == "power-node-large" and build.power.links.size == 0 then
					base.link(build)
				end
			end
			local tower = Vars.world:build(x, y + 4)
			tower:configured(nil, Vars.world:build(x, y + 7):pos())
			if x > 0 then
				tower:configured(nil, Vars.world:build(x - WIDE, y + 4):pos())
			end
			if x == 0 and y > 0 then
				tower:configured(nil, Vars.world:build(x, y - HIGH + 7):pos())
			end
		end
		for i = 0, 11 do
			Vars.content:unit("poly"):spawn(base.teamOf(TEAM), (20 + i * 20) * 8, 60 * 8)
		end
		feed()
		return world
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	act = function(_world: Api.World, tick: number)
		if tick % 60 == 0 then
			feed()
		end
	end,
})
