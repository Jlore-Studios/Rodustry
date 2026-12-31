--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client shows otherwise than upstream's renderer does and may: each by its name, with why. tools/sight has the plain picture do the
-- same, or the client leave it, so that everything else that differs is seen. With ALL=1 nothing is allowed, with ALL=steps,legs all but those.
local process = require("@lune/process")

local Bodies = require("../../src/view/Bodies") :: any
local Bursts = require("../../src/view/Bursts") :: any
local Core = require("../../src/core/arc/Core") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Layer = require("../../src/core/graphics/Layer") :: any
local Spills = require("../../src/view/Spills") :: any
local Strides = require("../../src/view/Strides") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local UnitType = require("../../src/core/type/UnitType") :: any
local Vars = require("../../src/core/Vars") :: any

local allowed = {}

allowed.reasons = {
	order = "in one layer a crowd lies by its type's number and its team's, over the units that aren't in one, and not as the group has them: "
		.. "the same from picture to picture (docs/lanes/recipes.md)",
	legs = "what a type's sheet shows of its legs doesn't turn white when it is hit, only the body over them does "
		.. "(src/view/Strides, docs/lanes/crowds.md)",
	steps = "a mech's step has 32 places on its type's sheet, and a weapon that is drawn back in a crowd up to four "
		.. "(src/view/Strides, src/view/Bodies, docs/lanes/crowds.md)",
	shades = "a type's sheet has a mech's legs and its soft shadow in one picture, so in a crowd the legs of one lie over the shadow of the "
		.. "one beside it, where upstream has all legs under all shadows: the slit between two that overlap is a little lighter "
		.. "(src/view/Strides)",
	bursts = "an effect that has a sheet is one of three or four of its kind's random looks, turned by quarters, and at one of up to 24 "
		.. "ages: another burst than upstream's, of the same kind, at the same place, and its edges are as soft as the sheet's pixels, "
		.. "of which there are four to a unit or fewer (src/view/Bursts)",
	spills = "a puddle has one of 32 sizes and is one sprite, as sharp as a full one's four pixels to a unit, and where two liquids meet the one with "
		.. "the higher number is on top (src/view/Spills)",
	rows = "two or three items on a belt are one sprite from far above, with 16 pixels to an item, each up to a twentieth of a tile from its place "
		.. "(src/view/Rows)",
	still = "a sprite nearer than an eighth of a pixel to its place stays where it is (STILL in roblox/client/render/WorldView)",
	insects = "four insects of a type or more have the legs of one that walks straight on, by how far each has walked "
		.. "(src/view/Strides, docs/lanes/crowds.md)",
	flight = "a core that lands or starts sees more than a player can, and what is far from the middle then is from a picture with a pixel to "
		.. "a tile, in the mean colors of what upstream draws there (src/view/Overview)",
}

function allowed.is(name: string): boolean
	assert((allowed.reasons :: any)[name] ~= nil, name)
	local all = process.env.ALL
	return all == nil or all ~= "1" and string.find(`,{all},`, `,{name},`, 1, true) == nil
end

-- Has a view put each sprite where it belongs, however near it is.
function allowed.still(view: any)
	if view ~= nil and allowed.is("still") then
		view.sprites.options.still = 0
	end
end

-- Has the insects of a view keep their own legs.
function allowed.insects(view: any)
	if view ~= nil and allowed.is("insects") then
		for _, its in view.strides.kinds do
			if its.insect then
				its.able = false
			end
		end
	end
end

-- Has the legs of mechs that a sheet showed draw themselves as if they weren't hit, and in the middle of the sheet's step. The body over them
-- sways by where the unit really is. Returns what ends that.
function allowed.legs(view: any, legged: { [any]: boolean }): () -> ()
	local white, steps, shades = allowed.is("legs"), allowed.is("steps"), allowed.is("shades")
	local drawMech, softShadow, sway = UnitType.drawMech, UnitType.drawUnitSoftShadow, Vec2.new()
	function UnitType.drawMech(kind: any, unit: any)
		local hit, walked = unit.hitTime, unit.walkTime
		if legged[unit] then
			if white then
				unit.hitTime = 0
			end
			local stride = view.strides.kinds[kind]
			if steps and stride ~= nil then
				local period = stride.period
				local place = math.min(math.floor(walked % period / period * Strides.STEPS), Strides.STEPS - 1)
				unit.walkTime = (place + 0.5) / Strides.STEPS * period
			end
		end
		drawMech(kind, unit)
		if shades and legged[unit] and kind.drawSoftShadow then
			kind:sway(unit, sway)
			softShadow(kind, unit.x + sway.x, unit.y + sway.y, unit.rotation, 1)
		end
		unit.hitTime, unit.walkTime = hit, walked
	end
	function UnitType.drawUnitSoftShadow(kind: any, unit: any, ...: any)
		-- Its legs had it with them.
		if not shades or type(unit) ~= "table" or not legged[unit] or unit.walkTime == nil then
			softShadow(kind, unit, ...)
		end
	end
	return function()
		UnitType.drawMech, UnitType.drawUnitSoftShadow = drawMech, softShadow
	end
end

-- Has a weapon that is drawn back be where the body's sheet has it. Returns what puts it back.
function allowed.steps(view: any, bodied: { [any]: boolean }): () -> ()
	local undo: { () -> () } = {}
	if allowed.is("steps") then
		for _, unit in Groups.unit do
			local ofTeams = view.bodies.kinds[unit.type]
			local body = if ofTeams ~= nil then ofTeams[unit.team] else nil
			if body ~= nil and body.levels ~= nil and bodied[unit] then
				for i, mount in unit.mounts do
					local was, most, pow = mount.recoil, body.levels[i], mount.weapon.recoilPow
					local far = if was > 0 then was ^ pow else 0
					mount.recoil = if most > 1 then (math.floor(far * (most - 1) + 0.5) / (most - 1)) ^ (1 / pow) else 0
					table.insert(undo, function()
						mount.recoil = was
					end)
				end
			end
		end
	end
	return function()
		for _, back in undo do
			back()
		end
	end
end

-- Remembers which units are drawn as a crowd (Pictures.join), and which have the legs of a sheet, those or others (Strides.again), and whose body
-- is one (Bodies.draw).
function allowed.watch(pictures: any, view: any): ({ [any]: boolean }, { [any]: boolean }, { [any]: boolean })
	local joined: { [any]: boolean }, legged: { [any]: boolean }, bodied: { [any]: boolean } = {}, {}, {}
	local join, again, draw = getmetatable(pictures).join, Strides.again, Bodies.draw
	function pictures.join(own: any, list: any, unit: any): boolean
		local is = join(own, list, unit)
		joined[unit], legged[unit], bodied[unit] = is or nil, is or nil, is or nil
		return is
	end
	function view.strides.again(own: any, list: any, unit: any): boolean
		local is = again(own, list, unit)
		legged[unit] = is or nil
		return is
	end
	function view.bodies.draw(own: any, list: any, unit: any, ...: any)
		bodied[unit] = true
		draw(own, list, unit, ...)
	end
	return joined, legged, bodied
end

-- Remembers which effects a sheet showed, and as which of its cells: the look, the age it was drawn at, and how it was turned.
type Cell = { look: number, life: number, rotation: number, turned: number, pixel: number, reach: number, region: any }
function allowed.watchBursts(bursts: any): { [any]: Cell }
	local shown: { [any]: Cell } = {}
	function bursts.again(own: any, list: any, entity: any): boolean
		local is = Bursts.again(own, list, entity)
		shown[entity] = nil
		if is then
			local turn = own.turns[entity.effect]
			local strength = if turn == Bursts.STRENGTH then entity.rotation else 0
			local sheet = own.sheets[entity.effect][strength]
			local age = math.clamp(math.floor(entity.time / sheet.lifetime * sheet.ages), 0, sheet.ages - 1)
			local n = entity.id % sheet.looks * sheet.ages + age + 1
			local region, wide, high = sheet.regions[n], sheet.widths[n], sheet.heights[n]
			shown[entity] = {
				look = entity.id % sheet.looks,
				life = (age + 0.5) * sheet.lifetime / sheet.ages,
				rotation = strength,
				turned = if turn == Bursts.TURNS then entity.rotation else entity.id // sheet.looks % 4 * 90,
				pixel = if region then wide / ((region.u2 - region.u) * region.texture.width) else 0,
				region = region,
				-- However it is turned.
				reach = if region
					then math.max(math.abs(sheet.lefts[n]), math.abs(sheet.lefts[n] + wide)) + math.max(
						math.abs(sheet.bottoms[n]),
						math.abs(sheet.bottoms[n] + high)
					)
					else 0,
			}
		end
		return is
	end
	return shown
end

-- Has the painter filter the cells of those among things, which lie around their effects' places.
function allowed.soften(things: { any }, shown: { [any]: Cell })
	for entity, cell in shown do
		if cell.pixel > 0 then
			for _, thing in things do
				local region = cell.region
				if
					thing.kind == "image"
					and math.abs(math.abs(thing.across) - math.abs(region.u2 - region.u)) < 1e-4
					and math.abs(math.min(thing.u, thing.u + thing.across) - math.min(region.u, region.u2)) < 1e-4
					and math.abs(math.min(thing.v, thing.v + thing.down) - math.min(region.v, region.v2)) < 1e-4
					and math.abs(thing.x - entity.x) < cell.reach
					and math.abs(thing.y - entity.y) < cell.reach
				then
					thing.soft = true
				end
			end
		end
	end
end

-- Where those are, for compare.
function allowed.soft(shown: { [any]: Cell }): { any }
	local out = {}
	if allowed.is("bursts") then
		for entity, cell in shown do
			if cell.pixel > 0 then
				local x, y, reach = entity.x, entity.y, cell.reach
				table.insert(
					out,
					{ left = x - reach, right = x + reach, bottom = y - reach, top = y + reach, pixel = cell.pixel }
				)
			end
		end
	end
	return out
end

-- Has those effects draw what their cells show, by upstream's renderer: as it does at that look and age, turned around the effect's place.
-- Where it is, how large, its color, its layer and its light have to be the effect's. Returns what ends that.
function allowed.bursts(shown: { [any]: Cell }): () -> ()
	if not allowed.is("bursts") then
		return function() end
	end
	local own = DrawList.new(64)
	local bits = buffer.create(4)
	for entity, cell in shown do
		function entity.draw()
			local batch, lights = Core.batch, Vars.renderer.lights
			own:begin()
			Core.batch = own
			Vars.renderer.lights = {
				add = function(_self: any, x: number, y: number, ...: any)
					lights:add(entity.x + x, entity.y + y, ...)
				end,
			}
			local ok, fault = pcall(
				entity.effect.render,
				entity.effect,
				cell.look,
				entity.color,
				cell.life,
				entity.lifetime,
				cell.rotation,
				0,
				0,
				nil
			)
			Core.batch, Vars.renderer.lights = batch, lights
			own:finish()
			assert(ok, fault)
			local cos, sin = math.cos(math.rad(cell.turned)), math.sin(math.rad(cell.turned))
			local function at(x: number, y: number): (number, number)
				return entity.x + x * cos - y * sin, entity.y + x * sin + y * cos
			end
			local was = batch.colorPacked
			for i = 0, own.count - 1 do
				batch:z(own:layer(i))
				local quad = own:kind(i) == own.QUAD
				buffer.writeu32(bits, 0, if quad then (select(3, own:corner(i, 0))) else own:color(i))
				batch.colorPacked = buffer.readf32(bits, 0)
				if quad then
					local corners = {}
					for n = 0, 3 do
						local x, y = own:corner(i, n)
						corners[n * 2 + 1], corners[n * 2 + 2] = at(x, y)
					end
					Fill.quad(table.unpack(corners))
				else
					local left, bottom, width, height, turn = own:rect(i)
					local x, y = at(left, bottom)
					local circle = Core.atlas:find("circle")
					local region = if own:source(i) == circle.texture then circle else Core.atlas:white()
					batch:draw(
						region,
						x - width / 2,
						y - height / 2,
						width / 2,
						height / 2,
						width,
						height,
						turn + cell.turned
					)
				end
			end
			batch.colorPacked = was
		end
	end
	return function()
		for entity in shown do
			entity.draw = nil
		end
	end
end

-- Remembers which puddles are one sprite, and how large each is, from 0 to 1.
function allowed.watchSpills(spills: any): { [any]: number }
	local shown: { [any]: number } = {}
	function spills.again(own: any, list: any, puddle: any): boolean
		local is = Spills.again(own, list, puddle)
		shown[puddle] = if is
			then math.ceil(math.min(puddle.amount / Spills.FULL, 1) * Spills.SIZES) / Spills.SIZES
			else nil
		return is
	end
	return shown
end

-- Their edges are as soft as the image's pixels: has the painter filter them, and tells compare where they are.
function allowed.softSpills(things: { any }, soft: { any }, shown: { [any]: number })
	if not allowed.is("spills") then
		return
	end
	for puddle, size in shown do
		local reach, x, y = size * Spills.REACH, puddle.x, puddle.y
		table.insert(soft, {
			left = x - reach,
			right = x + reach,
			bottom = y - reach,
			top = y + reach,
			pixel = size / Spills.SHARP,
		})
		for _, thing in things do
			if
				thing.kind == "image"
				and math.abs(thing.x - x) < 0.01
				and math.abs(thing.y - y) < 0.01
				and math.abs(math.abs(thing.width) - reach * 2) < 0.01
			then
				thing.soft = true
			end
		end
	end
end

-- Remembers the belts of which some items were one sprite when they were last drawn, from now on.
function allowed.watchRows(rows: any): { [any]: boolean }
	local shown: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	function rows.of(own: any, build: any, layer: number): (number, number)
		local first, last = getmetatable(own).of(own, build, layer)
		shown[build] = if first > 0 then true else nil
		return first, last
	end
	return shown
end

-- Where those are, for compare. An item reaches over the belt's edge by half of itself.
function allowed.softRows(soft: { any }, shown: { [any]: boolean }?)
	if shown == nil or not allowed.is("rows") then
		return
	end
	for build in shown do
		table.insert(soft, {
			left = build.x - 7,
			right = build.x + 7,
			bottom = build.y - 7,
			top = build.y + 7,
			pixel = Vars.itemSize / 16,
		})
	end
end

-- Has upstream's renderer draw those as large as they are shown, and a liquid over those with a lower number.
function allowed.spills(shown: { [any]: number }): () -> ()
	if not allowed.is("spills") then
		return function() end
	end
	for puddle, size in shown do
		function puddle.draw(self: any)
			local batch, amount = Core.batch, self.amount
			batch:z(Layer.debris - 1 + self.liquid.id % 32 / 64)
			self.amount = size * Spills.FULL
			self.liquid:drawPuddle(self)
			self.amount = amount
		end
	end
	return function()
		for puddle in shown do
			puddle.draw = nil
		end
	end
end

-- What draws a group (Renderer.drawGroup) as upstream does, but for the order.
function allowed.ordered(joined: { [any]: boolean }): ((group: any, draw: (any) -> ()) -> ())?
	if not allowed.is("order") then
		return nil
	end
	return function(group: any, draw: (any) -> ())
		local crowds, places = {}, {}
		group:draw(function(item: any)
			if joined[item] then
				table.insert(crowds, item)
				places[item] = #crowds
			else
				draw(item)
			end
		end)
		table.sort(crowds, function(a, b)
			if a.type ~= b.type then
				return a.type.id < b.type.id
			elseif a.team ~= b.team then
				return a.team.id < b.team.id
			end
			return places[a] < places[b]
		end)
		for _, unit in crowds do
			draw(unit)
		end
	end
end

-- Around the box that a client draws as ever, a flight's map is a picture with a pixel to a tile (src/view/Overview).
function allowed.far(soft: { any }, map: { number }, box: any)
	if not allowed.is("flight") then
		return
	end
	local left, bottom = math.max(map[1], box.x), math.max(map[2], box.y)
	local right, top = math.min(map[3], box.x + box.width), math.min(map[4], box.y + box.height)
	for _, side in
		{
			{ map[1], map[2], map[3], bottom },
			{ map[1], top, map[3], map[4] },
			{ map[1], bottom, left, top },
			{ right, bottom, map[3], top },
		}
	do
		table.insert(soft, { left = side[1], bottom = side[2], right = side[3], top = side[4], pixel = 8 })
	end
end

return allowed
