--!strict
-- Rodustry: original file (GPL-3.0).
-- While a world is made nobody is woken (Idle.making), since nobody rests and nobody follows or watches another: here each building that is told of
-- a change meanwhile is asked, in a new world and in one that comes after another whose buildings rested.
local Api = require("../../../src/api")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

local function base(): { any }
	local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation or 0 })
	end
	for x = 5, 15 do
		place("conveyor", x, 5)
		place("conduit", x, 8)
		place("copper-wall-large", x * 2, 20)
	end
	place("container", 17, 5)
	place("unloader", 19, 5)
	place("mender", 20, 5)
	place("bridge-conveyor", 5, 12)
	place("bridge-conveyor", 8, 12)
	place("solar-panel", 12, 12)
	place("battery", 13, 12)
	place("power-node", 14, 12)
	place("duo", 21, 5)
	place("silicon-smelter", 25, 12)
	return blocks
end

return keep({ Idle, Vars }, {
	["nobody has to be woken as a world is made"] = function()
		local changed, making = Idle.changed, Idle.making
		local now, told, rested = false, 0, 0
		local wrong: { string } = {}
		Idle.making = function(is: boolean)
			now = is
			making(is)
		end
		Idle.changed = function(build: any)
			changed(build)
			if now then
				told += 1
				local idle = Groups.build.idle
				local place = (build.index__build or -1) + 1
				local items = build.items
				if
					Idle.rests(build) and place > 0
					or (place > 0 and idle.untils[place] ~= 0)
					or rawget(build, "followers")
					or (items ~= nil and (items.watch or items.watchKinds))
				then
					table.insert(wrong, build.block.name)
				end
			end
		end
		local ok, err = xpcall(function()
			for round = 1, 3 do
				told = 0
				local world = Api.createWorld({ map = { width = 50, height = 50, blocks = base() }, seed = round })
				assert.equal(now, false)
				assert.truthy(told > 100, tostring(told))
				for _ = 1, 200 do
					world:step()
				end
				for _, build in Groups.build do
					if Idle.rests(build) then
						rested += 1
					end
				end
				world:close()
			end
		end, debug.traceback)
		Idle.changed, Idle.making = changed, making
		assert.equal(ok, true, tostring(err))
		assert.equal(wrong, {})
		assert.truthy(rested > 0, "or it shows nothing")
	end,

	["a world that failed as it was made leaves the next one awake"] = function()
		local world = Api.createWorld({ map = { width = 20, height = 20, blocks = {} }, seed = 1 })
		Idle.making(true)
		Vars.world:beginMapLoad()
		local woken = 0
		Idle.changed({
			block = { name = "duo" },
			wakeLinked = function()
				woken += 1
			end,
		})
		Vars.world:setGenerating(false)
		Idle.making(false)
		world:close()
		assert.equal(woken, 1)
	end,
})
