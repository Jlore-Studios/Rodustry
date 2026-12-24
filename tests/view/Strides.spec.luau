--!strict
-- Rodustry: original file (GPL-3.0).
-- A mech's legs, base and soft shadow as one sprite (src/view/Strides): that each cell of a type's sheet has what upstream draws of a mech
-- there, pixel by pixel, that a mech gets the right one, turned as it is, and that it draws itself where a sheet doesn't have its look.
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local LegsComp: any = require("../../src/core/entities/comp/LegsComp")
local Pictures: any = require("../../src/view/Pictures")
local Sheets: any = require("../../src/view/Sheets")
local Strides: any = require("../../src/view/Strides")
local Team: any = require("../../src/core/game/Team")
local Threads: any = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

type Image = { width: number, height: number, pixels: buffer, count: number }
type Rig = { list: any, strides: any, image: Image, read: { [string]: number }, readable: boolean }

local X, Y = 360, 280

-- What stands for a sprite's pixels: another color and another clearness at each, by its name, and nothing beyond a round edge.
local function pixelAt(
	name: string,
	across: number,
	down: number,
	wide: number,
	high: number
): (number, number, number, number)
	local seed = 0
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 251
	end
	local fromX, fromY = (across + 0.5) / wide * 2 - 1, (down + 0.5) / high * 2 - 1
	local far = fromX * fromX + fromY * fromY
	local alpha = if far > 1
		then 0
		elseif string.find(name, "particle") or string.find(name, "shadow") then 200 * (1 - far)
		else 255
	return (seed + across * 7) % 256, (seed * 3 + down * 5) % 256, (across + down + seed) % 256, math.floor(alpha)
end

local function sizeOf(region: any): (number, number)
	return math.max(1, math.round(math.abs(region.u2 - region.u) * region.texture.width)),
		math.max(1, math.round(math.abs(region.v2 - region.v) * region.texture.height))
end

local function world(run: (rig: Rig) -> ())
	local busy = busyworld.new(0, 900, 400)
	local rig: Rig = {
		list = busy.list or Core.batch,
		strides = nil,
		image = { width = 0, height = 0, pixels = buffer.create(0), count = 0 },
		read = {},
		readable = true,
	}
	local time = Time.time
	Threads.setBeside(function(work: () -> ())
		work()
	end)
	local ok, why = pcall(function()
		-- As Pictures.spec has it: the content knows by this what sprites it hasn't found.
		Core.atlas.error = Vars.content:unit("dagger").outlineRegion
		busyworld.look(X, Y, 1)
		Draw.sclField = 1 / 4
		Vars.state.rules.lighting = false
		Draw.reset()
		rig.strides = Strides.new(Sheets.new(function(region: any, ready: (any) -> ())
			local name = region.texture.name
			rig.read[name] = (rig.read[name] or 0) + 1
			if not rig.readable then
				ready(nil)
				return
			end
			local wide, high = sizeOf(region)
			local data = buffer.create(wide * high * 4)
			for down = 0, high - 1 do
				for across = 0, wide - 1 do
					local r, g, b, a = pixelAt(name, across, down, wide, high)
					local at = (down * wide + across) * 4
					buffer.writeu8(data, at, r)
					buffer.writeu8(data, at + 1, g)
					buffer.writeu8(data, at + 2, b)
					buffer.writeu8(data, at + 3, a)
				end
			end
			ready({ data = data, width = wide, height = high })
		end, function(width: number, height: number, pixels: buffer, ready: (any) -> ())
			local image = rig.image
			image.width, image.height, image.pixels = width, height, pixels
			image.count += 1
			ready({ Size = { X = width, Y = height } })
		end))
		rig.list.pictures = Pictures.new()
		rig.list.pictures.strides = rig.strides
		run(rig)
	end)
	Time.time = time
	Threads.setBeside(nil)
	busy.close()
	if not ok then
		error(why, 0)
	end
end

-- Draws units in one picture, as Renderer.drawEntity does.
local function drawAll(rig: Rig, units: { any })
	local list, was = rig.list, Core.batch
	rig.strides:begin()
	Core.batch = list
	list:begin()
	list:setSort(true)
	for _, unit in units do
		if list:own(unit) then
			unit:draw()
			list:own(nil)
		end
	end
	Draw.reset()
	Draw.flush()
	list:setSort(false)
	list:finish()
	Core.batch = was
end

local function draw(rig: Rig, unit: any)
	drawAll(rig, { unit })
end

-- Draws it until its type has a sheet. Whether it got one.
local function warm(rig: Rig, unit: any): boolean
	local before = rig.image.count
	for _ = 1, 100 do
		draw(rig, unit)
	end
	return rig.image.count == before + 1
end

-- What the list has: how many sprites of a texture, those in pictures too, and the cells of a sheet.
local function shown(rig: Rig): ({ [string]: number }, { number })
	local counts: { [string]: number }, cells = {}, {}
	local function count(list: any, i: number)
		local source = list:source(i)
		if source ~= nil and source.name ~= nil then
			counts[source.name] = (counts[source.name] or 0) + 1
		end
	end
	local list = rig.list
	for i = 0, list.count - 1 do
		if list:kind(i) == list.PICTURE then
			local picture = list:source(i)
			for n = 0, picture.count - 1 do
				count(picture, n)
			end
		else
			count(list, i)
			local source = list:source(i)
			if source ~= nil and source.name == "\0stride" then
				table.insert(cells, i)
			end
		end
	end
	return counts, cells
end

local function mechs(): { any }
	local out = {}
	for _, kind in Vars.content:units() do
		local sample = kind:create(Team.sharded)
		if sample.components.MechComp then
			table.insert(out, kind)
		end
	end
	return out
end

-- The color of a point of what a mech draws under its body, by its list of sprites: each looked up on its own and put over the last.
-- It shares nothing with what paints the sheets.
local function pointOf(list: any, x: number, y: number): (number, number, number, number)
	local r, g, b, a = 0, 0, 0, 0
	for i = 0, list.count - 1 do
		-- Of a sprite and of a quad, which are both rectangles, turned.
		local bottomX, bottomY = list:corner(i, 0)
		local leftX, topY, color, u, v = list:corner(i, 1)
		local rightX, rightY = list:corner(i, 2)
		local _, _, _, u2, v2 = list:corner(i, 3)
		local function along(toX: number, toY: number): number
			local far = (toX - leftX) ^ 2 + (toY - topY) ^ 2
			return ((x - leftX) * (toX - leftX) + (y - topY) * (toY - topY)) / far
		end
		local across, down = along(rightX, rightY), along(bottomX, bottomY)
		if across < 0 or across >= 1 or down < 0 or down >= 1 then
			continue
		end
		local wide, high = sizeOf({ texture = list:source(i), u = u, v = v, u2 = u2, v2 = v2 })
		local sr, sg, sb, sa =
			pixelAt(list:source(i).name, math.floor(across * wide), math.floor(down * high), wide, high)
		local cr, cg, cb, ca = list.components(color)
		local mr, mg, mb, ma = list.components(list:mixColor(i))
		local mixed, alpha = math.min(1, ma / 254), sa / 255 * math.min(1, ca / 254)
		sr = sr * cr / 255 * (1 - mixed) + mr * mixed
		sg = sg * cg / 255 * (1 - mixed) + mg * mixed
		sb = sb * cb / 255 * (1 - mixed) + mb * mixed
		local out = alpha + a * (1 - alpha)
		if out > 0 then
			r = (sr * alpha + r * a * (1 - alpha)) / out
			g = (sg * alpha + g * a * (1 - alpha)) / out
			b = (sb * alpha + b * a * (1 - alpha)) / out
		end
		a = out
	end
	return r, g, b, a * 255
end

return keep({ Core, Vars, Draw }, {
	["each mech's sheet has what upstream draws of it, at every step"] = function()
		world(function(rig)
			local with, without = {}, {}
			for _, kind in mechs() do
				local unit = kind:spawn(Team.sharded, X, Y)
				unit.baseRotation, unit.rotation = 90, 90
				if not warm(rig, unit) then
					table.insert(without, kind.name)
					unit:remove()
					continue
				end
				table.insert(with, kind.name)
				local image, side = rig.image, rig.strides.kinds[kind].sheet.reach * 8
				local inRow = image.width // side
				assert.truthy(
					image.width <= 1024 and image.height <= 1024,
					`{kind.name}: {image.width} by {image.height}`
				)
				local worst, off, points = "", 0, 0
				for step = 0, Strides.STEPS - 1, 5 do
					unit.hitTime = 0
					unit.walkTime = (step + 0.5) / Strides.STEPS * kind.mechStride * 4
					local list, was = rig.list, Core.batch
					Core.batch = list
					list:begin()
					kind:drawMech(unit)
					local sway = kind:sway(unit, require("../../src/core/arc/math/geom/Vec2").new() :: any)
					kind:drawUnitSoftShadow(X + sway.x, Y + sway.y, 90, 1)
					list:finish()
					Core.batch = was
					local left, top = step % inRow * side, step // inRow * side
					for down = 1, side - 2, 3 do
						for across = 1, side - 2, 3 do
							local r, g, b, a =
								pointOf(list, X + (across + 0.5 - side / 2) / 4, Y + (side / 2 - down - 0.5) / 4)
							local at = ((top + down) * image.width + left + across) * 4
							local function byte(n: number): number
								return buffer.readu8(image.pixels, at + n)
							end
							points += 1
							if
								math.abs(byte(3) - a) > 3
								or (
									a > 40
									and math.max(
											math.abs(byte(0) - r),
											math.abs(byte(1) - g),
											math.abs(byte(2) - b)
										)
										> 6
								)
							then
								off += 1
								worst =
									`step {step} at {across}, {down}: {byte(0)} {byte(1)} {byte(2)} {byte(3)}, not {r} {g} {b} {a}`
							end
						end
					end
				end
				-- A point on the border of two pixels may be of either.
				if off > points * 0.005 then
					error(`{kind.name}: {off} of {points} points. {worst}`, 0)
				end
				unit:remove()
			end
			assert.equal(with, { "dagger", "mace", "fortress", "nova", "pulsar", "crawler" })
			-- The first two are too large, and of the others nothing is kept: a force field and a repair beam draw in their own way (Pictures).
			assert.equal(without, { "scepter", "reign", "quasar", "vela" })
		end)
	end,

	["an insect's sheet has what upstream draws of one that walks straight on, all the way around"] = function()
		world(function(rig)
			local with, without = {}, {}
			for _, kind in Vars.content:units() do
				if not kind:create(Team.sharded).components.LegsComp or kind.internal then
					continue
				end
				local units = {}
				for i = 1, Strides.MANY do
					units[i] = kind:spawn(Team.sharded, X + i, Y)
				end
				local before = rig.image.count
				for _ = 1, 40 do
					drawAll(rig, units)
				end
				for i = 2, #units do
					units[i]:remove()
				end
				local unit = units[1]
				if rig.image.count == before then
					table.insert(without, kind.name)
					unit:remove()
					continue
				end
				table.insert(with, kind.name)
				local image, its = rig.image, rig.strides.kinds[kind]
				local side = image.width * (its.sheet.regions[1].u2 - its.sheet.regions[1].u)
				local inRow, sharp = math.round(image.width / side), side / 2 / its.sheet.reach
				side = math.round(side)
				assert.truthy(image.width <= 1024 and image.height <= 1024, `{image.width} by {image.height}`)
				-- One of the world's walks as straight and as fast, in parts of a cell.
				local PARTS = 4
				local far = its.period / Strides.STEPS / PARTS
				unit.baseRotation, unit.rotation = 90, 90
				unit.hitTime = 0
				local delta, worst, off, points = Time.delta, "", 0, 0
				unit.totalLength = 0
				for n = 1, 6 * Strides.STEPS * PARTS do
					unit.y += far
					unit.deltaX, unit.deltaY = 0, far
					unit.vel:set(0, kind.speed)
					Time.delta = far / kind.speed
					LegsComp.update(unit)
					Time.delta = delta
					unit.disarmed = true
					local step = math.floor(unit.totalLength % its.period / its.period * Strides.STEPS)
					if n <= 5 * Strides.STEPS * PARTS or n % PARTS ~= PARTS / 2 or step % 5 ~= 0 then
						continue
					end
					for _, leg in unit.legs do
						-- The shadow of a lifted foot isn't there.
						leg.moving = false
					end
					local list, was = rig.list, Core.batch
					Core.batch = list
					list:begin()
					kind:drawLegs(unit)
					kind:drawUnitSoftShadow(unit.x, unit.y, 90, 1)
					list:finish()
					Core.batch = was
					local left, top = step % inRow * side, step // inRow * side
					for down = 2, side - 3, 3 do
						for across = 2, side - 3, 3 do
							local all, r, g, b = 0, 0, 0, 0
							for part = 0, 3 do
								local pr, pg, pb, pa = pointOf(
									list,
									unit.x + (across + 0.25 + part % 2 / 2 - side / 2) / sharp,
									unit.y + (side / 2 - down - 0.25 - part // 2 / 2) / sharp
								)
								all, r, g, b = all + pa / 4, r + pr * pa / 4, g + pg * pa / 4, b + pb * pa / 4
							end
							local at = ((top + down) * image.width + left + across) * 4
							local function apart(byte: number, want: number): number
								return math.abs(buffer.readu8(image.pixels, at + byte) - want)
							end
							points += 1
							if
								apart(3, all) > 40
								or all > 100
									and math.max(apart(0, r / all), apart(1, g / all), apart(2, b / all)) > 40
							then
								off += 1
								worst = `step {step} at {across}, {down}`
							end
						end
					end
				end
				if off > points * 0.03 then
					error(`{kind.name}: {off} of {points} points. {worst}`, 0)
				end
				unit:remove()
			end
			assert.equal(with, { "corvus", "atrax", "spiroct", "merui" })
			-- The first two and collaris are too large, and of the others more is drawn than what is kept (Pictures).
			assert.equal(without, { "arkyid", "toxopid", "cleroi", "anthicus", "tecta", "collaris" })
		end)
	end,

	["a mech is one sprite under its body, for its step and turned as it is, and its shadow isn't there twice"] = function()
		world(function(rig)
			local kind = Vars.content:unit("dagger")
			local unit = kind:spawn(Team.sharded, X, Y)
			assert.truthy(warm(rig, unit))
			local seen: { [number]: boolean } = {}
			for step = 0, Strides.STEPS - 1 do
				-- Some rounds later it is the same.
				unit.walkTime = ((step + 0.5) / Strides.STEPS + step) * kind.mechStride * 4
				unit.baseRotation, unit.x = step * 11, X + step
				draw(rig, unit)
				local counts, cells = shown(rig)
				assert.equal(#cells, 1)
				assert.equal(counts[kind.legRegion.texture.name], nil)
				assert.equal(counts[kind.baseRegion.texture.name], nil)
				assert.equal(counts[kind.softShadowRegion.texture.name], nil)
				assert.equal(counts[kind.region.texture.name], 1)
				local list = rig.list
				local x, y, width, height, rotation = list:rect(cells[1])
				assert.near(x, unit.x, 1e-3)
				assert.near(y, unit.y, 1e-3)
				assert.equal(width, height)
				assert.near((rotation + 90) % 360, unit.baseRotation, 1e-3)
				local u, v = list:uv(cells[1])
				assert.equal(math.round(u * 8) + math.round(v * 4) * 8, step)
				seen[step] = true
				-- It is on the layer of its legs.
				assert.near(list:layer(cells[1]), kind:bodyLayer(unit) - 0.02, 1e-4)
			end
			assert.equal(rig.image.count, 1)
		end)
	end,

	["many insects of a type have the sheet's legs, and few their own"] = function()
		world(function(rig)
			local kind = Vars.content:unit("atrax")
			local units: { any } = {}
			local function have(count: number)
				while #units > count do
					table.remove(units):remove()
				end
				while #units < count do
					table.insert(units, (kind:spawn(Team.sharded, X + #units * 9, Y)))
				end
			end
			-- How many cells there are, feet, and soft shadows, once it has settled.
			local function shows(count: number): (number, number, number)
				have(count)
				-- A new one draws itself at first, and is counted from then on.
				for _ = 1, 5 do
					drawAll(rig, units)
				end
				local counts, cells = shown(rig)
				return #cells,
					counts[kind.footRegion.texture.name] or 0,
					counts[kind.softShadowRegion.texture.name] or 0
			end
			local many, few = Strides.MANY, Strides.FEW
			assert.truthy(few < many)
			have(many)
			for _ = 1, 40 do
				drawAll(rig, units)
			end
			assert.equal(rig.image.count, 1)
			assert.equal({ shows(many) }, { many, 0, 0 })
			assert.equal({ shows(few) }, { few, 0, 0 }, "those that have it keep it for a while")
			local cells, feet = shows(few - 1)
			assert.equal(cells, 0)
			assert.truthy(feet >= (few - 1) * kind.legCount)
			assert.equal(shows(many - 1), 0, "and don't get it again at once")
			assert.equal(shows(many), many)
			-- It is for how far each has walked, and turned as it is.
			for i, unit in units do
				unit.totalLength = (i + 0.5) / Strides.STEPS * 15.75 + 15.75 * i
				unit.baseRotation = i * 30
				unit.drownTime = 0
			end
			drawAll(rig, units)
			local list = rig.list
			local _, at = shown(rig)
			for i, unit in units do
				local x, y, _, _, rotation = list:rect(at[i])
				local u, v = list:uv(at[i])
				assert.near(x, unit.x, 1e-3)
				assert.near(y, unit.y, 1e-3)
				assert.near((rotation + 90) % 360, unit.baseRotation, 1e-3)
				local regions = rig.strides.kinds[kind].sheet.regions
				assert.equal({ u, v }, { regions[i + 1].u, regions[i + 1].v })
			end
			-- One that drowns shows it with its legs.
			units[1].drownTime = 0.3
			drawAll(rig, units)
			_, at = shown(rig)
			assert.equal(#at, many - 1)
			-- After a time without any in the picture they are few.
			units[1].drownTime = 0
			drawAll(rig, {})
			drawAll(rig, {})
			drawAll(rig, units)
			_, at = shown(rig)
			assert.equal(#at, 0)
		end)
	end,

	["one that hovers, drowns or wades draws itself, with its shadow"] = function()
		world(function(rig)
			local kind = Vars.content:unit("nova")
			local unit = kind:spawn(Team.sharded, X, Y)
			assert.truthy(warm(rig, unit))
			local function legs(): (number, number, number)
				for _ = 1, 3 do
					draw(rig, unit)
				end
				local counts, cells = shown(rig)
				return #cells, counts[kind.legRegion.texture.name] or 0, counts[kind.softShadowRegion.texture.name] or 0
			end
			assert.equal({ legs() }, { 1, 0, 0 })
			unit.elevation = 0.3
			assert.equal({ legs() }, { 0, 2, 1 })
			unit.elevation = 0
			assert.equal({ legs() }, { 1, 0, 0 })
			unit.drownTime = 0.2
			assert.equal({ legs() }, { 0, 2, 1 })
			unit.drownTime = 0
			assert.equal({ legs() }, { 1, 0, 0 })
			local floor = unit:floorOn()
			unit:tileOn():setFloor(Vars.content:block("shallow-water"):asFloor())
			assert.equal({ legs() }, { 0, 2, 1 })
			unit:tileOn():setFloor(floor)
			assert.equal({ legs() }, { 1, 0, 0 })
		end)
	end,

	["its legs are where they are now when it draws itself again, however long it hadn't"] = function()
		world(function(rig)
			local kind = Vars.content:unit("dagger")
			local unit = kind:spawn(Team.sharded, X, Y)
			-- What its legs' sprites are, those in pictures at their place.
			local function legs(): { number }
				local out: { number } = {}
				local list = rig.list
				local function add(from: any, i: number, x: number, y: number, turn: number)
					local source = from:source(i)
					if source ~= nil and source.name == kind.legRegion.texture.name then
						local atX, atY, width, height, rotation = from:rect(i)
						local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
						for _, number in
							{
								x + atX * cos - atY * sin,
								y + atX * sin + atY * cos,
								width,
								height,
								(rotation + turn) % 360,
							}
						do
							table.insert(out, math.round(number * 100) / 100)
						end
					end
				end
				for i = 0, list.count - 1 do
					if list:kind(i) == list.PICTURE then
						local x, y, _, _, turn = list:rect(i)
						local picture = list:source(i)
						for n = 0, picture.count - 1 do
							add(picture, n, x, y, turn)
						end
					else
						add(list, i, 0, 0, 0)
					end
				end
				return out
			end
			unit.walkTime = 2
			assert.truthy(warm(rig, unit))
			for turn = 1, 5 do
				for _ = 1, 4 do
					unit.walkTime += turn * 3
					unit.baseRotation += 20
					unit.x += 1
					draw(rig, unit)
				end
				assert.equal(legs(), {})
				unit.elevation = 0.001
				draw(rig, unit)
				local kept = legs()
				rig.list.pictures.strides = nil
				unit.pictured = nil
				rig.list.pictures = Pictures.new()
				draw(rig, unit)
				assert.equal(#kept, 10)
				assert.equal(kept, legs())
				rig.list.pictures.strides = rig.strides
				unit.elevation = 0
				draw(rig, unit)
			end
		end)
	end,

	["a type that is another than its sheet has a new one"] = function()
		world(function(rig)
			local kind = Vars.content:unit("dagger")
			local unit = kind:spawn(Team.sharded, X, Y)
			assert.truthy(warm(rig, unit))
			for field, value in
				{
					mechStride = kind.mechStride * 2,
					mechSideSway = 3,
					mechFrontSway = 3,
					softShadowScl = 0.5,
					legRegion = Vars.content:unit("mace").legRegion,
					baseRegion = Vars.content:unit("mace").baseRegion,
				} :: { [string]: any }
			do
				local was = kind[field]
				kind[field] = value
				unit.walkTime = 3
				draw(rig, unit)
				local _, cells = shown(rig)
				local again = warm(rig, unit)
				kind[field] = was
				assert.equal(#cells, 0, field)
				assert.truthy(
					rig.strides.sheets.pixels <= rig.image.width * rig.image.height,
					"what a sheet had isn't given back"
				)
				assert.truthy(again, field)
				assert.truthy(warm(rig, unit), field)
			end
		end)
	end,

	["without the pixels of its sprites it draws itself, and they are asked for once"] = function()
		world(function(rig)
			rig.readable = false
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, X, Y)
			assert.equal(warm(rig, unit), false)
			assert.equal(warm(rig, unit), false)
			local _, cells = shown(rig)
			assert.equal(#cells, 0)
			for name, count in rig.read do
				assert.equal(count, 1, name)
			end
		end)
	end,
})
