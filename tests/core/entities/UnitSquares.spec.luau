--!strict
-- Rodustry: original file (GPL-3.0).
-- Whom a client's bullet meets, from the squares that only hold the units where its bullets are (UnitSquares.among), held to a look at every unit.
local Rand: any = require("../../../src/core/arc/math/Rand")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local UnitSquares = require("../../../src/core/entities/UnitSquares")
local assert = require("../../assert")

type Unit = { id: number, team: number, x: number, y: number, hitSize: number }

-- Two teams whose trees wait to be filled, as a client's do.
local function crowd(chance: any): (any, { Unit })
	local present, all = Seq.new(), {}
	for team = 1, 2 do
		local units = Seq.new()
		for i = 1, 80 do
			local unit = {
				id = #all + 1,
				team = team,
				x = chance:random(600),
				y = chance:random(400),
				hitSize = if i % 20 == 0 then 60 else 6 + chance:random(20),
			}
			table.insert(all, unit)
			units:add(unit)
		end
		present:add({ team = { id = team }, units = units, treeWaits = true })
	end
	return present, all
end

local function ids(units: { any }): { number }
	local out = {}
	for i, unit in units do
		out[i] = unit.id
	end
	table.sort(out)
	return out
end

return {
	["a bullet meets everybody whose box overlaps its own, each once, wherever the squares end"] = function()
		local chance = Rand.new(0, 7)
		local met, several = 0, 0
		for _ = 1, 20 do
			local present, all = crowd(chance)
			local west, south = chance:random(300), chance:random(200)
			UnitSquares.begin(present, west, south, west + 200, south + 150)
			for _ = 1, 30 do
				local width, height = 4 + chance:random(60), 4 + chance:random(60)
				local x, y = west + chance:random(200 - width), south + chance:random(150 - height)
				local want = {}
				for _, unit in all do
					local half = unit.hitSize / 2
					if
						unit.team ~= 1
						and unit.x + half > x
						and unit.x - half < x + width
						and unit.y + half > y
						and unit.y - half < y + height
					then
						table.insert(want, unit)
					end
				end
				local got = Seq.new()
				if UnitSquares.empty(x, y, width, height, 1) then
					assert.equal(#want, 0)
				else
					assert.truthy(UnitSquares.among(x, y, width, height, 1, got))
				end
				local found = {}
				for i = 1, got.size do
					found[i] = got.items[i]
				end
				assert.equal(ids(found), ids(want))
				met += #want
				several += if #want > 1 then 1 else 0
			end
			UnitSquares.finish()
		end
		assert.truthy(met > 500 and several > 100, `{met} met, {several} times more than one`)
	end,

	["one that a hit moved is where it is now for the next bullet"] = function()
		local present, all = crowd(Rand.new(0, 9))
		UnitSquares.begin(present, 0, 0, 600, 400)
		UnitSquares.empty(0, 0, 8, 8, 1)
		local moved = all[100]
		for _, unit in all do
			unit.x, unit.y = 500, 300
		end
		moved.x, moved.y = 20, 20
		UnitSquares.touched()
		local got = Seq.new()
		-- Nobody says who is there before all were looked at again.
		assert.equal(UnitSquares.among(16, 16, 8, 8, 1, got), false)
		assert.equal(UnitSquares.empty(16, 16, 8, 8, 1), false)
		assert.truthy(UnitSquares.among(16, 16, 8, 8, 1, got))
		assert.equal(got.size, 1)
		assert.equal(got.items[1], moved)
		UnitSquares.finish()
	end,

	["without edges, as on a server, only the trees tell"] = function()
		local present = crowd(Rand.new(0, 3))
		UnitSquares.begin(present)
		UnitSquares.empty(0, 0, 100, 100, 1)
		assert.equal(UnitSquares.among(0, 0, 100, 100, 1, Seq.new()), false)
		UnitSquares.finish()
	end,
}
