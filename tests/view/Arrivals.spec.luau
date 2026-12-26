--!strict
-- Rodustry: original file (GPL-3.0).
-- Units that a client has never shown (src/view/Arrivals): only so many are in a picture that weren't in one before, whole ones, and all of them are soon.
local Arrivals: any = require("../../src/view/Arrivals")
local Bodies: any = require("../../src/view/Bodies")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Groups: any = require("../../src/core/gen/Groups")
local Pictures: any = require("../../src/view/Pictures")
local Strides: any = require("../../src/view/Strides")
local Team: any = require("../../src/core/game/Team")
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

return keep({ Core, Vars }, {
	["a picture takes in so many that were never shown, and keeps whoever was"] = function()
		world(function(one)
			Arrivals.MOST = 4
			local first = spawn(6, X)
			local before = Groups.unit:size()
			-- The first of a world has all.
			local all = #picture(one)
			assert.truthy(all >= 6)
			local units = spawn(10, X)
			assert.equal(Groups.unit:size(), before + 10)
			local seen: { [any]: boolean } = {}
			for _, count in { 4, 8, 10, 10 } do
				local drawn = picture(one)
				assert.equal(#drawn, all + count)
				local now = {}
				for _, unit in drawn do
					now[unit] = true
				end
				for unit in seen do
					assert.equal(now[unit], true)
				end
				seen = now
			end
			-- Out of view and back, all at once.
			for _, unit in units do
				unit.y += 4000
			end
			assert.equal(#picture(one), all)
			for _, unit in units do
				unit.y -= 4000
			end
			assert.equal(#picture(one), all + 10)
			-- One out of view isn't counted, and is new when it comes.
			local far = spawn(9, X + 4000)
			local near = spawn(3, X)
			assert.equal(#picture(one), all + 13)
			for _, unit in far do
				unit.x -= 4000
			end
			assert.equal(#picture(one), all + 17)
			-- The switch, while the game runs.
			Arrivals.MOST = nil
			assert.equal(#picture(one), all + 22)
			assert.truthy(first ~= nil and near ~= nil)
		end)
	end,

	["a player's unit is there at once, and one that a sheet had is never held back"] = function()
		world(function(one)
			picture(one)
			Arrivals.MOST = 0
			local before = #picture(one)
			local units = spawn(3, X)
			units[2].isPlayer = function(): boolean
				return true
			end
			Arrivals.note(units[3])
			local drawn = picture(one)
			assert.equal(#drawn, before + 2)
			assert.equal(table.find(drawn, units[1]), nil)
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
