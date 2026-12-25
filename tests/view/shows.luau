--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs that draw the same units two ways (Pictures, Crowds): a list with a SpriteFrame on a backend that writes down what it is told, and
-- whether two of them show the same sprites, in the same places, sizes, turns and colors, and in the same order wherever two of them lie on
-- each other.
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Pictures: any = require("../../src/view/Pictures")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local assert = require("../assert")
local recording = require("../roblox/backend")

local shows = {}

export type Rig = { list: any, sprites: any, backend: any }

local X, Y = 360, 280

-- Gives a recording backend groups. visible() has what is in them as sprites.
local function grouped(backend: any)
	function backend.createGroup(_self: any): any
		local group = { look = "group", shown = false, alive = true, members = {}, count = 0 }
		table.insert(backend.sprites, group)
		return group
	end
	function backend.sizeGroup(_self: any, group: any, width: number, height: number, count: number)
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
		local one = group.members[n]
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
				one.x, one.y = sprite.x + cos * one.dx - sin * one.dy, sprite.y + sin * one.dx + cos * one.dy
				one.rotation, one.level = one.turn + sprite.rotation, sprite.level + n / 1000
				table.insert(out, one)
			end
		end
		return out
	end
end

function shows.rig(list: any, kept: boolean, groups: boolean?): Rig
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
function shows.frame(one: Rig, units: { any }, before: (() -> ())?)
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

local function same(a: any, b: any, shade: number): boolean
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
		and near(a.a, b.a, shade)
end

local function seen(one: Rig): { any }
	local out = one.backend.visible()
	for _, sprite in out do
		-- And which part of a sheet it shows.
		sprite.name = `{nameOf(sprite)} {sprite.u} {sprite.v} {sprite.u2} {sprite.v2}`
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

-- Whether two rigs show the same, or what differs. ordered: of which two the order counts, if not of all.
-- shade: how much their alphas may differ, if not by 0.005.
function shows.differ(plain: Rig, kept: Rig, ordered: ((a: any, b: any) -> boolean)?, shade: number?): string?
	local all, others = seen(plain), seen(kept)
	if #all ~= #others then
		return `{#others} sprites, not {#all}`
	end
	-- Each one's twin, of which there may be several alike: the lowest that isn't taken.
	local twins: { any }, taken: { [any]: boolean } = {}, {}
	for i, sprite in all do
		for _, other in others do
			if not taken[other] and same(sprite, other, shade or 0.005) then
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
			if
				a.level < b.level
				and twins[i].level >= twins[j].level
				and touch(a, b)
				and (ordered == nil or ordered(a, b))
			then
				return `{told(twins[i])} isn't under {told(twins[j])}`
			end
		end
	end
	return nil
end

return shows
