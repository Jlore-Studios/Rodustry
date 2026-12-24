--!strict
-- Rodustry: original file (GPL-3.0).
-- What units drew, kept (src/view/Pictures.luau, SpriteFrame's shots), against the same units that draw themselves in every frame:
-- every unit of the content goes through the same poses and changes in both, and the same sprites have to be seen in the same
-- places, sizes, turns and colors, and in the same order wherever two of them lie on each other. Once with a backend that moves each
-- sprite, and once with one that has groups.
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Pictures: any = require("../../src/view/Pictures")
local Rand = require("../../src/core/arc/math/Rand")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Team: any = require("../../src/core/game/Team")
local TextureRegion: any = require("../../src/core/arc/graphics/g2d/TextureRegion")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")
local recording = require("../roblox/backend")

type Rig = { list: any, sprites: any, backend: any }

local X, Y = 360, 280

-- Gives a recording backend groups. visible() has what is in them as sprites.
local function grouped(backend: any)
	function backend.createGroup(_self: any): any
		local group = { look = "group", shown = false, alive = true, members = {}, count = 0 }
		table.insert(backend.sprites, group)
		return group
	end
	function backend.sizeGroup(_self: any, group: any, width: number, height: number, count: number)
		if group.width ~= width or group.height ~= height then
			-- They are placed by the box, so each has to be told again (Groups.size).
			for _, one in group.members do
				one.dx = nil
			end
		end
		group.width, group.height, group.count = width, height, count
	end
	function backend.setInGroup(_self: any, group: any, n: number, look: any, ...: any)
		assert.truthy(n <= group.count)
		local one = group.members[n] or {}
		group.members[n], one.look = one, look
		one.dx, one.dy, one.turn, one.width, one.height, one.flipX, one.flipY = ...
		local cos, sin = math.abs(math.cos(math.rad(one.turn))), math.abs(math.sin(math.rad(one.turn)))
		local halfX, halfY = (cos * one.width + sin * one.height) / 2, (sin * one.width + cos * one.height) / 2
		assert.truthy(math.abs(one.dx) + halfX <= group.width / 2 + 1e-6, "it is within its group")
		assert.truthy(math.abs(one.dy) + halfY <= group.height / 2 + 1e-6, "it is within its group")
	end
	function backend.colorInGroup(_self: any, group: any, n: number, color: number, alpha: number)
		-- One may be clear before it shows anything.
		assert.truthy(group.members[n] ~= nil or alpha == 0)
		local one = group.members[n] or {}
		group.members[n] = one
		one.r, one.g, one.b = color % 256 / 255, color // 256 % 256 / 255, color // 65536 / 255
		one.a = alpha
	end
	function backend.dropGroup(_self: any, group: any)
		assert.truthy(group.alive, "dropped twice")
		group.shown, group.alive = false, false
	end
	local visible = backend.visible
	function backend.visible(): { any }
		local out = {}
		for _, sprite in visible() do
			if sprite.look ~= "group" then
				table.insert(out, sprite)
				continue
			end
			local cos, sin = math.cos(math.rad(sprite.rotation)), math.sin(math.rad(sprite.rotation))
			for n = 1, sprite.count do
				local one = sprite.members[n]
				if one.a == 0 then
					continue
				end
				assert.truthy(one.dx ~= nil, "it was told its place again")
				one.x, one.y = sprite.x + cos * one.dx - sin * one.dy, sprite.y + sin * one.dx + cos * one.dy
				one.rotation, one.level = one.turn + sprite.rotation, sprite.level + n / 1000
				table.insert(out, one)
			end
		end
		return out
	end
end

local function rig(list: any, kept: boolean, groups: boolean?): Rig
	local backend = recording()
	if groups then
		grouped(backend)
	end
	if kept then
		list.pictures = Pictures.new()
	end
	local whites = {
		get = function(_self: any, name: string, u: number, v: number, u2: number, v2: number): any
			return `white {name} {u} {v} {u2} {v2}`
		end,
	}
	-- One object for each, as Whites gives.
	local objects: { [string]: any } = {}
	local get = whites.get
	whites.get = function(self: any, name: string, u: number, v: number, u2: number, v2: number): any
		local key = get(self, name, u, v, u2, v2)
		objects[key] = objects[key] or { key = key }
		return objects[key]
	end
	return { list = list, backend = backend, sprites = SpriteFrame.new(backend, { whites = whites :: any }) }
end

-- Draws units into a rig's list as Renderer.drawEntity does, and shows it.
local function frame(one: Rig, units: { any }, before: (() -> ())?)
	local list = one.list
	local was = Core.batch
	Core.batch = list
	list:begin()
	list:setSort(true)
	if before ~= nil then
		before()
	end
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
	one.sprites:show(list, X - 200, Y - 200, X + 200, Y + 200, 4)
	Core.batch = was
end

local function about(value: number): number
	return math.round(value * 50) / 50 + 0
end

local function nameOf(sprite: any): string
	local look = sprite.look
	local object = look.object
	return `{look.kind} {look.image or (object and object.key)} {look.u} {look.v} {look.u2} {look.v2}`
end

local function near(a: number, b: number, by: number): boolean
	return math.abs(a - b) <= by
end

local function same(a: any, b: any): boolean
	local turned = math.abs((a.rotation - b.rotation + 180) % 360 - 180)
	-- A round shadow under a weapon turns with it, and looks the same.
	local round = string.find(a.name, "circle-shadow", 1, true) ~= nil
	return a.name == b.name
		and near(a.x, b.x, 0.02)
		and near(a.y, b.y, 0.02)
		and near(a.width, b.width, 0.01)
		and near(a.height, b.height, 0.01)
		and (round or turned < 0.05 or turned > 359.95)
		and (a.name == "rect" or (a.flipX == b.flipX and a.flipY == b.flipY))
		and near(a.r, b.r, 0.005)
		and near(a.g, b.g, 0.005)
		and near(a.b, b.b, 0.005)
		and near(a.a, b.a, 0.005)
end

local function seen(one: Rig): { any }
	local out = one.backend.visible()
	for _, sprite in out do
		sprite.name = nameOf(sprite)
	end
	table.sort(out, function(a, b): boolean
		return a.level < b.level
	end)
	return out
end

-- Whether two turned boxes lie on each other: not if they are apart along a side of either.
local function touch(a: any, b: any): boolean
	if a.look.kind == "triangle" or b.look.kind == "triangle" then
		-- One fills half of its box, so this can't say.
		return false
	end
	local dx, dy = b.x - a.x, b.y - a.y
	for _, along in { a.rotation, a.rotation + 90, b.rotation, b.rotation + 90 } do
		local function half(s: any): number
			local angle = math.rad(s.rotation - along)
			return (math.abs(math.cos(angle)) * s.width + math.abs(math.sin(angle)) * s.height) / 2
		end
		local angle = math.rad(along)
		if math.abs(dx * math.cos(angle) + dy * math.sin(angle)) >= half(a) + half(b) - 0.05 then
			return false
		end
	end
	return true
end

local function told(s: any): string
	return `{s.name} at {about(s.x)}, {about(s.y)} level {s.level} size {about(s.width)}, {about(s.height)} turned {about(
		s.rotation
	)} flipped {s.flipX}, {s.flipY} color {about(s.r)}, {about(s.g)}, {about(s.b)}, {about(s.a)}`
end

-- Whether two rigs show the same, or what differs.
local function differ(plain: Rig, kept: Rig): string?
	local all, others = seen(plain), seen(kept)
	if #all ~= #others then
		return `{#others} sprites, not {#all}`
	end
	-- Each one's twin, of which there may be several alike: the lowest that isn't taken.
	local twins: { any }, taken: { [any]: boolean } = {}, {}
	for i, sprite in all do
		for _, other in others do
			if not taken[other] and same(sprite, other) then
				twins[i], taken[other] = other, true
				break
			end
		end
		if twins[i] == nil then
			local left = {}
			for _, other in others do
				if other.name == sprite.name then
					table.insert(left, told(other))
				end
			end
			return `no {told(sprite)}, but {table.concat(left, "; ")}`
		end
	end
	for i, a in all do
		for j = i + 1, #all do
			local b = all[j]
			if a.level < b.level and twins[i].level >= twins[j].level and touch(a, b) then
				return `{told(twins[i])} isn't under {told(twins[j])}`
			end
		end
	end
	return nil
end

-- What may happen to a unit from one frame to the next, a few of them at once.
local function change(unit: any, rand: any)
	local kind = unit.type
	unit.hitTime = math.max(unit.hitTime - 0.3, -1)
	unit.healTime = math.max(unit.healTime - 0.3, 0)
	if rand:chance(0.4) then
		unit.shieldAlpha, unit.itemTime, unit.drownTime = 0, 0, 0
	end
	Time.time += 1
	local changes: { () -> () } = {
		function()
			unit.x += rand:range(6)
			unit.y += rand:range(6)
		end,
		function()
			unit.rotation = rand:random(360)
		end,
		function()
			if unit.walkTime ~= nil then
				unit.walkTime = rand:random(500)
			elseif unit.treadTime ~= nil then
				unit.treadTime = rand:random(500)
			end
		end,
		function()
			if unit.baseRotation ~= nil then
				unit.baseRotation = rand:random(360)
			end
		end,
		function()
			if kind.flying or kind.canBoost then
				unit.elevation = if rand:chance(0.5) then 1 else rand:random(1)
			end
		end,
		function()
			unit.hitTime = 1
		end,
		function()
			unit.healTime = 1
		end,
		function()
			unit.health = unit.maxHealth * (if rand:chance(0.5) then 1 else rand:random(1))
		end,
		function()
			unit.drownTime = rand:random(1)
			unit.lastDrownFloor = if rand:chance(0.5) then Vars.content:block("deep-water") else nil
		end,
		function()
			unit.team = if unit.team == Team.sharded then Team.crux else Team.sharded
		end,
		function()
			unit.shieldAlpha = 1
		end,
		function()
			unit.itemTime = 1
			unit.stack.item, unit.stack.amount = Vars.content:item("copper"), 5
		end,
	}
	for _, mount in unit.mounts do
		table.insert(changes, function()
			mount.rotation = rand:random(360)
		end)
		table.insert(changes, function()
			mount.recoil = if rand:chance(0.5) then 0 else rand:random(1)
		end)
		table.insert(changes, function()
			mount.heat = if rand:chance(0.5) then 0 else rand:random(1)
		end)
		table.insert(changes, function()
			mount.warmup, mount.reload = rand:random(1), rand:random(1)
		end)
	end
	if unit.legs ~= nil then
		for _, leg in unit.legs do
			table.insert(changes, function()
				leg.base:add(rand:range(3), rand:range(3))
			end)
			table.insert(changes, function()
				leg.joint:add(rand:range(3), rand:range(3))
			end)
			table.insert(changes, function()
				leg.moving, leg.stage = not leg.moving, rand:random(1)
			end)
		end
	end
	-- Often nothing, as most of what isn't its place is the same for a while.
	local many = if rand:chance(0.6) then 0 else rand:randomInt(1, 3)
	for _ = 1, many do
		changes[rand:randomInt(1, #changes)]()
	end
	if rand:chance(0.5) then
		changes[1]()
	end
	if rand:chance(0.3) then
		changes[2]()
	end
end

type Rigs = { plain: Rig, kept: { Rig }, notes: { { [any]: any } } }

-- Draws the units every way, from the same state: how the kept ones differ, or nil.
local function drawAll(rigs: Rigs, units: { any }): string?
	local alphas = {}
	for i, unit in units do
		alphas[i] = unit.shadowAlpha
	end
	frame(rigs.plain, units)
	for n, kept in rigs.kept do
		for i, unit in units do
			unit.shadowAlpha = alphas[i]
			-- Each has its own notes.
			unit.pictured = rigs.notes[n][unit]
		end
		frame(kept, units)
		for _, unit in units do
			rigs.notes[n][unit] = unit.pictured
		end
		local why = differ(rigs.plain, kept)
		if why ~= nil then
			return `{if n == 1 then "sprites" else "groups"}: {why}`
		end
	end
	return nil
end

local function world(run: (rigs: Rigs) -> ())
	local busy = busyworld.new(0, 900, 400)
	local time, pixelate = Time.time, Vars.renderer.pixelate
	local ok, why = pcall(function()
		-- The content loads its sprites once in a process, maybe for another spec, and knows by that atlas's error what it hasn't
		-- found: a dagger has no outline of its own.
		assert.equal(Core.atlas:has("dagger-outline"), false)
		Core.atlas.error = Vars.content:unit("dagger").outlineRegion
		busyworld.look(X, Y, 1)
		Draw.sclField = 1 / 4
		Vars.state.rules.lighting = false
		Draw.reset()
		run({
			plain = rig(DrawList.new(), false),
			kept = { rig(DrawList.new(), true), rig(DrawList.new(), true, true) },
			notes = { {}, {} },
		})
	end)
	Time.time, Vars.renderer.pixelate = time, pixelate
	busy.close()
	if not ok then
		error(why, 0)
	end
end

return keep({ Core, Vars, DrawList, Draw }, {
	["every unit of the content looks the same kept and drawn, whatever becomes of it"] = function()
		world(function(rigs)
			local rand: any = Rand.new(5)
			local pictured: { [string]: number } = {}
			for _, kind in Vars.content:units() do
				if kind.internal then
					continue
				end
				-- Two, so that one lies on the other.
				local units = { kind:spawn(Team.sharded, X, Y), kind:spawn(Team.crux, X + 5, Y + 3) }
				local count = 0
				for turn = 1, 60 do
					for _, unit in units do
						change(unit, rand)
					end
					local why = drawAll(rigs, units)
					if why ~= nil then
						error(`{kind.name}, frame {turn}: {why}`)
					end
					for _, unit in units do
						count += if unit.pictured ~= nil and unit.pictured.body ~= nil then 1 else 0
					end
				end
				pictured[kind.name] = count
				for _, unit in units do
					unit:remove()
				end
			end
			for _, name in { "dagger", "mace", "fortress", "nova", "atrax", "stell", "flare", "zenith", "mega" } do
				assert.truthy(pictured[name] >= 20, `{name} was kept {pictured[name]} times`)
			end
		end)
	end,

	["what more a unit has to show isn't kept, and it draws itself"] = function()
		world(function(rigs)
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, X, Y)
			local function kept(): boolean
				for _ = 1, 3 do
					local why = drawAll(rigs, { unit })
					if why ~= nil then
						error(why, 0)
					end
				end
				return unit.pictured ~= nil and unit.pictured.body ~= nil
			end
			assert.truthy(kept())
			for field, value in { shieldAlpha = 1, itemTime = 1, lastActive = {}, dead = true } :: { [string]: any } do
				local was = unit[field]
				unit[field] = value
				assert.equal(kept(), false, field)
				unit[field] = was
				assert.truthy(kept(), field)
			end
			-- A draw of its own: a look (Appearances), or a mod's.
			local drew = 0
			function unit.draw(self: any)
				drew += 1
				getmetatable(self).draw(self)
			end
			assert.equal(kept(), false)
			assert.equal(drew, 9)
			unit.draw = nil
			assert.truthy(kept())
			-- A type's, set as a game goes on, counts from the next atlas or for a new list.
			local kind = unit.type
			function kind.drawUnitCell(self: any, which: any)
				getmetatable(self).drawUnitCell(self, which)
			end
			for _, one in rigs.kept do
				one.list.pictures = Pictures.new()
			end
			assert.equal(kept(), false)
			kind.drawUnitCell = nil
			for _, one in rigs.kept do
				one.list.pictures = Pictures.new()
			end
			assert.truthy(kept())
			Vars.state.rules.lighting = true
			local function pictured(): boolean
				frame(rigs.kept[1], { unit })
				return unit.pictured ~= nil
			end
			assert.equal(pictured(), false)
			Vars.state.rules.lighting = false
		end)
	end,

	["whatever changes on a unit that stood still is seen at once"] = function()
		world(function(rigs)
			local water = Vars.content:block("deep-water")
			local function each(name: string, changes: { [string]: (unit: any) -> () })
				local unit = Vars.content:unit(name):spawn(Team.sharded, X, Y)
				for what, alter in changes do
					for _ = 1, 4 do
						assert.equal(drawAll(rigs, { unit }), nil)
					end
					assert.truthy(unit.pictured ~= nil and unit.pictured.body ~= nil, `{name} is kept before {what}`)
					if unit.baseRotation ~= nil then
						assert.truthy(unit.pictured.under ~= nil, `what is under {name} is kept before {what}`)
					end
					alter(unit)
					for frames = 1, 4 do
						local why = drawAll(rigs, { unit })
						if why ~= nil then
							error(`{name}, {what}, frame {frames}: {why}`, 0)
						end
					end
				end
				unit:remove()
			end
			local tile = Vars.world:tileWorld(X, Y)
			local floor = tile:floor()
			each("dagger", {
				type = function(unit)
					unit.type = Vars.content:unit("fortress")
					assert.equal(drawAll(rigs, { unit }), nil)
					unit.type = Vars.content:unit("dagger")
				end,
				floor = function(unit)
					tile:setFloor(water)
					assert.equal(unit:floorOn(), water)
					assert.equal(drawAll(rigs, { unit }), nil)
				end,
				dry = function()
					tile:setFloor(floor)
				end,
				drowning = function(unit)
					unit.drownTime, unit.lastDrownFloor = 0.5, water
				end,
				drownFloor = function(unit)
					unit.drownTime = 0.5
					unit.lastDrownFloor = setmetatable({ mapColor = Color.new(1, 0, 0, 1) }, { __index = water })
				end,
				walk = function(unit)
					unit.walkTime += 10
				end,
				turn = function(unit)
					unit.baseRotation += 30
				end,
			})
			each("atrax", {
				place = function(unit)
					-- Its feet stay.
					unit.x += 3
				end,
				placeY = function(unit)
					unit.y += 3
				end,
				turn = function(unit)
					unit.baseRotation += 30
				end,
				foot = function(unit)
					unit.legs[1].base.x += 4
				end,
				footY = function(unit)
					unit.legs[2].base.y += 4
				end,
				joint = function(unit)
					unit.legs[1].joint.x += 4
				end,
				jointY = function(unit)
					unit.legs[2].joint.y += 4
				end,
				step = function(unit)
					unit.legs[3].moving, unit.legs[3].stage = true, 0.4
				end,
				stage = function(unit)
					unit.legs[3].moving, unit.legs[3].stage = true, 0.6
				end,
			})
		end)
	end,

	["a unit without engines that rises is drawn anew, over the others from halfway up"] = function()
		world(function(rigs)
			local kind = Vars.content:unit("dagger")
			local engines = kind.engines
			kind.engines = engines:copy():clear()
			local units = { kind:spawn(Team.sharded, X, Y), kind:spawn(Team.crux, X + 5, Y) }
			local ok, why = pcall(function()
				for _, elevation in { 0, 0.2, 0.4, 0.6, 1, 0.3, 0 } do
					units[1].elevation = elevation
					for _ = 1, 4 do
						assert.equal(drawAll(rigs, units), nil)
					end
					assert.truthy(units[1].pictured.body ~= nil)
				end
			end)
			kind.engines = engines
			assert.truthy(ok, tostring(why))
		end)
	end,

	["what is drawn into the buffers for shields and beams isn't kept"] = function()
		world(function(rigs)
			local Layer: any = require("../../src/core/graphics/Layer")
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, X, Y)
			local weapon = unit.type.weapons:first()
			local was = weapon.layerOffset
			local ok, why = pcall(function()
				for _, layer in { Layer.shields, Layer.buildBeam, Layer.effect } do
					weapon.layerOffset = layer - unit.type:bodyLayer(unit)
					for _, one in rigs.kept do
						one.list.pictures = Pictures.new()
					end
					for _ = 1, 4 do
						assert.equal(drawAll(rigs, { unit }), nil)
					end
					assert.equal(unit.pictured.body ~= nil, layer == Layer.effect)
				end
			end)
			weapon.layerOffset = was
			assert.truthy(ok, tostring(why))
		end)
	end,

	["other sprites and another scale are drawn anew"] = function()
		world(function(rigs)
			local unit = Vars.content:unit("mace"):spawn(Team.sharded, X, Y)
			local function look()
				for _ = 1, 3 do
					local why = drawAll(rigs, { unit })
					if why ~= nil then
						error(why, 0)
					end
				end
				assert.truthy(unit.pictured.body ~= nil)
			end
			look()
			Draw.sclField = 1 / 3
			look()
			Draw.sclField = 1 / 4
			look()
			local region = unit.type.region
			local atlas = Core.atlas
			Core.atlas = setmetatable({}, { __index = atlas })
			unit.type.region = unit.type.shadowRegion
			local ok, why = pcall(look)
			Core.atlas, unit.type.region = atlas, region
			assert.truthy(ok, tostring(why))
			look()
		end)
	end,

	["a unit in fog, off the view or gone leaves nothing, and its sprites are used again"] = function()
		world(function(rigs)
			local a = Vars.content:unit("dagger"):spawn(Team.sharded, X, Y)
			local b = Vars.content:unit("dagger"):spawn(Team.crux, X + 9, Y)
			local function look(units: { any })
				for _ = 1, 3 do
					local why = drawAll(rigs, units)
					if why ~= nil then
						error(why, 0)
					end
				end
			end
			look({ a, b })
			local made = {}
			for n, kept in rigs.kept do
				made[n] = #kept.backend.sprites
			end
			look({ b })
			look({})
			for _, kept in rigs.kept do
				assert.equal(#kept.backend.visible(), 0)
			end
			look({ a, b })
			local fog = b.inFogTo
			function b.inFogTo(): boolean
				return true
			end
			look({ a, b })
			b.inFogTo = nil
			assert.equal(b.inFogTo, fog)
			look({ a, b })
			for _ = 1, 5 do
				a.x += 2000
				for _, kept in rigs.kept do
					a.pictured = rigs.notes[1][a]
					frame(kept, { a })
					assert.equal(#kept.backend.visible(), 0)
				end
				a.x -= 2000
				look({ a, b })
			end
			-- The first has no groups, so each sprite came back from its pool.
			assert.equal(#rigs.kept[1].backend.sprites, made[1])
			for _, kept in rigs.kept do
				kept.sprites:hide()
				assert.equal(#kept.backend.visible(), 0)
				kept.sprites:destroy()
				for _, sprite in kept.backend.sprites do
					assert.truthy(not sprite.alive)
				end
			end
		end)
	end,

	["what is under a body that walks is one group, whose labels keep what they show"] = function()
		world(function(rigs)
			local units = {}
			for i, name in { "dagger", "nova", "fortress", "atrax", "arkyid" } do
				units[i] = Vars.content:unit(name):spawn(Team.sharded, X - 120 + i * 40, Y)
			end
			local groups = rigs.kept[2]
			local looks, set = 0, groups.backend.setInGroup
			function groups.backend.setInGroup(self: any, group: any, n: number, look: any, ...: any)
				local member = group.members[n]
				if member == nil or member.look ~= look then
					looks += 1
				end
				set(self, group, n, look, ...)
			end
			-- Every step is another one, and a leg is shaded in half of them.
			local function walk(steps: number)
				for _ = 1, steps do
					Time.time += 3
					for _, unit in units do
						unit.x += 0.4
						if unit.walkTime ~= nil then
							unit.walkTime += 7
						end
						for n, leg in unit.legs or {} do
							leg.base.x += 0.4 + n % 3 / 5
							leg.joint.x += 0.4 + n % 2 / 5
							-- One that is lifted has a shadow.
							leg.moving, leg.stage = Time.time // 9 % 3 == n % 3, 0.5
						end
					end
					assert.equal(drawAll(rigs, units), nil)
				end
			end
			walk(20)
			looks = 0
			walk(20)
			assert.equal(looks, 0, "each label has shown its image before")

			-- Under it, its shadow and its body, and what is over the ground beside those of an atrax and an arkyid.
			for _, unit in units do
				unit.x += 1
			end
			local before = groups.backend.calls.moved
			groups.sprites:glide()
			rigs.plain.sprites:glide()
			local moves = groups.backend.calls.moved - before
			assert.truthy(moves <= #units * 4, `{moves} moves for {#units} units`)
			assert.equal(differ(rigs.plain, groups), nil)

			-- Out of sight, nothing of them is left, and they come back whole.
			local function go(by: number)
				for _, unit in units do
					unit.x += by
					for _, leg in unit.legs or {} do
						leg.base.x += by
						leg.joint.x += by
					end
				end
			end
			go(1000)
			assert.equal(drawAll(rigs, units), nil)
			assert.equal(#groups.backend.visible(), 0)
			go(-1000)
			walk(3)
		end)
	end,

	["whatever changes in a group of what is drawn anew is seen, one thing at a time"] = function()
		world(function(rigs)
			local entity = { x = X, y = Y }
			local function drawn(image: string, more: { [string]: any }?): any
				local one =
					{ image = image, x = 0, y = 0, width = 10, height = 6, turn = 0, color = Color.white, mix = 0 }
				for name, value in more or {} do
					one[name] = value
				end
				return one
			end
			local all =
				{ drawn("dagger-leg"), drawn("dagger-leg", { x = 4, turn = 30 }), drawn("dagger-base", { y = 3 }) }
			local function look(what: string)
				for n, one in { rigs.plain, rigs.kept[2] } do
					frame(one, {}, function()
						local list = one.list
						list:own(entity)
						Draw.z(50)
						if n == 2 then
							list.limbs[list.owned] = 50
						end
						for _, its in all do
							Draw.color(its.color)
							Draw.mixcol(Color.red, its.mix)
							local region = Core.atlas:find(its.image)
							if its.half then
								-- Another part of the same texture.
								region = TextureRegion.new(
									region.texture,
									region.u,
									region.v,
									(region.u + region.u2) / 2,
									region.v2
								)
							end
							Draw.rect(region, entity.x + its.x, entity.y + its.y, its.width, its.height, its.turn)
						end
						Draw.reset()
						list:own(nil)
					end)
				end
				assert.equal(differ(rigs.plain, rigs.kept[2]), nil, what)
				local groups = 0
				for _, sprite in rigs.kept[2].backend.sprites do
					groups += if sprite.look == "group" and sprite.shown then 1 else 0
				end
				assert.equal(groups, 1, what)
			end
			look("as it is")
			for n = 1, #all do
				for _, change in
					{
						{ "x", 2 },
						{ "y", -2 },
						{ "width", 9 },
						{ "height", 5 },
						{ "width", -9 },
						{ "height", -5 },
						{ "turn", 77 },
						{ "color", Color.green },
						{ "mix", 0.5 },
						{ "mix", 1 },
						{ "mix", 0 },
						{ "image", "nova-leg" },
						{ "half", true },
						{ "x", 40 },
						{ "y", -60 },
					} :: { { any } }
				do
					all[n][change[1]] = change[2]
					look(`{n}: {change[1]} {change[2]}`)
				end
			end
			-- One less, one more, and other ones.
			local last = table.remove(all, 2)
			look("without the second")
			table.insert(all, 1, last)
			look("with it as the first")
			for n = 1, 12 do
				table.insert(all, 1 + n % 3, drawn(if n % 2 == 0 then "atrax-foot" else "atrax-joint", { x = n }))
				look(`one more: {n}`)
			end
			all = { all[3], drawn("mace-leg") }
			look("nearly none of them")
			entity.x += 3
			look("elsewhere")
		end)
	end,

	["between two pictures, what is kept goes where its unit went"] = function()
		world(function(rigs)
			local units = {
				Vars.content:unit("dagger"):spawn(Team.sharded, X, Y),
				Vars.content:unit("fortress"):spawn(Team.crux, X + 30, Y),
			}
			for turn = 1, 6 do
				assert.equal(drawAll(rigs, units), nil)
				for _ = 1, 2 do
					units[1].x += 0.7
					units[2].y -= turn / 3
					rigs.plain.sprites:glide()
					for _, kept in rigs.kept do
						local before = kept.backend.calls.moved
						kept.sprites:glide()
						assert.truthy(kept.backend.calls.moved > before)
						assert.equal(differ(rigs.plain, kept), nil)
					end
				end
				units[2].rotation += 10
			end
			-- A group is one move for all that is in it.
			local function moved(one: Rig): number
				units[1].x += 1
				local before = one.backend.calls.moved
				one.sprites:glide()
				return one.backend.calls.moved - before
			end
			assert.equal(drawAll(rigs, units), nil)
			local alone, together = moved(rigs.kept[1]), moved(rigs.kept[2])
			assert.truthy(together <= alone - 4, `{together} moves, not {alone}`)
		end)
	end,

	["a unit that stands still is told nothing of, and one whose cell pulses only its color"] = function()
		world(function(rigs)
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, X, Y)
			for _ = 1, 3 do
				assert.equal(drawAll(rigs, { unit }), nil)
			end
			for _, kept in rigs.kept do
				local before = table.clone(kept.backend.calls)
				unit.pictured = rigs.notes[table.find(rigs.kept, kept) :: number][unit]
				frame(kept, { unit })
				assert.equal(kept.backend.calls, before)
			end
			unit.health = unit.maxHealth / 2
			assert.equal(drawAll(rigs, { unit }), nil)
			local before = table.clone(rigs.kept[1].backend.calls)
			for _ = 1, 5 do
				Time.time += 3
				assert.equal(drawAll(rigs, { unit }), nil)
			end
			local calls = rigs.kept[1].backend.calls
			assert.equal(calls.moved, before.moved)
			assert.equal(calls.size, before.size)
			assert.truthy(calls.color > before.color)
		end)
	end,

	["a picture that is cut, faded or drawn into something is taken apart"] = function()
		world(function(rigs)
			local unit = Vars.content:unit("dagger"):spawn(Team.sharded, X, Y)
			for _ = 1, 3 do
				assert.equal(drawAll(rigs, { unit }), nil)
			end
			unit.x += 7
			unit.rotation += 33
			-- Moved as a whole after a transform: the list's own.
			local function shifted(list: any)
				local was = Core.batch
				Core.batch = list
				list:setTransform(require("../../src/core/arc/math/Mat").new():setToTranslation(20, 10))
				Core.batch = was
			end
			for n, one in { rigs.plain, rigs.kept[1], rigs.kept[2] } do
				unit.pictured = if n == 1 then nil else rigs.notes[n - 1][unit]
				frame(one, { unit }, function()
					shifted(one.list)
				end)
			end
			assert.equal(differ(rigs.plain, rigs.kept[1]), nil)
			assert.equal(differ(rigs.plain, rigs.kept[2]), nil)
		end)
	end,
})
