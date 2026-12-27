--!strict
-- Rodustry: original file (GPL-3.0).
-- The units of a crowd that is too large for a client, each as one sprite (src/view/Wholes): how far that is from what upstream draws at most, that
-- those which have something else to show draw themselves, and that all is as ever once it is over.
local Bodies: any = require("../../src/view/Bodies")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Herd: any = require("../../roblox/client/render/Herd")
local Pictures: any = require("../../src/view/Pictures")
local Rand: any = require("../../src/core/arc/math/Rand")
local Reach: any = require("../../src/view/Reach")
local Rough: any = require("../../src/view/Rough")
local Strides: any = require("../../src/view/Strides")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local Wholes: any = require("../../src/view/Wholes")
local assert = require("../assert")
local keep = require("../keep")
local sheetworld = require("./sheetworld")
local shows = require("./shows")

type Rig = shows.Rig

local X, Y = sheetworld.X, sheetworld.Y
local STEPS, TURNS = Wholes.STEPS, Wholes.TURNS
-- How far a sprite may be from its unit: shows has 4 pixels to a unit.
local FAR = Herd.STILL / 4

local function list(sheets: any): any
	local one = DrawList.new()
	one.pictures = Pictures.new()
	one.pictures.strides, one.pictures.bodies = Strides.new(sheets), Bodies.new(sheets)
	one.pictures.wholes = Wholes.new(sheets)
	one.filed = true
	return one
end

local function world(run: (rough: Rig, plain: Rig, sheets: any) -> ())
	local on, always, step = Wholes.on, Wholes.always, Wholes.STEP
	local ok, why = pcall(sheetworld.world, function(sheets: any)
		Rough.reset()
		Wholes.on = false
		local all = sheets.strides.sheets
		local plain = list(all)
		plain.pictures.wholes = nil
		run(shows.rig(list(all), false), shows.rig(plain, false), all)
	end)
	Wholes.on, Wholes.always, Wholes.STEP = on, always, step
	Rough.reset()
	if not ok then
		error(why, 0)
	end
end

local function draw(one: Rig, units: { any })
	local pictures = one.list.pictures
	pictures.strides:begin()
	pictures.bodies:begin()
	if pictures.wholes ~= nil then
		pictures.wholes:begin()
	end
	shows.frame(one, units)
end

local function spawn(name: string, count: number): { any }
	local kind, units = Vars.content:unit(name), {}
	for i = 1, count do
		local unit = kind:spawn(Team.crux, X + i % 13 * 9 - 60, Y + i % 3 * 7 + i // 13 * 25)
		unit.elevation = if kind.flying then 1 else 0
		units[i] = unit
	end
	return units
end

local function remove(units: { any })
	for _, unit in units do
		unit:remove()
	end
end

-- The sprite that a unit is, and its shadow, or nil if it draws itself.
local function spriteOf(one: Rig, unit: any): (any, any)
	local herd, found, shade = one.sprites.herd, nil, nil
	if herd ~= nil then
		for _, pen in herd.order do
			local slot = pen.of[unit]
			if slot ~= nil and slot.sprite.shown then
				if herd.pens[pen.look.object] == pen then
					found = slot.sprite
				else
					shade = slot.sprite
				end
			end
		end
	end
	return found, shade
end

local function whole(one: Rig, units: { any }): number
	local count = 0
	for _, unit in units do
		count += if spriteOf(one, unit) ~= nil then 1 else 0
	end
	return count
end

-- Has a crowd drawn until its sheets are there, with all of it gone over.
local function settle(one: Rig, units: { any })
	Wholes.on, Wholes.always, Wholes.STEP = true, true, 1
	for _ = 1, 60 do
		draw(one, units)
	end
end

local function turned(a: number, b: number, round: number?): number
	local all = round or 360
	return math.abs((a - b + all / 2) % all - all / 2)
end

return keep({ Core, Vars, DrawList, Draw, Reach, Rough, Wholes }, {
	["a unit is one sprite, where it is and turned as it is, its legs and its step nearly so"] = function()
		world(function(rough)
			local rand = Rand.new(7)
			for _, name in { "dagger", "mace", "nova", "fortress", "atrax" } do
				local span = if name == "atrax" then 360 else 180
				local units = spawn(name, 12)
				settle(rough, units)
				assert.equal(whole(rough, units), 12, name)
				local its = rough.list.pictures.wholes.kinds[units[1].type][Team.crux]
				assert.equal(its.span, span)
				local regions, numbers = its.sheet.regions, {}
				for n, region in regions do
					numbers[`{region.u} {region.v}`] = n - 1
				end
				local period = rough.list.pictures.strides.kinds[units[1].type].period
				for _ = 1, 60 do
					for _, unit in units do
						unit.x += rand:range(0.4)
						unit.y += rand:range(0.4)
						unit.rotation = (unit.rotation + rand:range(20)) % 360
						unit.baseRotation = (unit.baseRotation + rand:range(20)) % 360
						if unit.walkTime ~= nil then
							unit.walkTime += rand:random(9)
						else
							unit.totalLength += rand:random(2)
						end
					end
					draw(rough, units)
					for _, unit in units do
						local sprite = spriteOf(rough, unit)
						assert.truthy(math.abs(sprite.x - unit.x) <= FAR + 1e-6, name)
						assert.truthy(math.abs(sprite.y - unit.y) <= FAR + 1e-6, name)
						assert.truthy(turned(sprite.rotation, unit.rotation - 90) <= Herd.STILL_TURN + 1e-6, name)
						local n = numbers[`{sprite.u} {sprite.v}`]
						-- How the legs in the cell are turned from the body.
						local off = n // STEPS * span / TURNS
						assert.truthy(
							turned(off, unit.rotation - unit.baseRotation, span) <= span / TURNS / 2 + 1e-6,
							`{name} {off} {unit.rotation - unit.baseRotation}`
						)
						local walked = if unit.walkTime ~= nil then unit.walkTime else unit.totalLength
						local part = (n % STEPS + 0.5) / STEPS
						assert.truthy(turned(part, walked / period, 1) <= 0.5 / STEPS + 1e-6, name)
					end
				end
				remove(units)
			end
		end)
	end,

	["a cell has what upstream draws of such a unit"] = function()
		world(function(rough, _plain, sheets)
			for _, name in { "dagger", "mace", "nova", "fortress", "horizon", "zenith" } do
				local units = spawn(name, 12)
				settle(rough, units)
				local unit = units[1]
				local kind = unit.type
				local its = rough.list.pictures.wholes.kinds[kind][Team.crux]
				local strides = rough.list.pictures.strides.kinds[kind]
				local agree, all = 0, 0
				for _, cell in if kind.flying then { 0 } else { 0, 11, 3 * STEPS + 5, 5 * STEPS + 2 } do
					unit.x, unit.y, unit.rotation = X, Y, 90
					if not kind.flying then
						unit.baseRotation = 90 - cell // STEPS * its.span / TURNS
						unit.walkTime = (cell % STEPS + 0.5) / STEPS * strides.period
					end
					-- By itself, without anything that keeps pictures.
					local own, was, time = DrawList.new(), Core.batch, Time.time
					Core.batch, Time.time = own, 0
					own:begin()
					own:setSort(true)
					unit:draw()
					Draw.flush()
					own:setSort(false)
					own:finish()
					Core.batch, Time.time = was, time
					local region = its.sheet.regions[cell + 1]
					local one = DrawList.new()
					one:draw(
						region,
						X - its.sheet.reach,
						Y - its.sheet.reach,
						0,
						0,
						its.sheet.reach * 2,
						its.sheet.reach * 2,
						0
					)
					for dx = -its.sheet.reach + 0.6, its.sheet.reach - 0.6, 0.7 do
						for dy = -its.sheet.reach + 0.6, its.sheet.reach - 0.6, 0.7 do
							local _, _, _, solid = sheetworld.pointOf(own, X + dx, Y + dy)
							local _, _, _, a = sheetworld.pointOf(one, X + dx, Y + dy)
							-- What isn't solid is a shadow, which is fainter.
							all += 1
							agree += if (solid > 230) == (a > 230) then 1 else 0
						end
					end
				end
				assert.truthy(agree / all > 0.95, `{name}: {agree} of {all}`)
				remove(units)
				sheets.pixels = 0
			end
		end)
	end,

	["one that flies has a sprite and its shadow, but over nothing none"] = function()
		world(function(rough)
			local rand = Rand.new(13)
			for _, name in { "flare", "horizon", "zenith", "poly" } do
				local units = spawn(name, 12)
				settle(rough, units)
				assert.equal(whole(rough, units), 12, name)
				local kind = units[1].type
				for _ = 1, 40 do
					for _, unit in units do
						unit.x += rand:range(1)
						unit.y += rand:range(1)
						unit.rotation = (unit.rotation + rand:range(12)) % 360
					end
					draw(rough, units)
					for _, unit in units do
						local sprite, shade = spriteOf(rough, unit)
						assert.truthy(
							math.abs(sprite.x - unit.x) <= FAR + 1e-6 and math.abs(sprite.y - unit.y) <= FAR + 1e-6
						)
						assert.truthy(turned(sprite.rotation, unit.rotation - 90) <= Herd.STILL_TURN + 1e-6)
						assert.truthy(math.abs(shade.x + 12 * kind.shadowElevationScl - unit.x) <= FAR * 3 + 1e-6)
						assert.truthy(math.abs(shade.y + 13 * kind.shadowElevationScl - unit.y) <= FAR * 3 + 1e-6)
						assert.truthy(turned(shade.rotation, unit.rotation - 90) <= Herd.STILL_TURN * 3 + 1e-6)
						assert.truthy(shade.level < sprite.level)
					end
				end
				local tiles = Vars.world.tiles
				local floor = tiles:get(0, 0).floorField
				local e = kind.shadowElevationScl
				local tile = Vars.world:tileWorld(units[3].x - 12 * e, units[3].y - 13 * e)
				local was = tile.floorField
				tile.floorField = setmetatable({ canShadow = false }, { __index = floor }) :: any
				draw(rough, units)
				local sprite, shade = spriteOf(rough, units[3])
				tile.floorField = was
				assert.truthy(sprite ~= nil and shade == nil, name)
				remove(units)
			end
		end)
	end,

	["all is darker the more it is hurt, and a hit is seen at once"] = function()
		world(function(rough)
			local units = spawn("dagger", 12)
			settle(rough, units)
			local before = 2
			for _, health in { 1, 0.9, 0.6, 0.4, 0.1 } do
				units[4].health = units[4].maxHealth * health
				draw(rough, units)
				local bright = spriteOf(rough, units[4]).r
				assert.truthy(bright < before, tostring(health))
				before = bright
				assert.equal(spriteOf(rough, units[5]).r, 1)
			end
			assert.truthy(before > 0.5)
			local count = #rough.backend.visible()
			units[4].hitTime = 1
			draw(rough, units)
			assert.equal(#rough.backend.visible(), count + 1)
			local lit, top = spriteOf(rough, units[4]), nil :: any
			for _, sprite in rough.backend.visible() do
				if sprite.x == units[4].x and sprite.y == units[4].y and sprite ~= lit then
					top = sprite
				end
			end
			-- It lies over all of them.
			assert.truthy(top ~= nil and top.level > lit.level)
			for _, unit in units do
				assert.truthy(top.level > spriteOf(rough, unit).level)
			end
			remove(units)
		end)
	end,

	["one with something else to show draws itself"] = function()
		world(function(rough)
			for _, name in { "nova", "zenith" } do
				local units = spawn(name, 12)
				settle(rough, units)
				local unit = units[2]
				local flies = unit.type.flying
				local odd: { [string]: { any } } = {
					shieldAlpha = { 1, 0 },
					itemTime = { 1, 0 },
					elevation = { 0.7, if flies then 1 else 0 },
					drownTime = { 0.4, 0 },
					controller = {
						{ components = { PlayerComp = true }, team = unit.team, unit = unit, name = "one" },
						unit.controller,
					},
				}
				if flies then
					odd.hitTime = { 1, 0 }
				end
				for field, values in odd do
					unit[field] = values[1]
					draw(rough, units)
					assert.equal(
						{ spriteOf(rough, unit), whole(rough, units) },
						{ nil, 11 } :: { any },
						`{name} {field}`
					)
					unit[field] = values[2]
					draw(rough, units)
					assert.equal(whole(rough, units), 12, `{name} {field}`)
				end
				remove(units)
			end
		end)
	end,

	["they go over a few at a time, and once it is over all are as ever, to the bit"] = function()
		world(function(rough, plain)
			for _, name in { "dagger", "horizon" } do
				local units = spawn(name, 32)
				for _, unit in units do
					unit.shadowAlpha = 1
				end
				Wholes.on, Wholes.always = true, false
				Wholes.STEP = 1 / 16
				for _ = 1, 40 do
					draw(plain, units)
					draw(rough, units)
				end
				assert.equal(shows.differ(plain, rough), nil, "nothing is late")
				Rough.now = true
				local most, last, pictures = 0, 0, 0
				while last < 32 and pictures < 60 do
					draw(rough, units)
					local now = whole(rough, units)
					assert.truthy(now >= last)
					most, last, pictures = math.max(most, now - last), now, pictures + 1
				end
				assert.equal(last, 32)
				-- Two of 32 have each sixteenth.
				assert.equal(most, 2)
				Rough.now = false
				for _ = 1, 16 do
					draw(rough, units)
					local now = whole(rough, units)
					assert.truthy(now <= last and last - now <= 2)
					last = now
				end
				for _, unit in units do
					-- Whose shadow's alpha didn't go on meanwhile.
					unit.shadowAlpha, unit.pictured = 1, nil
				end
				draw(plain, units)
				for _, unit in units do
					unit.shadowAlpha, unit.pictured = 1, nil
				end
				draw(rough, units)
				assert.equal(shows.differ(plain, rough), nil, name)
				remove(units)
			end
		end)
	end,

	["another color of its team has the sheet painted anew, and nothing shows the old one"] = function()
		world(function(rough)
			for _, name in { "dagger", "horizon" } do
				local units = spawn(name, 12)
				settle(rough, units)
				local its = rough.list.pictures.wholes.kinds[units[1].type][Team.crux]
				local object = its.sheet.regions[1].texture.object
				local color = Team.crux.color:cpy()
				Team.crux.color.g = 1 - Team.crux.color.g
				local ok, why = pcall(function()
					draw(rough, units)
					for _, sprite in rough.backend.visible() do
						assert.truthy(sprite.look.object ~= object, "the old sheet")
					end
					settle(rough, units)
					assert.equal(whole(rough, units), 12)
					for _, sprite in rough.backend.visible() do
						assert.truthy(sprite.look.object ~= object, "the old sheet, later")
					end
				end)
				Team.crux.color:set(color)
				remove(units)
				if not ok then
					error(why, 0)
				end
			end
		end)
	end,

	["between two pictures each goes along, and is never further off than it may be"] = function()
		world(function(rough)
			for _, name in { "dagger", "horizon" } do
				local units = spawn(name, 12)
				settle(rough, units)
				local rand = Rand.new(17)
				for turn = 1, 120 do
					for _, unit in units do
						unit.x += rand:random(0.4)
						unit.y += rand:range(0.2)
					end
					if turn % 4 == 0 then
						units[1].hitTime = if units[1].type.flying then 0 else 1
						draw(rough, units)
					else
						local xs, ys, was = {}, {}, rough.backend.calls.moved
						for n = 1, rough.list.owned do
							local unit = rough.sprites.entities[n]
							xs[n], ys[n] = unit.x, unit.y
						end
						rough.sprites:glide(xs, ys)
						assert.truthy(rough.backend.calls.moved - was < 24)
					end
					for _, unit in units do
						local sprite = spriteOf(rough, unit)
						assert.truthy(
							math.abs(sprite.x - unit.x) <= FAR + 1e-6 and math.abs(sprite.y - unit.y) <= FAR + 1e-6
						)
					end
				end
				remove(units)
			end
		end)
	end,

	["what a picture has of a crowd is counted over all of it, however often it is flushed"] = function()
		world(function(rough)
			for name, each in { dagger = 1, horizon = 2 } :: { [string]: number } do
				local units = spawn(name, 12)
				for _ = 1, 40 do
					draw(rough, units)
				end
				-- The renderer flushes at the end of some of its steps, and at that of the picture.
				rough.list.pictures:spread(rough.list)
				rough.list.pictures.wholes:begin()
				assert.equal(Rough.units, 12 * each, name)
				remove(units)
				rough.list.pictures.wholes:begin()
				assert.equal(Rough.units, 0, name)
			end
		end)
	end,

	["the sheets are there by the time that a crowd is late, and nothing shows them before"] = function()
		world(function(rough, plain)
			for _, name in { "dagger", "horizon" } do
				local units = spawn(name, 12)
				for _, unit in units do
					unit.shadowAlpha = 1
				end
				Wholes.on, Rough.now, Rough.soon = true, false, true
				for _ = 1, 40 do
					draw(plain, units)
					draw(rough, units)
				end
				local its = rough.list.pictures.wholes.kinds[units[1].type][Team.crux]
				assert.truthy(its.sheet ~= nil, name)
				assert.equal({ whole(rough, units), shows.differ(plain, rough) }, { 0, nil } :: { any }, name)
				Rough.now = true
				Wholes.STEP = 1
				draw(rough, units)
				assert.equal(whole(rough, units), 12, name)
				Rough.now = false
				draw(rough, units)
				remove(units)
			end
		end)
	end,

	["without room for it a sheet isn't asked for again and again before it is needed"] = function()
		world(function(rough, _plain, sheets)
			local units = spawn("dagger", 12)
			Wholes.on, Rough.soon = true, true
			local asked, bake = 0, sheets.bake
			sheets.bake = function(own: any, cells: any, furthest: any, name: string, ...: any)
				if name == "\0whole" then
					asked += 1
				end
				return bake(own, cells, furthest, name, ...)
			end
			sheets.pixels = 6000000
			for _ = 1, 60 do
				draw(rough, units)
			end
			assert.equal(asked, 1)
			Rough.now = true
			for _ = 1, 60 do
				draw(rough, units)
			end
			sheets.bake = nil
			assert.equal(asked, 2)
			assert.truthy(whole(rough, units) > 0)
			remove(units)
		end)
	end,

	["without a host's word nothing is rough, however late it is"] = function()
		world(function(rough, plain)
			local units = spawn("dagger", 12)
			Rough.now = true
			for _ = 1, 40 do
				draw(plain, units)
				draw(rough, units)
			end
			assert.equal({ whole(rough, units), shows.differ(plain, rough) }, { 0, nil } :: { any })
			remove(units)
		end)
	end,
})
