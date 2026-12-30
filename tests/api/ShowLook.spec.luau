--!strict
-- Rodustry: original file (GPL-3.0).
-- A show of which a host says where somebody looks (World.look): the battles that nobody sees rest, and nothing pushes who is in them.
local Api = require("../../src/api")
local assert = require("../assert")
local Core: any = require("../../src/core/arc/Core")
local Groups: any = require("../../src/core/gen/Groups")
local keep = require("../keep")
local Vars: any = require("../../src/core/Vars")

local function playing(test: (world: Api.World) -> ()): () -> ()
	return function()
		local world = Api.createWorld({ mode = "show", seed = 5, config = { ready = 90 } })
		local ok, err = pcall(test, world)
		world:close()
		if not ok then
			error(err, 0)
		end
	end
end

-- Those whom the units' physics know, by their ids.
local function pushed(): { [number]: boolean }
	local out = {}
	for _, ref in Vars.unitPhysics.refs do
		assert.equal(out[ref.entity.id], nil, "it is in there twice")
		out[ref.entity.id] = true
	end
	return out
end

return keep({ Core, Vars }, {
	["who rests isn't pushed, and is again once somebody looks"] = playing(function(world)
		local views = world:views()
		world:step(100)
		local before = world:status().units
		world:look({ views[1] })
		world:step(1)
		local here: { any } = {}
		for _, unit in Groups.unit do
			table.insert(here, unit)
		end
		assert.truthy(#here > 0 and #here < before, `{#here} of {before}`)
		local known, count = pushed(), 0
		for _ in known do
			count += 1
		end
		for _, unit in here do
			assert.equal(known[unit.id] == true, unit.type.physics, unit.type.name)
			count -= if known[unit.id] then 1 else 0
		end
		assert.equal(count, 0, "one that rests is known")
		world:step(30)
		-- All at once, and in the same moment back and forth.
		world:look(nil)
		world:look({ views[2] })
		world:look(nil)
		world:step(1)
		known = pushed()
		for _, unit in Groups.unit do
			assert.equal(known[unit.id] == true, unit.type.physics, unit.type.name)
		end
		assert.truthy(world:status().units >= before - 2)
	end),

	["the rock between the battles is none's, and with nobody who looks all of them rest"] = function()
		local world = Api.createWorld({ mode = "show", seed = 5, config = { ready = 2 } })
		local ok, err = pcall(function()
			local function goOn(places: { any }): number
				world:look(places)
				-- Those that aren't ready yet come first, one after another.
				world:step(8)
				return world:status().units
			end
			local views = world:views()
			world:step(300)
			local all = world:status().units
			assert.truthy(all > 0)
			for name, places in
				{
					middle = { { x = 128, y = 92, width = 8, height = 4 } },
					nobody = {},
					left = { { x = 5, y = 92, width = 2, height = 4 } },
				} :: { [string]: { any } }
			do
				assert.equal(goOn(places), 0, name)
				assert.equal(#Groups.build.idle.only, 0, name)
			end
			-- What is seen up to its last tile is, and a view is its battle alone.
			for i, view in views do
				local count = 0
				local toMiddle = if view.x < 128 then 1 else -1
				world:look({ view })
				count = #Groups.build.idle.only
				assert.truthy(count > 0, view.name)
				world:look({ { x = view.x + toMiddle * 54, y = view.y, width = 1, height = 1 } })
				assert.equal(#Groups.build.idle.only, count, `{i}: its edge`)
			end
		end)
		world:close()
		if not ok then
			error(err, 0)
		end
	end,

	["worlds of which the same is seen are the same, and others aren't"] = function()
		local hashes = {}
		for turn, at in { 2, 2, 3 } do
			playing(function(world)
				world:look({ world:views()[at] })
				world:step(200, 2)
				hashes[turn] = world:hash()
			end)()
		end
		assert.equal(hashes[1], hashes[2])
		assert.truthy(hashes[1] ~= hashes[3])
	end,

	["what isn't a place is an error, and other worlds have nothing that rests"] = function()
		playing(function(world: any)
			for _, bad in
				{ 3, { 3 }, { { x = 1, y = 2, width = 3 } }, { { x = 0 / 0, y = 1, width = 2, height = 2 } } } :: { any }
			do
				assert.errors(function()
					world:look(bad)
				end, "World: ")
			end
		end)()
		local world: any = Api.createWorld({ map = { width = 20, height = 20 } :: any, seed = 1 })
		world:look({ { x = 1, y = 1, width = 3, height = 3 } })
		assert.equal(Groups.build.idle.only, nil)
		world:close()
	end,
})
