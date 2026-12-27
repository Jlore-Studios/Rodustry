--!strict
-- Rodustry: original file (GPL-3.0).
-- Units that a client has never shown (src/view/Arrivals): however many come at once, each is in the first picture where the server says, few of them as
-- they are and many as their icon, until their sheets are there, and no longer than so many ticks.
local Arrivals: any = require("../../src/view/Arrivals")
local Bodies: any = require("../../src/view/Bodies")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Groups: any = require("../../src/core/gen/Groups")
local Pictures: any = require("../../src/view/Pictures")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Strides: any = require("../../src/view/Strides")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local heap = require("../../tools/memory/heap")
local keep = require("../keep")
local sheetworld = require("./sheetworld")

local X, Y = sheetworld.X, sheetworld.Y

-- Draws a picture as a client does. Returns who drew itself.
local function picture(one: any): { any }
	local was, drawn = Core.batch, {}
	Core.batch = one.list
	one.list.pictures.strides:begin()
	one.list.pictures.bodies:begin()
	one.list:begin()
	one.list:setSort(true)
	Pictures.group(Groups.draw, function(entity: any)
		if entity.mounts ~= nil then
			table.insert(drawn, entity)
		end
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
	return drawn
end

local function spawn(count: number, x: number): { any }
	local units = {}
	for i = 1, count do
		units[i] = Vars.content:unit("dagger"):spawn(Team.crux, x + i % 5 * 8, Y + i // 5 * 8)
	end
	return units
end

-- As a record has it.
local function colorOf(color: any): number
	local bits = buffer.create(4)
	buffer.writef32(bits, 0, color:toFloatBits())
	return buffer.readu32(bits, 0)
end

local function world(run: (one: any) -> (), joins: boolean?)
	local most = Arrivals.MOST
	local ok, why = pcall(sheetworld.world, function(sheets: any)
		busyworld.look(X, Y, 1)
		local list: any = DrawList.new()
		list.pictures = Pictures.new()
		list.pictures.strides, list.pictures.bodies =
			Strides.new(sheets.strides.sheets), Bodies.new(sheets.bodies.sheets)
		list.filed = true
		if not joins then
			-- Each draws itself, whatever sheets there are.
			function list.pictures.join(): boolean
				return false
			end
		end
		run({ list = list })
	end)
	Arrivals.MOST = most
	assert.truthy(ok, tostring(why))
end

-- How many of the list's records are each unit's, whether the last lies where the unit is, and what color that has.
local function records(one: any): ({ [any]: number }, { [any]: boolean }, { [any]: number })
	local list = one.list
	local counts: { [any]: number }, there: { [any]: boolean } = {}, {}
	local colors: { [any]: number } = {}
	for r = 0, list.records - 1 do
		local owner = list.owners[r + 1]
		local unit = if owner ~= 0 then list.entities[owner] else nil
		if unit ~= nil and unit.mounts ~= nil then
			counts[unit] = (counts[unit] or 0) + 1
			if list:kind(r) == list.SPRITE then
				local x0, y0 = list:corner(r, 0)
				local _, _, color = list:corner(r, 1)
				colors[unit] = color
				local x2, y2 = list:corner(r, 2)
				there[unit] = math.abs((x0 + x2) / 2 - unit.x) < 0.01 and math.abs((y0 + y2) / 2 - unit.y) < 0.01
			end
		end
	end
	return counts, there, colors
end

return keep({ Core, Vars, Time }, {
	["many that are new are all there at once where they are, as an icon with the cell of its team, and few are as ever"] = function()
		world(function(one)
			Arrivals.MOST = 4
			spawn(6, X)
			-- The first picture of a world has all as they are.
			local before = #picture(one)
			assert.truthy(before >= 6)
			local few = spawn(4, X)
			assert.equal(#picture(one), before + 4)
			local many = spawn(20, X)
			assert.equal(#picture(one), before + 4)
			local counts, there, colors = records(one)
			local red = colorOf(Team.crux.color)
			for _, unit in many do
				assert.equal(counts[unit], 2)
				assert.equal(there[unit], true)
				-- Whose it is.
				assert.equal(colors[unit], red)
			end
			assert.truthy(counts[few[1]] ~= 1)
			-- They go on as they go.
			for i, unit in many do
				unit.x += i
				unit.rotation = i * 10
			end
			picture(one)
			counts, there = records(one)
			local stand = 0
			for _, unit in many do
				if counts[unit] == 2 then
					stand += 1
					assert.equal(there[unit], true)
				else
					assert.truthy(counts[unit] ~= nil)
				end
			end
			assert.truthy(stand >= 10, `{stand}`)
			-- The switch, while the game runs.
			Arrivals.MOST = nil
			assert.equal(#picture(one), before + 24)
		end)
	end,

	["one of the team whose color an icon has is one sprite, and has its cell too once it is hurt"] = function()
		world(function(one)
			picture(one)
			Arrivals.MOST = 0
			local units = {}
			for i = 1, 4 do
				units[i] = Vars.content:unit("dagger"):spawn(Team.sharded, X + i * 8, Y)
			end
			units[4].health /= 2
			picture(one)
			local counts, _, colors = records(one)
			assert.equal({ counts[units[1]], counts[units[3]], counts[units[4]] }, { 1, 1, 2 })
			assert.truthy(colors[units[4]] ~= colorOf(Team.sharded.color))
		end)
	end,

	["those that no sheet will have begin to draw themselves, so many in each picture"] = function()
		world(function(one)
			Arrivals.MOST = 4
			local before = #picture(one)
			for i = 1, 30 do
				Vars.content:unit("flare"):spawn(Team.crux, X + i % 6 * 8, Y + i // 6 * 8)
			end
			for i = 1, 6 do
				assert.equal(#picture(one), before + math.min(30, Arrivals.GROWS * i))
			end
		end)
	end,

	["nobody stands in for longer than LAST ticks, whatever becomes of the sheets"] = function()
		world(function(one)
			Arrivals.MOST = 4
			local before = #picture(one)
			-- They are asked for and never come.
			function one.list.pictures.strides.awaits(): boolean
				return false
			end
			function one.list.pictures.bodies.awaits(): boolean
				return false
			end
			local global = Time.globalTime
			spawn(20, X)
			for i = 0, 5 do
				Time.globalTime = global + Arrivals.LAST / 5 * i
				assert.equal(#picture(one), before)
			end
			for i = 1, 3 do
				Time.globalTime = global + Arrivals.LAST + i
				assert.equal(#picture(one), before + math.min(20, Arrivals.GROWS * i))
			end
			Time.globalTime = global
		end)
	end,

	["once its sheets are there a unit is drawn from them, and never as its icon again"] = function()
		world(function(one)
			Arrivals.MOST = 4
			picture(one)
			local many = spawn(20, X)
			local pictures = 0
			local stand
			repeat
				picture(one)
				pictures += 1
				stand = 0
				for _, unit in many do
					stand += if Arrivals.of(unit) == false then 1 else 0
				end
			until stand == 0 or pictures > 60
			assert.truthy(stand == 0 and pictures > 1, `{stand} after {pictures}`)
			assert.equal(one.list.pictures.crowds[many[1].type][Team.crux].bodies ~= nil, true)
			-- Whatever happens to them then: new ones beside them, and out of view and back.
			for _, unit in many do
				unit.y += 4000
			end
			picture(one)
			for _, unit in many do
				unit.y -= 4000
			end
			spawn(20, X)
			picture(one)
			for _, unit in many do
				assert.equal(Arrivals.of(unit), true)
			end
		end, true)
	end,

	["once a type's sheets are there, so many of its units change over in each picture, and all of them do"] = function()
		world(function(one)
			local before = Arrivals.CHANGES
			Arrivals.MOST, Arrivals.CHANGES = 4, 5
			local ok, why = pcall(function()
				picture(one)
				local many = spawn(20, X)
				local last, pictures = 0, 0
				repeat
					picture(one)
					pictures += 1
					local changed = 0
					for _, unit in many do
						changed += if Arrivals.of(unit) then 1 else 0
					end
					assert.truthy(changed - last <= 5, `{changed - last} changed at once`)
					last = changed
				until changed == 20 or pictures > 60
				assert.equal(last, 20)
				assert.truthy(pictures >= 5)
			end)
			Arrivals.CHANGES = before
			assert.truthy(ok, tostring(why))
		end, true)
	end,

	["a player's unit and a boss are as they are"] = function()
		world(function(one)
			picture(one)
			Arrivals.MOST = 0
			local units = spawn(3, X)
			units[2].isPlayer = function(): boolean
				return true
			end
			units[3]:apply(StatusEffects.boss, 1000)
			local before = {}
			for _, unit in picture(one) do
				before[unit] = true
			end
			assert.equal({ before[units[1]] == nil, before[units[2]], before[units[3]] }, { true, true, true })
		end)
	end,

	["it holds no world, and the next has a first picture of its own"] = function()
		local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
		keep({ Core, Vars }, {
			leave = function()
				world(function(one)
					Arrivals.MOST = 1
					picture(one)
					spawn(3, X)
					picture(one)
					probe[Vars.world.tiles] = "tiles"
				end)
			end,
		}).leave()
		-- Another world has its own first picture.
		world(function(one)
			Arrivals.MOST = 1
			spawn(5, X)
			assert.truthy(#picture(one) >= 5)
		end)
		heap.collect()
		local left = {}
		for _, name in probe do
			table.insert(left, name)
		end
		assert.equal(left, {})
	end,
})
