--!strict
-- Rodustry: original file (GPL-3.0).
-- The bases the bench scenarios are made of, as a player builds them: drills along conveyors to a core, factories fed from
-- containers, power, walls and turrets. They are drawn on a Canvas, by their lowest tile.
local Canvas = require("./Canvas")
local Num = require("../src/core/java/Num")
local Rand = require("../src/core/arc/math/Rand")
local Vars: any = require("../src/core/Vars")

local base = {}

type Canvas = Canvas.Canvas
type Rand = Rand.Rand

-- The four ways from a core, by rotation.
local DX, DY = { 1, 0, -1, 0 }, { 0, 1, 0, -1 }

-- Fills a turret or a factory with an item, as far as it takes it.
function base.load(name: string): Canvas.Finish
	return function(build: any)
		local item = Vars.content:item(name)
		while build:acceptItem(build, item) do
			build:handleItem(build, item)
		end
	end
end

function base.stock(items: { [string]: number }): Canvas.Finish
	return function(build: any)
		for _, item in Vars.content:items() do
			local amount = items[item.name]
			if amount ~= nil then
				build.items:add(item, amount)
			end
		end
	end
end

function base.charge(build: any)
	build.power.status = 1
end

-- Puts items on a conveyor. An empty one takes a tile a quarter of a second to fill, so a base would need minutes.
function base.carry(name: string): Canvas.Finish
	return function(build: any)
		build:handleStack(Vars.content:item(name), 2, nil)
	end
end

-- Links itself to what is in reach, as a node that a player puts down does.
function base.link(build: any)
	build:placed()
end

function base.make(name: string): Canvas.Finish
	return function(build: any)
		build:configured(nil, Vars.content:unit(name))
	end
end

function base.unload(name: string): Canvas.Finish
	return function(build: any)
		build:configured(nil, Vars.content:item(name))
	end
end

-- A conveyor of `length` tiles into the core whose middle is at cx, cy, with drills on both sides. `reach` is how far from
-- the middle the core ends. `ore` gets the ground under the drills, two corners.
function base.mine(
	canvas: Canvas,
	team: string,
	cx: number,
	cy: number,
	rotation: number,
	reach: number,
	length: number,
	ore: ((x: number, y: number, x2: number, y2: number) -> ())?
)
	local dx, dy = DX[rotation + 1], DY[rotation + 1]
	for t = reach, reach + length - 1 do
		canvas:put(team, "titanium-conveyor", cx + dx * t, cy + dy * t, (rotation + 2) % 4, base.carry("copper"))
	end
	for _, side in { 1, -2 } do
		local from, to = reach + 2, reach + length - 1
		local ax, ay = cx + dx * from + math.abs(dy) * side, cy + dy * from + math.abs(dx) * side
		local bx, by = cx + dx * to + math.abs(dy) * side, cy + dy * to + math.abs(dx) * side
		local x, y = math.min(ax, bx), math.min(ay, by)
		local x2, y2 = math.max(ax, bx) + math.abs(dy), math.max(ay, by) + math.abs(dx)
		if ore ~= nil then
			ore(x, y, x2, y2)
		end
		for i = 0, (to - from + 1) // 2 - 1 do
			canvas:put(team, "pneumatic-drill", x + math.abs(dx) * i * 2, y + math.abs(dy) * i * 2)
		end
	end
end

-- Items on their way: from a container along a winding conveyor, `height` rows of `width` tiles with a sorter or a gate here
-- and there, into another container, which an unloader empties. It takes height + 4 rows.
function base.belts(canvas: Canvas, team: string, x: number, y: number, width: number, height: number)
	canvas:put(team, "container", x, y, 0, base.stock({ copper = 300, lead = 300, graphite = 300, titanium = 300 }))
	canvas:put(team, "unloader", x, y + 2)
	for row = 0, height - 1 do
		local right = row % 2 == 0
		for i = 0, width - 1 do
			local last = i == width - 1
			local block = "conveyor"
			-- Neither has a config here, and both pass everything on ahead.
			if not last and i > 0 and (i + row * 5) % 11 == 0 then
				block = "inverted-sorter"
			elseif not last and i > 0 and (i + row * 5) % 13 == 0 then
				block = "overflow-gate"
			end
			canvas:put(
				team,
				block,
				if right then x + i else x + width - 1 - i,
				y + 2 + row,
				if last then 1 elseif right then 0 else 2,
				if block == "conveyor" then base.carry("titanium") else nil
			)
		end
	end
	local left = (height - 1) % 2 == 1
	local endX, endY = if left then x else x + width - 2, y + height + 2
	canvas:put(team, "container", endX, endY)
	canvas:put(team, "unloader", if left then endX + 2 else endX - 1, endY)
	canvas:put(team, "item-void", if left then endX + 3 else endX - 2, endY)
end

-- Smelters on both sides of a conveyor, each with a container and an unloader for its sand and coal. `down` is the way the
-- conveyor goes.
function base.smelters(canvas: Canvas, team: string, x: number, y: number, rows: number, down: boolean)
	local full = base.stock({ sand = 300, coal = 300 })
	for row = 0, rows * 3 - 1 do
		canvas:put(team, "conveyor", x + 5, y + row, if down then 3 else 1)
	end
	for row = 0, rows - 1 do
		local ty = y + row * 3
		canvas:put(team, "container", x, ty, 0, full)
		canvas:put(team, "unloader", x + 2, ty)
		canvas:put(team, "silicon-smelter", x + 3, ty)
		canvas:put(team, "silicon-smelter", x + 6, ty)
		canvas:put(team, "unloader", x + 8, ty)
		canvas:put(team, "container", x + 9, ty, 0, full)
	end
end

-- Large solar panels, batteries and the nodes that join them, on `side` by `side` tiles.
function base.power(canvas: Canvas, team: string, x: number, y: number, side: number)
	canvas:put(team, "power-node-large", x + side // 2 - 1, y + side // 2 - 1, 0, base.link)
	canvas:put(team, "battery", x + side // 2 + 1, y + side // 2, 0, base.charge)
	canvas:put(team, "battery", x + side // 2 + 1, y + side // 2 - 1, 0, base.charge)
	for ty = y, y + side - 3, 3 do
		for tx = x, x + side - 3, 3 do
			canvas:put(team, "solar-panel-large", tx, ty)
		end
	end
end

-- What each kind of turret shoots. One that isn't here needs power, or water.
local AMMO: { [string]: string } = {
	duo = "graphite",
	hail = "graphite",
	salvo = "graphite",
	ripple = "graphite",
	cyclone = "metaglass",
	fuse = "titanium",
	scatter = "scrap",
}

local function water(build: any)
	local liquid = Vars.content:liquid("water")
	build.liquids:add(liquid, build.block.liquidCapacity - build.liquids:get(liquid))
end

local function full(block: string): Canvas.Finish?
	local ammo = AMMO[block]
	return if ammo ~= nil then base.load(ammo) elseif block == "wave" then water else nil
end

-- One turret, loaded.
function base.turret(canvas: Canvas, team: string, block: string, x: number, y: number): boolean
	return canvas:put(team, block, x, y, 0, full(block))
end

-- Loads every turret of the canvas again, so that a fight doesn't end for want of ammo.
function base.reload(canvas: Canvas)
	for _, placed in canvas.blocks do
		local load = full(placed.block)
		if load ~= nil then
			local build = Vars.world:tile(placed.x, placed.y).build
			if build ~= nil and build.block.name == placed.block then
				load(build)
			end
		end
	end
end

-- A ring of large walls `far` tiles from the middle at cx, cy, with turrets, menders and nodes inside it.
function base.ring(canvas: Canvas, team: string, cx: number, cy: number, far: number, turrets: { string }, rand: Rand)
	for i = -far, far - 2, 2 do
		for _, at in { -far, far - 2 } do
			canvas:put(team, "titanium-wall-large", cx + i, cy + at)
			canvas:put(team, "titanium-wall-large", cx + at, cy + i)
		end
	end
	local inner = far - 5
	for i = -inner, inner - 3, 4 do
		for side, at in { -far + 2, far - 5 } do
			for _, along in { true, false } do
				local x, y = if along then cx + i else cx + at, if along then cy + at else cy + i
				local pick = turrets[rand:randomInt(#turrets - 1) + 1]
				base.turret(canvas, team, pick, x, y)
				if (i + inner) % 8 == 0 then
					canvas:put(team, "power-node", x + 3, y, 0, base.link)
				elseif side == 1 then
					canvas:put(team, "mender", x + 3, y)
				end
			end
		end
	end
end

-- Tells a unit to go somewhere and fight there, as a player's order does. Positions are world units.
function base.send(unit: any, x: number, y: number)
	local Vec2 = require("../src/core/arc/math/geom/Vec2")
	unit.controller:commandPosition(Vec2.new(Num.f32(x), Num.f32(y)))
end

function base.teamOf(name: string): any
	for _, team in (require("../src/core/game/Team") :: any).all do
		if team.name == name then
			return team
		end
	end
	error(`no team {name}`, 2)
end

return base
