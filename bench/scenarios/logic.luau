--!strict
-- Rodustry: original file (GPL-3.0).
-- A map that runs on logic: 300 processors of every size, each with a program that players write, its own displays,
-- memory, messages, containers, turrets and units. They run some 3,400 instructions a tick. It is a client's game, since
-- a server's processors draw nothing (LExecutor.DrawI), and the displays are drawn each tick, into a draw list.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local Core: any = require("../../src/core/arc/Core")
local CRC32 = require("../../src/core/java/CRC32")
local DrawList = require("../../src/view/DrawList")
local LogicBlock: any = require("../../src/core/world/blocks/logic/LogicBlock")
local Rand = require("../../src/core/arc/math/Rand")
local Seq = require("../../src/core/arc/struct/Seq")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Texture = require("../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../src/core/arc/graphics/g2d/TextureAtlas")
local Vars: any = require("../../src/core/Vars")

-- A plot is one processor with what it's linked to, and the map is ROW by ROW plots.
local PLOT, ROW = 12, 18
local SIZE = PLOT * ROW
local PLOTS = 300

type Part = { block: string, x: number, y: number, finish: Canvas.Finish? }
type Program = { about: string, parts: { Part }, unit: string?, foe: string?, code: string }

local STOCK = base.stock({ copper = 120, lead = 80, graphite = 60, silicon = 40, titanium = 20 })

-- Every plot's processor is at 0, 0 (up to 3 by 3), and its parts start right of it or above it. %d is the plot's number,
-- and $x and $y its corner, in tiles.
local PROGRAMS: { Program } = {
	{
		about = "a wireframe cube that turns",
		parts = { { block = "large-logic-display", x = 4, y = 0 }, { block = "memory-cell", x = 0, y = 4 } },
		code = [[
op add angle angle 1.5
op sin s angle 0
op cos c angle 0
op mul tilt angle 0.7
op sin st tilt 0
op cos ct tilt 0
set i 0
corner:
op and bx i 1
op shr by i 1
op and by by 1
op shr bz i 2
op mul bx bx 80
op sub bx bx 40
op mul by by 80
op sub by by 40
op mul bz bz 80
op sub bz bz 40
op mul a bx c
op mul b bz s
op sub px a b
op mul a bx s
op mul b bz c
op add pz a b
op mul a by ct
op mul b pz st
op sub py a b
op add pz pz 260
op div scale 220 pz
op mul px px scale
op mul py py scale
op add px px 88
op add py py 88
op mul slot i 2
write px cell1 slot
op add slot slot 1
write py cell1 slot
op add i i 1
jump corner lessThan i 8
draw clear 10 10 20 0 0 0
draw color 90 220 255 255 0 0
draw stroke 2 0 0 0 0 0
set i 0
edge:
set axis 1
way:
op and there i axis
jump next notEqual there 0
op or j i axis
op mul slot i 2
read x1 cell1 slot
op add slot slot 1
read y1 cell1 slot
op mul slot j 2
read x2 cell1 slot
op add slot slot 1
read y2 cell1 slot
draw line x1 y1 x2 y2 0 0
next:
op shl axis axis 1
jump way lessThan axis 8
op add i i 1
jump edge lessThan i 8
drawflush display1
]],
	},
	{
		about = "a sort of a memory bank, over and over",
		parts = { { block = "memory-bank", x = 4, y = 0 }, { block = "message", x = 0, y = 4 } },
		code = [[
set n 48
set seed %d
fill:
set i 0
more:
op mul seed seed 16807
op mod seed seed 2147483647
op mod v seed 1000
write v bank1 i
op add i i 1
jump more lessThan i n
set i 1
outer:
read key bank1 i
op sub j i 1
inner:
jump place lessThan j 0
read v bank1 j
jump place lessThanEq v key
op add k j 1
write v bank1 k
op sub j j 1
jump inner always 0 0
place:
op add k j 1
write key bank1 k
op add i i 1
jump outer lessThan i n
op add rounds rounds 1
read low bank1 0
read high bank1 47
print "sorted "
print rounds
print " times, from "
print low
print " to "
print high
printflush message1
jump fill always 0 0
]],
	},
	{
		about = "what is in the containers, as text and as bars",
		parts = {
			{ block = "container", x = 4, y = 0, finish = STOCK },
			{ block = "container", x = 6, y = 0, finish = STOCK },
			{ block = "logic-display", x = 4, y = 3 },
			{ block = "message", x = 0, y = 4 },
			{ block = "switch", x = 1, y = 4 },
		},
		code = [[
draw clear 0 0 0 0 0 0
set i 0
item:
lookup item kind i
sensor a container1 kind
sensor b container2 kind
op add total a b
op max most most total
op div tall total most
op mul tall tall 60
op mul x i 8
packcolor paint tall 0.5 0.9 1
unpackcolor red green blue alpha paint
draw col paint 0 0 0 0 0
draw rect x 4 6 tall 0 0
jump skip lessThanEq total 0
print kind
print ": "
print total
print "\n"
skip:
op add i i 1
jump item lessThan i 10
draw lineRect 0 0 80 80 0 0
sensor full container1 @totalItems
sensor room container1 @itemCapacity
op div share full room
select mood greaterThan share 0.5 "plenty" "little"
print mood
sensor on switch1 @enabled
op notEqual on on 1
control enabled switch1 on 0 0 0
drawflush display1
printflush message1
]],
	},
	{
		about = "turrets that shoot at who comes near",
		parts = {
			{ block = "duo", x = 4, y = 0, finish = base.load("graphite") },
			{ block = "duo", x = 6, y = 0, finish = base.load("graphite") },
			{ block = "hail", x = 8, y = 0, finish = base.load("graphite") },
		},
		foe = "dagger",
		code = [[
set i 0
gun:
getlink turret i
sensor type turret @type
sensor shots turret @totalItems
radar enemy any any distance turret 1 foe
jump idle strictEqual foe null
sensor fx foe @x
sensor fy foe @y
sensor health foe @health
sensor tx turret @x
sensor ty turret @y
op sub dx fx tx
op sub dy fy ty
op len far dx dy
op angle toward dx dy
control shoot turret fx fy 1 0
op add seen seen 1
jump done always 0 0
idle:
op add sweep sweep 3
op cos dx sweep 0
op sin dy sweep 0
op add dx dx @thisx
op add dy dy @thisy
control shoot turret dx dy 0 0
done:
op add i i 1
jump gun lessThan i @links
]],
	},
	{
		about = "a unit that flies round and says where it is",
		parts = { { block = "memory-cell", x = 0, y = 4 }, { block = "message", x = 1, y = 4 } },
		unit = "flare",
		code = [[
sensor dead @unit @dead
jump bound equal dead false
ubind @flare
jump end equal @unit null
bound:
sensor ux @unit @x
sensor uy @unit @y
sensor flag @unit @flag
op add angle angle 2
op cos dx angle 0
op sin dy angle 0
op mul dx dx 5
op mul dy dy 5
op add tx dx @thisx
op add ty dy @thisy
ucontrol move tx ty 0 0 0
ucontrol within tx ty 6 near 0
ucontrol flag %d 0 0 0 0
uradar enemy flying any distance 0 1 foe
ulocate building core true @copper cx cy found core
write ux cell1 0
write uy cell1 1
write near cell1 2
op sub dx cx ux
op sub dy cy uy
op len far dx dy
op idiv far far 1
print "at "
print far
print " tiles"
printflush message1
end:
]],
	},
	{
		about = "a field of noise in squares",
		parts = { { block = "logic-display", x = 4, y = 0 }, { block = "logic-display", x = 4, y = 4 } },
		code = [[
op add z z 0.5
set y 0
row:
set x 0
column:
op add sx x z
op noise v sx y
op add v v 1
op mul v v 127
op floor v v 0
op rand r 20 0
op sub blue 255 v
op add g v r
op min g g 255
draw color v g blue 255 0 0
draw rect x y 10 10 0 0
op add x x 10
jump column lessThan x 80
op add y y 10
op mod odd y 20
jump row notEqual odd 0
drawflush display1
draw color 255 200 120 120 0 0
draw poly 40 40 6 y z 0
draw linePoly 40 40 5 y z 0
draw triangle 10 10 70 10 40 y
drawflush display2
jump row lessThan y 80
]],
	},
}

-- Each has as many of the plots, and runs every program.
local PROCESSORS = { "micro-processor", "logic-processor", "hyper-processor" }

local canvas: Canvas.Canvas
local list: any
local displays: { any } = {}
local coolers: { any } = {}
-- What the harness had, to put back.
local before: { batch: any, atlas: any, renderer: any } = { batch = nil, atlas = nil, renderer = nil }
-- How many draws there were in all.
local drawn = 0

-- The processor's program, with its links, as a client configures one.
local function program(code: string, parts: { any }): Canvas.Finish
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
		if build.liquids ~= nil then
			table.insert(coolers, build)
		end
	end
end

local function cool()
	local cryofluid = Vars.content:liquid("cryofluid")
	for _, build in coolers do
		build.liquids:set(cryofluid, build.block.liquidCapacity)
	end
end

local function draw()
	list:begin()
	for _, display in displays do
		display:ensureBuffer()
		display:processCommands()
	end
	list:finish()
	drawn += list.count
end

-- What the displays draw with: the white pixel.
local function atlas(): any
	local made = TextureAtlas.new()
	for _, name in { "error", "white" } do
		made:addRegion(name, Texture.new(name, 1, 1), 0, 0, 1, 1)
	end
	made:setErrorRegion("error")
	return made
end

return table.freeze({
	about = "300 processors at six programs, 200 displays, 50 units that logic flies",
	seed = 1223,
	warm = 60,
	ticks = 240,

	start = function(seed: number): Api.World
		local rand = Rand.new(seed)
		canvas = Canvas.new(SIZE, SIZE)
		table.clear(displays)
		table.clear(coolers)
		-- The last row has no plots.
		canvas:put("sharded", "core-shard", 2, SIZE - 5)
		canvas:put("crux", "core-shard", SIZE - 5, SIZE - 5)
		local units: { { unit: string, team: string, x: number, y: number } } = {}
		for plot = 0, PLOTS - 1 do
			local x, y = plot % ROW * PLOT + 1, plot // ROW * PLOT + 1
			local one = PROGRAMS[plot % #PROGRAMS + 1]
			local parts: { any } = {}
			for _, part in one.parts do
				local put = canvas:put("sharded", part.block, x + part.x, y + part.y, 0, part.finish)
				assert(put, "a plot's part has its room")
				table.insert(parts, canvas.blocks[#canvas.blocks])
			end
			local kind = PROCESSORS[plot // #PROGRAMS % #PROCESSORS + 1]
			local code = string.gsub(one.code, "%%d", tostring(1 + rand:randomInt(100000)))
			assert(canvas:put("sharded", kind, x, y, 0, program(code, parts)), "a plot's processor has its room")
			if one.unit ~= nil then
				table.insert(units, { unit = one.unit, team = "sharded", x = x + 6, y = y + 6 })
			end
			if one.foe ~= nil then
				table.insert(units, { unit = one.foe, team = "crux", x = x + 6, y = y + 6 })
			end
		end

		local world = Api.createWorld({
			map = { width = SIZE, height = SIZE, blocks = canvas.blocks },
			mode = "attack",
			rules = { waves = false, canGameOver = false, disableUnitCap = true },
			planets = { "serpulo" },
			seed = seed,
		})
		before.batch, before.atlas, before.renderer = Core.batch, Core.atlas, Vars.renderer
		list, drawn = DrawList.new(), 0
		Core.batch, Core.atlas = list, atlas()
		Vars.renderer = { drawDisplays = true }
		Vars.headless = false
		canvas:finish()
		cool()
		for _, placed in canvas.blocks do
			if string.find(placed.block, "display", 1, true) then
				table.insert(displays, Vars.world:build(placed.x, placed.y))
			end
		end
		for _, at in units do
			local unit =
				Vars.content:unit(at.unit):spawn(base.teamOf(at.team), at.x * Vars.tilesize, at.y * Vars.tilesize)
			if at.team == "crux" then
				-- A target that stays where it is.
				for _, effect in { "unmoving", "disarmed", "invincible" } do
					unit:apply(StatusEffects[effect], math.huge)
				end
			end
		end
		return world
	end,

	stop = function(world: Api.World)
		Vars.headless = true
		Core.batch, Core.atlas, Vars.renderer = before.batch, before.atlas, before.renderer
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	-- What the displays drew, which isn't in the world's hash: how much in all, and what the list holds.
	hash = function(): string
		return string.format("%x-%08x", drawn, CRC32.of(list.data))
	end,

	act = function(_world: Api.World, tick: number)
		if tick % 60 == 0 then
			cool()
		end
		draw()
	end,
})
