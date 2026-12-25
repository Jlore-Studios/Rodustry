--!strict
-- Rodustry: original file (GPL-3.0).
-- The units of a crowd, drawn together in one loop (Pictures.join, spread, group, and DrawList's files), against the same units one by one, for
-- every unit of the content and whatever becomes of it: the same sprites, at the same places, sizes, turns and colors, each unit's body over all
-- legs, and those of a type in the same order. That a cell is what upstream's own methods draw is for Bodies.spec and Strides.spec to say, and here
-- once more for what a file has.
local Bodies: any = require("../../src/view/Bodies")
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Pictures: any = require("../../src/view/Pictures")
local Rand = require("../../src/core/arc/math/Rand")
local Reach: any = require("../../src/view/Reach")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local SpriteFrame: any = require("../../roblox/client/render/SpriteFrame")
local Strides: any = require("../../src/view/Strides")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")
local sheetworld = require("./sheetworld")
local shows = require("./shows")

type Rig = shows.Rig
type Rigs = { alone: Rig, crowd: Rig }

local X, Y = sheetworld.X, sheetworld.Y

local function list(sheets: sheetworld.Rig, filed: boolean): any
	local one = DrawList.new()
	one.pictures = Pictures.new()
	-- Sheets of its own, so that both come to have them, and to use them, in the same picture.
	one.pictures.strides, one.pictures.bodies = Strides.new(sheets.strides.sheets), Bodies.new(sheets.bodies.sheets)
	one.filed = filed
	return one
end

local function world(run: (rigs: Rigs) -> ())
	sheetworld.world(function(sheets)
		run({ alone = shows.rig(list(sheets, false), false), crowd = shows.rig(list(sheets, true), false) })
	end)
end

local function begin(one: Rig)
	one.list.pictures.strides:begin()
	one.list.pictures.bodies:begin()
end

-- Draws units in one picture of a rig, as Renderer.draw does.
local function draw(one: Rig, units: { any })
	begin(one)
	shows.frame(one, units)
end

-- Of which two sprites the order counts: of two cells if what was painted into them may touch, and of any others but two black shadows.
local function orderedOf(one: Rig): (a: any, b: any) -> boolean
	local pictures, radii = one.list.pictures, {}
	for _, its in pictures.strides.kinds do
		if its.sheet ~= nil then
			radii[its.sheet.regions[1].texture.object] = its.sheet.radius
		end
	end
	for _, teams in pictures.bodies.kinds do
		for _, its in teams do
			if its.sheet ~= nil then
				radii[its.sheet.regions[1].texture.object] = its.sheet.radius
			end
		end
	end
	return function(a: any, b: any): boolean
		if a.look.cells ~= b.look.cells then
			return false
		elseif a.look.cells then
			return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) < radii[a.look.object] + radii[b.look.object] - 0.05
		end
		return a.r + a.g + a.b + b.r + b.g + b.b > 0
	end
end

-- Draws them both ways from the same state: what differs, or nil.
local function both(rigs: Rigs, units: { any }, notes: { [any]: any }): string?
	local alphas, own = {}, {}
	for i, unit in units do
		alphas[i], own[i] = unit.shadowAlpha, unit.pictured
	end
	draw(rigs.alone, units)
	for i, unit in units do
		own[i], unit.shadowAlpha, unit.pictured = unit.pictured, alphas[i], notes[unit]
	end
	draw(rigs.crowd, units)
	for i, unit in units do
		notes[unit], unit.pictured = unit.pictured, own[i]
	end
	-- How dark a hurt one's cells are goes by a sine, here not from upstream's table: one step of 127 at most.
	return shows.differ(rigs.alone, rigs.crowd, orderedOf(rigs.alone), 0.009)
end

-- How many cells the crowd's files have.
local function filed(one: Rig): number
	local all = 0
	for i = 0, one.list.count - 1 do
		if one.list:kind(i) == DrawList.CELLS then
			all += one.list:source(i).count
		end
	end
	return all
end

local function spawn(kind: any, count: number, team: any?): { any }
	local units = {}
	for i = 1, count do
		-- They lie on each other.
		local unit = kind:spawn(team or Team.crux, X + i * 7 - 30, Y + i % 3 * 5)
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

-- What may happen to one from a picture to the next.
local function change(unit: any, rand: any)
	unit.hitTime, unit.healTime = math.max(unit.hitTime - 0.3, -1), math.max(unit.healTime - 0.3, 0)
	unit.x += rand:range(2)
	unit.y += rand:range(2)
	if rand:chance(0.5) then
		unit.rotation = rand:random(360)
	end
	if unit.walkTime ~= nil then
		unit.walkTime += rand:random(20)
	end
	if unit.totalLength ~= nil then
		unit.totalLength += rand:random(20)
	end
	if unit.baseRotation ~= nil and rand:chance(0.5) then
		unit.baseRotation = rand:random(360)
	end
	for _, mount in unit.mounts do
		if rand:chance(0.4) then
			mount.recoil = if rand:chance(0.5) then 0 else rand:random(1)
		end
	end
	if rand:chance(0.2) then
		unit.hitTime = rand:random(1)
	end
	if rand:chance(0.1) and unit.type.healFlash then
		unit.healTime = rand:random(1)
	end
	if rand:chance(0.3) then
		unit.health = unit.maxHealth * (if rand:chance(0.4) then 1 else rand:random(1))
	end
end

-- What has a unit draw itself, or draw more than others: how it comes, and how it goes.
local ODD: { { name: string, set: (unit: any) -> (), undo: (unit: any) -> () } } = {
	{
		name = "drowns",
		set = function(unit)
			unit.drownTime = 0.4
		end,
		undo = function(unit)
			unit.drownTime = 0
		end,
	},
	{
		name = "shielded",
		set = function(unit)
			unit.shieldAlpha, unit.shield = 1, 20
		end,
		undo = function(unit)
			unit.shieldAlpha, unit.shield = 0, 0
		end,
	},
	{
		name = "carries",
		set = function(unit)
			unit.itemTime, unit.stack.item, unit.stack.amount = 1, Vars.content:item("copper"), 5
		end,
		undo = function(unit)
			unit.itemTime, unit.stack.amount = 0, 0
		end,
	},
	{
		name = "rises",
		set = function(unit)
			unit.elevation = 0.7
		end,
		undo = function(unit)
			unit.elevation = 0
		end,
	},
	{
		name = "is a player's",
		set = function(unit)
			unit.controllerWas = unit.controller
			unit.controller = { components = { PlayerComp = true }, team = unit.team, unit = unit, name = "one" }
		end,
		undo = function(unit)
			unit.controller, unit.controllerWas = unit.controllerWas, nil
		end,
	},
	{
		name = "is pointed at",
		set = function(unit)
			Vars.renderer.overlays.unitFade, Vars.renderer.overlays.lastSelect = 0.5, unit
		end,
		undo = function(_unit)
			Vars.renderer.overlays.unitFade, Vars.renderer.overlays.lastSelect = 0, nil
		end,
	},
	{
		name = "has a look of its own",
		set = function(unit)
			unit.draw = function(self: any)
				self.type:draw(self)
				Draw.rect(self.type.region, self.x, self.y + 10, 30)
			end
		end,
		undo = function(unit)
			unit.draw = nil
		end,
	},
	{
		name = "has a status that shows",
		set = function(unit)
			unit.statuses:add({
				effect = {
					draw = function(_effect: any, one: any)
						Draw.rect(one.type.region, one.x, one.y - 10, 30)
					end,
				},
				time = 100,
			})
		end,
		undo = function(unit)
			unit.statuses:clear()
		end,
	},
	{
		name = "has a status that doesn't",
		set = function(unit)
			unit.statuses:add({ effect = StatusEffects.wet, time = 100 })
		end,
		undo = function(unit)
			unit.statuses:clear()
		end,
	},
}

return keep({ Core, Vars, DrawList, Draw, Reach }, {
	["every unit of the content looks the same in a crowd and alone, whatever becomes of it"] = function()
		world(function(rigs)
			local rand: any = Rand.new(11)
			local crowds: { [string]: number } = {}
			for _, kind in Vars.content:units() do
				if kind.internal then
					continue
				end
				local units, notes = spawn(kind, 5), {}
				local most = 0
				for turn = 1, 40 do
					Time.time += 3
					for _, unit in units do
						change(unit, rand)
					end
					local why = both(rigs, units, notes)
					if why ~= nil then
						error(`{kind.name}, picture {turn}: {why}`, 0)
					end
					most = math.max(most, filed(rigs.crowd))
				end
				if most > 0 then
					crowds[kind.name] = most
				end
				remove(units)
				-- All types' sheets together are more than a client has (ALL).
				rigs.alone.list.pictures.strides.sheets.pixels = 0
			end
			for _, name in { "dagger", "mace", "fortress", "nova", "pulsar", "crawler", "atrax" } do
				assert.truthy((crowds[name] or 0) >= 10, `{name} had {crowds[name]} cells`)
			end
		end)
	end,

	["one that has more to show, or something else, looks as it does alone, and joins again after it"] = function()
		world(function(rigs)
			for _, name in { "nova", "atrax" } do
				local units, notes = spawn(Vars.content:unit(name), 6), {}
				for _ = 1, 30 do
					assert.equal(both(rigs, units, notes), nil)
				end
				local all = filed(rigs.crowd)
				assert.equal(all, 12, "legs and a body for each")
				for _, odd in ODD do
					odd.set(units[2])
					for _ = 1, 3 do
						local why = both(rigs, units, notes)
						if why ~= nil then
							error(`{name} {odd.name}: {why}`, 0)
						end
					end
					odd.undo(units[2])
					assert.equal(both(rigs, units, notes), nil, odd.name)
					assert.equal(filed(rigs.crowd), all, odd.name)
				end
				-- Some of its floor is wet, and then the team's color is another.
				local tile = Vars.world:tileWorld(units[2].x, units[2].y)
				local floor = tile.floorField
				tile.floorField = Vars.content:block("deep-water")
				local wet = both(rigs, units, notes)
				-- It draws its own legs, and lies beside the crowd: over it or under it.
				if wet ~= nil and not string.find(wet, "isn't under", 1, true) then
					error(wet, 0)
				end
				tile.floorField = floor
				local color = Team.crux.color:cpy()
				Team.crux.color.r *= 0.5
				for _ = 1, 30 do
					local why = both(rigs, units, notes)
					if why ~= nil then
						error(`{name}, another color: {why}`, 0)
					end
				end
				Team.crux.color:set(color)
				remove(units)
			end
		end)
	end,

	["each gives the light that it gives alone, from where its body is, in view and beside it"] = function()
		world(function(rigs)
			local rand: any = Rand.new(29)
			local lights, given = Vars.renderer.lights, {} :: { any }
			local sees = DrawList.sees
			local ok, why = pcall(function()
				function lights.add(_self: any, x: any, y: any, radius: any, color: any, opacity: any)
					table.insert(given, { x = x, y = y, radius = radius, color = color:rgba8888(), opacity = opacity })
				end
				Vars.state.rules.lighting = true
				DrawList.sees = Reach.sees
				local units = spawn(Vars.content:unit("mace"), 6)
				local radius = units[1].type.lightRadius
				assert.truthy(radius > 0)
				for turn = 1, 40 do
					for _, unit in units do
						change(unit, rand)
					end
					units[1].x = X + Core.camera.width / 2 + 5 * turn
					units[1].type.lightRadius = radius + turn % 3
					local all: { { any } } = {}
					for _, one in { rigs.alone, rigs.crowd } do
						given = {}
						draw(one, units)
						table.sort(given, function(a, b)
							return if a.x ~= b.x then a.x < b.x else a.y < b.y
						end)
						table.insert(all, given)
					end
					assert.equal(#all[1], 6)
					assert.equal(#all[2], 6)
					for n, light in all[1] do
						local other = all[2][n]
						assert.near(other.x, light.x, 0.01)
						assert.near(other.y, light.y, 0.01)
						assert.equal(
							{ other.radius, other.color, other.opacity },
							{ light.radius, light.color, light.opacity }
						)
					end
				end
				units[1].type.lightRadius = radius
				assert.truthy(filed(rigs.crowd) > 0)
			end)
			lights.add, DrawList.sees, Vars.state.rules.lighting = nil, sees, false
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["several types and teams on each other have all legs under all bodies, and lie as they did whoever is first"] = function()
		world(function(rigs)
			local units, notes = {}, {}
			for _, name in { "dagger", "nova", "mace", "fortress" } do
				for _, team in { Team.crux, Team.sharded } do
					local some = spawn(Vars.content:unit(name), 4, team)
					table.move(some, 1, #some, #units + 1, units)
				end
			end
			local function levels(): { [string]: number }
				local out = {}
				for _, sprite in rigs.crowd.backend.visible() do
					out[`{sprite.look.image} {sprite.x} {sprite.y} {sprite.u} {sprite.v}`] = sprite.level
				end
				return out
			end
			for _ = 1, 30 do
				-- Those of one size lie on one layer, where a type is a crowd of its own.
				local why = both(rigs, units, notes)
				if why ~= nil and not string.find(why, "isn't under", 1, true) then
					error(why, 0)
				end
			end
			assert.equal(filed(rigs.crowd), #units * 2)
			local last, under = -math.huge, true
			for i = 0, rigs.crowd.list.count - 1 do
				local file = rigs.crowd.list:source(i)
				assert.equal(rigs.crowd.list:kind(i), DrawList.CELLS)
				assert.truthy(file.z > last, "one for each layer, in their order")
				last = file.z
				for run = 1, file.runs do
					local legs = file.regions[file.starts[run]].texture.name == "\0stride"
					assert.truthy(legs == (file.z < 60 - 0.005) or legs == under, "no legs over a body")
					under = legs
				end
			end
			local before = levels()
			local turned = {}
			for i, unit in units do
				turned[#units + 1 - i] = unit
			end
			-- Each type's own come in their order still: only which type is the first is another.
			table.sort(turned, function(a, b)
				if a.type ~= b.type then
					return a.type.id > b.type.id
				elseif a.team ~= b.team then
					return a.team.id > b.team.id
				end
				return a.id < b.id
			end)
			draw(rigs.crowd, turned)
			for key, level in levels() do
				assert.equal(level, before[key])
			end
		end)
	end,

	["a file's cells are what upstream's own methods draw, by the point"] = function()
		world(function(rigs)
			local rand: any = Rand.new(3)
			for _, name in { "dagger", "fortress" } do
				local kind = Vars.content:unit(name)
				local units = {}
				for i = 1, 4 do
					units[i] = kind:spawn(Team.crux, X + i * 60 - 150, Y)
					units[i].elevation = 0
				end
				for _ = 1, 30 do
					draw(rigs.crowd, units)
				end
				for turn = 1, 4 do
					for _, unit in units do
						unit.rotation, unit.baseRotation = 90, 90
						-- At a place that a cell has.
						unit.walkTime = kind.mechStride * 4 * (rand:randomInt(0, 31) + 0.5) / 32
						unit.hitTime = if turn == 3 then 0.6 else 0
						unit.health = unit.maxHealth * (if turn == 2 then 0.4 else 1)
					end
					draw(rigs.crowd, units)
					local crowd, count = rigs.crowd.list, 0
					local got: { any } = {}
					for _, unit in units do
						for dy = -8, 8, 1.5 do
							for dx = -8, 8, 1.5 do
								local x, y = unit.x + dx + 0.125, unit.y + dy + 0.125
								local r, g, b, a = 0, 0, 0, 0
								for i = 0, crowd.count - 1 do
									local cells = crowd:unfile(i)
									count += cells.count
									local r2, g2, b2, a2 = sheetworld.pointOf(cells, x, y)
									local over = a2 / 255
									local out = over + a / 255 * (1 - over)
									if out > 0 then
										local under = a / 255 * (1 - over)
										r, g = (r2 * over + r * under) / out, (g2 * over + g * under) / out
										b, a = (b2 * over + b * under) / out, out * 255
									end
								end
								table.insert(got, { x, y, r, g, b, a })
							end
						end
					end
					assert.truthy(count > 0)
					-- The hit isn't shown by the legs, so a point is only asked where the body is.
					local plain = shows.rig(DrawList.new(), false)
					shows.frame(plain, units)
					local off = 0
					for _, one in got do
						local r, g, b, a = sheetworld.pointOf(plain.list, one[1], one[2])
						local apart = math.max(
							math.abs(one[3] - r),
							math.abs(one[4] - g),
							math.abs(one[5] - b),
							math.abs(one[6] - a)
						)
						if a > 250 and apart > 8 then
							off += 1
						end
					end
					if off > #got * (if turn == 3 then 0.12 else 0.06) then
						error(`{name}, {turn}: {off} of {#got} points`, 0)
					end
				end
				remove(units)
			end
		end)
	end,

	["any cells look the same in files and without, among other sprites, cut or not, as they come and go"] = function()
		world(function(rigs)
			local rand: any = Rand.new(23)
			local regions = {}
			for n = 1, 2 do
				local texture =
					{ name = `\0some{n}`, width = 256, height = 256, object = { Size = { X = 256, Y = 256 } } }
				for i = 0, 7 do
					table.insert(
						regions,
						{ texture = texture, u = i / 8, v = (i % 3) / 8, u2 = (i + 1) / 8, v2 = (i % 3 + 1) / 8 }
					)
				end
			end
			local plain = Core.atlas:find("router")
			for picture = 1, 40 do
				local cut, script = picture % 4 == 0, {}
				for _ = 1, rand:randomInt(0, 40) do
					local size = 4 + rand:randomInt(0, 3) * 4
					table.insert(script, {
						region = if rand:chance(0.1) then nil else regions[rand:randomInt(1, #regions)],
						z = 50 + rand:randomInt(0, 3) * 10,
						x = X + rand:range(if rand:chance(0.1) then 400 else 100),
						y = Y + rand:range(80),
						-- As the cells of an effect, which don't turn around their middle.
						originX = if rand:chance(0.5) then size / 2 else rand:random(size),
						size = size,
						high = if rand:chance(0.5) then size else size + 2,
						turn = if rand:chance(0.3) then rand:randomInt(0, 3) * 90 else rand:random(360),
						color = if rand:chance(0.5)
							then Color.whiteFloatBits
							else Color.toFloatBits(rand:random(1), rand:random(1), 0.5, rand:random(1)),
					})
				end
				for _, one in { rigs.alone, rigs.crowd } do
					shows.frame(one, {}, function()
						if cut then
							Draw.draw(1, function()
								one.list:call({ name = "scissor", x = 0, y = 0, width = 1000, height = 1000 })
							end)
						end
						for n, step in script do
							one.list:z(step.z)
							one.list.owner = n % 5
							if step.region == nil then
								Draw.rect(plain, step.x, step.y, step.turn)
								continue
							end
							one.list:cell(
								step.region,
								step.x,
								step.y,
								step.originX,
								step.size / 2,
								step.size,
								step.high,
								step.turn,
								step.color
							)
						end
						one.list.owner = 0
					end)
				end
				-- What isn't a cell lies among them where the first cell of its layer does.
				local why = shows.differ(rigs.alone, rigs.crowd, function(a, b)
					return a.look.cells == true and b.look.cells == true
				end)
				if why ~= nil then
					error(`picture {picture}: {why}`, 0)
				end
			end
		end)
	end,

	["what is out of view is neither drawn nor counted, and one that comes into it is there at once"] = function()
		world(function(rigs)
			local units, notes = spawn(Vars.content:unit("mace"), 6), {}
			for _ = 1, 30 do
				assert.equal(both(rigs, units, notes), nil)
			end
			local far = units[1]
			local x, width = far.x, Core.camera.width
			local reach = Reach.of(far.type) :: number
			far.x = X + width / 2 + reach * 2 + 60
			draw(rigs.crowd, units)
			assert.equal(filed(rigs.crowd), 10)
			assert.equal(rigs.crowd.list.owned, 5)
			-- Any of it that shows is in view.
			far.x = X + width / 2 + 6
			draw(rigs.crowd, units)
			assert.equal(filed(rigs.crowd), 12)
			far.x = x
			assert.equal(both(rigs, units, notes), nil)
		end)
	end,

	["those of a crowd go along when their picture is shown later (shift, glide), by who they are"] = function()
		world(function(rigs)
			local units = spawn(Vars.content:unit("dagger"), 5)
			for _ = 1, 30 do
				draw(rigs.crowd, units)
			end
			local crowd = rigs.crowd.list
			assert.equal(crowd.owned, 5)
			local xs, ys = {}, {}
			for n, unit in units do
				assert.equal(crowd.entities[n], unit)
				xs[n], ys[n] = unit.x + n * 3, unit.y - n
			end
			local file = crowd:source(crowd.count - 1)
			local before = table.clone(file.xs)
			crowd:shift(xs, ys)
			for i = 1, file.count do
				assert.near(file.xs[i] - before[i], file.owners[i] * 3, 1e-6)
			end
			-- And between two pictures.
			local sprites = rigs.crowd.sprites
			for n = 1, 5 do
				xs[n] += 4
			end
			local was = {}
			assert.equal(sprites.ownedCount, 10)
			for k = 1, sprites.ownedCount do
				was[k] = sprites.ownedSlots[k].x
			end
			sprites:glide(xs, ys)
			for k, x in was do
				-- It was shown before the list went on.
				assert.near(sprites.ownedSlots[k].sprite.x, x + sprites.ownedBy[k] * 3 + 4, 1e-6)
			end
		end)
	end,

	["a backend that slides has all of a crowd where one is that moves each, in every glide and in the pictures after"] = function()
		local function run(sheets: sheetworld.Rig)
			local moves = shows.rig(list(sheets, true), false)
			local slides = shows.rig(list(sheets, true), false)
			local backend, slid = slides.backend, 0
			function backend.stepOf(_self: any, x: number, y: number): any
				return { x, y }
			end
			function backend.slide(_self: any, sprites: { any }, owners: { number }, steps: { any }, count: number)
				for n = 1, count do
					local step = steps[owners[n]]
					if step then
						assert.truthy(sprites[n].shown)
						sprites[n].x += step[1]
						sprites[n].y += step[2]
						slid += 1
					end
				end
			end
			local rand: any, notes = Rand.new(83), {} :: { [any]: any }
			local units = spawn(Vars.content:unit("dagger"), 7)
			table.move(spawn(Vars.content:unit("atrax"), 5), 1, 5, 8, units)
			-- One by itself among them, whose sprites aren't in a file.
			table.insert(units, spawn(Vars.content:unit("fortress"), 1)[1])
			local function same()
				local all, others = moves.backend.sprites, backend.sprites
				assert.equal(#others, #all)
				for n, one in all do
					local other = others[n]
					assert.equal(other.shown, one.shown)
					if one.shown then
						assert.near(other.x, one.x, 1e-9)
						assert.near(other.y, one.y, 1e-9)
						assert.equal({ other.level, other.rotation }, { one.level, one.rotation })
					end
				end
			end
			local drawn: { [any]: { number } } = {}
			for turn = 1, 90 do
				local n = 0
				-- In every third, all are again just as they were drawn last, before they went on: a slot that hasn't heard of the glides would
				-- take its sprite to be there.
				local again = turn % 3 == 0
				for unit, place in drawn do
					if again then
						unit.x, unit.y = place[1], place[2]
					end
				end
				-- For ten pictures at a time it is off, and changes just after a picture, which still goes as it was drawn.
				local on = turn <= 40 or (turn // 10) % 2 == 0
				-- Fewer in some pictures, so that a slot is another unit's in the next.
				local some = {}
				for i, unit in units do
					local of = turn - (if again then 1 else 0)
					if not again then
						unit.rotation += rand:range(6)
					end
					unit.health = if (of + i) % 5 == 0 then unit.maxHealth / 2 else unit.maxHealth
					if of % 7 ~= i % 7 then
						n += 1
						some[n] = unit
						drawn[unit] = { unit.x, unit.y }
					end
				end
				-- What Pictures notes of a unit is each one's own.
				local alphas, own = {}, {}
				for i, unit in some do
					alphas[i], own[i] = unit.shadowAlpha, unit.pictured
				end
				draw(moves, some)
				for i, unit in some do
					own[i], unit.shadowAlpha, unit.pictured = unit.pictured, alphas[i], notes[unit]
				end
				draw(slides, some)
				for i, unit in some do
					notes[unit], unit.pictured = unit.pictured, own[i]
				end
				same()
				SpriteFrame.SLIDES = turn < 40 or ((turn + 1) // 10) % 2 == 0
				if turn < 30 then
					-- Until the sheets are there.
					continue
				end
				local before = { moves.backend.calls.moved, backend.calls.moved }
				for part = 1, turn % 4 do
					local xs, ys = {}, {}
					for i, unit in some do
						if (i + turn) % 4 ~= 0 then
							unit.x += rand:range(2)
							unit.y += rand:range(2)
						end
						xs[i], ys[i] = unit.x, unit.y
					end
					if part == 2 then
						-- One that is nowhere stays where it was.
						xs[1] = 0 / 0
					end
					slid = 0
					for _, one in { moves, slides } do
						one.sprites:glide(xs, ys)
					end
					same()
					assert.equal(slid > 0, on)
					-- What isn't slid is moved.
					assert.equal(moves.backend.calls.moved - before[1], backend.calls.moved - before[2] + slid)
					before = { moves.backend.calls.moved, backend.calls.moved }
				end
			end
			-- Once the world is gone, nobody and nothing is held.
			slides.sprites:destroy()
			local sprites = slides.sprites
			assert.equal(
				{ #sprites.filedSlots, #sprites.filedSprites, #sprites.filedBy, #sprites.entities },
				{ 0, 0, 0, 0 }
			)
		end
		sheetworld.world(function(sheets)
			local ok, why = pcall(run, sheets)
			SpriteFrame.SLIDES = true
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["a unit that is hurt or hit gives no other one another sprite, and what no picture shows any more goes"] = function()
		world(function(rigs)
			local units = spawn(Vars.content:unit("dagger"), 8)
			local one = rigs.crowd
			for _ = 1, 40 do
				draw(one, units)
			end
			assert.equal(filed(one), 16)
			local calls = one.backend.calls
			local parts = calls.part
			-- The masks are new: each hears once what it shows.
			units[1].health = units[1].maxHealth / 2
			units[2].hitTime = 1
			draw(one, units)
			assert.equal(filed(one), 18)
			assert.equal(calls.part - parts, 2)
			-- Another is hurt, and shows what the first one's did.
			units[1].health, units[2].hitTime = units[1].maxHealth, 0
			units[7].health = units[7].maxHealth / 2
			parts = calls.part
			draw(one, units)
			assert.equal(calls.part - parts, 0)

			local pools, sprites = 0, one.sprites
			for _, pool in sprites.order do
				pools += if pool.look.cells then 1 else 0
			end
			-- The legs' and the bodies', and the masks' of both.
			assert.equal(pools, 4)
			for _ = 1, sprites.keep * 3 do
				draw(one, {})
			end
			for _, sprite in one.backend.sprites do
				assert.truthy(not (sprite.look.cells and sprite.alive))
			end
			for _ = 1, 3 do
				draw(one, units)
			end
			local shown = 0
			for _, sprite in one.backend.visible() do
				shown += if sprite.look.cells then 1 else 0
			end
			assert.equal(shown, 17)
		end)
	end,

	["nobody is held once a picture is drawn, and the next world has none of the last one's"] = function()
		world(function(rigs)
			local units = spawn(Vars.content:unit("dagger"), 6)
			for _ = 1, 30 do
				draw(rigs.crowd, units)
			end
			assert.truthy(filed(rigs.crowd) > 0)
			local pictures = rigs.crowd.list.pictures
			local function holds(value: any, seen: { [any]: boolean }): boolean
				if type(value) ~= "table" or seen[value] then
					return false
				end
				seen[value] = true
				for _, unit in units do
					if rawequal(value, unit) then
						return true
					end
				end
				if value == Vars.world.tiles.array or value == Vars.player then
					return true
				end
				for _, one in value do
					if holds(one, seen) then
						return true
					end
				end
				return false
			end
			for kind, teams in pictures.crowds do
				for team, crowd in teams do
					assert.equal(holds(crowd, { [kind] = true, [team] = true, [crowd.bodies] = true }), false)
				end
			end
			assert.equal(#pictures.gathered, 0)
			-- A picture that broke off keeps nobody for the next one.
			local crowd = rigs.crowd.list
			begin(rigs.crowd)
			local batch = Core.batch
			Core.batch = crowd
			crowd:begin()
			crowd:setSort(true)
			for _, unit in units do
				crowd:own(unit)
			end
			Core.batch = batch
			assert.equal(pictures.crowds[units[1].type][Team.crux].count, 6)
			for _ = 1, 2 do
				draw(rigs.crowd, { units[1], units[2], units[3], units[4] })
			end
			assert.equal(filed(rigs.crowd), 8)
		end)
	end,

	["a group is drawn as EntityGroup.draw does, with those of a crowd asked once"] = function()
		world(function(rigs)
			local Groups: any = require("../../src/core/gen/Groups")
			local units = spawn(Vars.content:unit("dagger"), 5)
			table.insert(units, Vars.content:unit("flare"):spawn(Team.crux, X, Y + 40))
			-- Out of view, and out of its box.
			table.insert(units, Vars.content:unit("flare"):spawn(Team.crux, X, Y + 4000))
			busyworld.look(X, Y, 1)
			for _, one in { rigs.alone, rigs.crowd } do
				local drawn
				for _ = 1, 30 do
					drawn = {}
					begin(one)
					local was = Core.batch
					Core.batch = one.list
					one.list:begin()
					one.list:setSort(true)
					Pictures.group(Groups.draw, function(entity: any)
						drawn[entity] = (drawn[entity] or 0) + 1
						if one.list:own(entity) then
							entity:draw()
							one.list:own(nil)
						end
					end)
					Draw.reset()
					Draw.flush()
					one.list:setSort(false)
					one.list:finish()
					Core.batch = was
				end
				assert.equal(drawn[units[6]], 1)
				assert.equal(drawn[units[7]], nil)
				assert.equal(drawn[units[1]], if one == rigs.alone then 1 else nil)
				assert.equal(one.list.asked, nil)
			end
			assert.equal(filed(rigs.crowd), 10)
		end)
	end,
})
