--!strict
-- Rodustry: original file (GPL-3.0).
-- The quick part of tools/sight: a small world as the client shows it with all its short ways, beside the same one drawn whole. What is
-- seen of both has to be the same, and what isn't has to be noticed.
local Bursts: any = require("../../src/view/Bursts")
local Eye = require("../../tools/sight/Eye")
local Fx: any = require("../../src/core/content/Fx")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local compare = require("../../tools/sight/compare")

local function world(run: (eye: any) -> ())
	local eye = Eye.new({
		width = 480,
		height = 320,
		real = false,
		map = { width = 60, height = 60, blocks = { { block = "core-shard", x = 3, y = 3 } } },
		rules = { waveTimer = false, infiniteResources = false, canGameOver = false },
	})
	local ok, fault = xpcall(run, debug.traceback, eye)
	eye:close()
	if not ok then
		error(fault, 0)
	end
end

local function same(eye: any, what: string)
	local patches = eye:patches(4)
	assert.equal(if #patches == 0 then "" else `{what}: {compare.text(patches, 4)}`, "")
end

-- A crowd of a type, which stands.
local function crowd(name: string, count: number, y: number, team: any): { any }
	local units = {}
	for i = 1, count do
		local unit = Vars.content:unit(name):create(team)
		unit:set(190 + i * 20, y)
		unit.rotation = i * 50
		unit.controller.updateUnit = function() end
		unit.controller.updateMovement = function() end
		unit:add()
		table.insert(units, unit)
	end
	return units
end

return {
	["units, blocks and what hurts them are seen as drawing all of it shows them"] = function()
		world(function(eye)
			for x = 24, 34 do
				Vars.world:tile(x, 26):setBlock(Vars.content:block("conveyor"), Team.sharded, 0)
			end
			Vars.world:tile(28, 22):setBlock(Vars.content:block("duo"), Team.crux, 0)
			Vars.world:tile(32, 22):setBlock(Vars.content:block("lancer"), Team.sharded, 0)
			local units = {}
			for row, name in { "dagger", "mace" } do
				table.move(
					crowd(name, 5, 216 + row * 26, if row == 1 then Team.sharded else Team.crux),
					1,
					5,
					#units + 1,
					units
				)
			end
			-- At this zoom a sprite's pixel is one of the screen's.
			eye:look(250, 235, 4)
			-- Until they have a sheet.
			for _ = 1, 30 do
				eye:frame(1)
			end
			same(eye, "they stand")
			for _, unit in units do
				assert.truthy(eye.bodied[unit])
			end
			for i, unit in units do
				unit.hitTime = 1 - i % 3 / 4
				unit.health = unit.maxHealth * (1 - i % 4 * 0.2)
			end
			eye:frame(1)
			same(eye, "they are hit")
			for i, unit in units do
				if i % 5 > 2 then
					unit:remove()
				end
			end
			eye:look(262, 241, 4)
			eye:frame(1)
			same(eye, "fewer are left, from elsewhere")
		end)
	end,

	["effects are where and as they are drawn, and one that is off its place is noticed"] = function()
		world(function(eye)
			eye:look(250, 235, 4)
			local function burst()
				for i = 1, 70 do
					Fx.hitBulletSmall:at(180 + i % 10 * 14, 200 + i // 10 * 11, i * 37)
				end
			end
			burst()
			eye:step(3)
			burst()
			eye:step(3)
			same(eye, "bursts")
			local shown = 0
			for _ in eye.burst do
				shown += 1
			end
			assert.truthy(shown > 20)

			local again = Bursts.again
			function Bursts.again(own: any, list: any, entity: any): boolean
				return again(own, list, setmetatable({ x = entity.x + 2 }, { __index = entity }) :: any)
			end
			local ok, patches = pcall(eye.patches, eye, 4)
			Bursts.again = again
			assert.truthy(ok and #patches > 0)
		end)
	end,
}
