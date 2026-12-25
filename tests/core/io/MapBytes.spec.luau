--!strict
-- Rodustry: original file (GPL-3.0).
-- What is kept of the map's writing (MapBytes) says what SaveVersion.writeMap says without it, to the byte, whatever has happened to the
-- tiles in between; and it is kept, so that little is written again.
local Api = require("../../../src/api")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream") :: any
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream") :: any
local Core: any = require("../../../src/core/arc/Core")
local DataInputStream = require("../../../src/core/java/DataInputStream") :: any
local DataOutputStream = require("../../../src/core/java/DataOutputStream") :: any
local MapBytes = require("../../../src/core/io/MapBytes") :: any
local Rand = require("../../../src/core/arc/math/Rand") :: any
local SaveIO: any = require("../../../src/core/io/SaveIO")
local Team: any = require("../../../src/core/game/Team")
local Tile: any = require("../../../src/core/world/Tile")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

-- Odd ones, so that neither a row nor the map ends where a section does.
local WIDTH, HEIGHT = 101, 87

local function create(): any
	return Api.createWorld({
		map = {
			width = WIDTH,
			height = HEIGHT,
			ground = {
				{ x = 4, y = 4, x2 = 8, y2 = 8, overlay = "ore-copper" },
				{ x = 30, y = 10, x2 = 60, y2 = 30, floor = "sand-floor" },
			},
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 80, y = 70, team = "crux" },
				{ block = "duo", x = 14, y = 10 },
				{ block = "router", x = 16, y = 10 },
			},
		},
		seed = 3,
	})
end

local function closing(fn: (world: any) -> ()): () -> ()
	return function()
		local world = create()
		local ok, err = (pcall :: any)(fn, world)
		world:close()
		if not ok then
			error(err, 0)
		end
	end
end

local function written(): buffer
	local out = ByteArrayOutputStream.new()
	SaveIO.getSaveWriter():writeMap(DataOutputStream.new(out))
	return out:toByteArray()
end

-- Compares what is kept with what is written without it.
local function same(what: string)
	local tiles = Vars.world.tiles
	local kept = tiles.kept
	assert.truthy(kept ~= nil, `{what}: it is kept`)
	local with = written()
	assert.truthy(tiles.kept == kept, `{what}: and goes on being`)
	tiles.kept = nil
	local without = written()
	tiles.kept = kept
	assert.truthy(buffer.tostring(with) == buffer.tostring(without), `{what}: the same bytes`)
end

-- How many sections are to be written again.
local function stale(): number
	local count = 0
	for _, bytes in Vars.world.tiles.kept.blocks do
		if not bytes then
			count += 1
		end
	end
	return count
end

local function block(name: string): any
	return Vars.content:block(name)
end

local CHANGES: { { name: string, change: () -> () } } = {
	{
		name = "a building placed",
		change = function()
			Vars.world:tile(40, 40):setNet(block("router"), Team.sharded, 0)
		end,
	},
	{
		name = "a big one, over a section's edge and over another",
		change = function()
			Vars.world:tile(14, 10):setBlock(block("thorium-reactor"), Team.sharded, 0)
		end,
	},
	{
		name = "a building gone",
		change = function()
			Vars.world:tile(14, 10):setAir()
		end,
	},
	{
		-- Its center is the 3060th tile and the row above it begins with the 3160th: sections are of 1024. The wall is the 3072nd, so the
		-- next section begins there with and without it.
		name = "a big one whose upper row is another section's",
		change = function()
			Vars.world:tile(42, 30):setBlock(block("copper-wall"), Team.sharded, 0)
			Vars.world:tile(30, 30):setBlock(block("thorium-reactor"), Team.sharded, 0)
		end,
	},
	{
		name = "and that one gone",
		change = function()
			Vars.world:tile(30, 30):setAir()
		end,
	},
	{
		name = "one of its other tiles taken",
		change = function()
			Vars.world:tile(50, 50):setBlock(block("thorium-reactor"), Team.sharded, 0)
			same("a reactor")
			Vars.world:tile(51, 51):setBlock(block("copper-wall"), Team.crux, 0)
		end,
	},
	{
		name = "a building killed",
		change = function()
			Vars.world:build(80, 70):kill()
		end,
	},
	{
		name = "a wall of the map's",
		change = function()
			Vars.world:tile(0, 0):setBlock(block("stone-wall"))
			Vars.world:tile(WIDTH - 1, HEIGHT - 1):setBlock(block("stone-wall"))
		end,
	},
	{
		name = "a floor",
		change = function()
			Vars.world:tile(70, 20):setFloor(block("grass"))
		end,
	},
	{
		name = "an overlay",
		change = function()
			Vars.world:tile(71, 20):setOverlay(block("ore-lead"))
		end,
	},
	{
		name = "an overlay that nobody hears of",
		change = function()
			Vars.world:tile(72, 20):setOverlayQuiet(block("spawn"))
		end,
	},
	{
		name = "a floor with data of its own under none",
		change = function()
			Vars.world:tile(73, 20):setFloor(block("colored-floor"))
		end,
	},
	{
		name = "that data, which nobody says",
		change = function()
			Vars.world:tile(73, 20).extraData = 0x12345678
			Vars.world:tile(73, 20).data = 5
			Vars.world:tile(73, 20).floorData = 6
			Vars.world:tile(73, 20).overlayData = 7
		end,
	},
	{
		name = "a building on it, and beside its center",
		change = function()
			Vars.world:tile(74, 21):setBlock(block("thorium-reactor"), Team.sharded, 0)
			same("beside its center")
			Vars.world:tile(74, 21):setAir()
			Vars.world:tile(73, 20):setBlock(block("router"), Team.sharded, 0)
		end,
	},
	{
		name = "another tile",
		change = function()
			Vars.world.tiles:set(75, 20, Tile.new(75, 20, block("grass"), block("air"), block("stone-wall")))
			Vars.world.tiles:seti(20 * WIDTH + 76, Tile.new(76, 20, block("grass"), block("air"), block("stone-wall")))
		end,
	},
	{
		name = "a block that another stands for",
		change = function()
			Vars.world:tile(75, 20):updateBlockReference(block("dirt-wall"))
		end,
	},
	{
		name = "what buildings hold",
		change = function()
			local router = Vars.world:build(16, 10)
			router.health -= 1
			router.items:add(Vars.content:item("lead"), 1)
			Vars.world:build(10, 10).items:add(Vars.content:item("sand"), 70000)
		end,
	},
}

return keep({ Core, Vars }, {
	["whatever changes on the map, the kept bytes are the ones that it is written with"] = closing(function(world: any)
		MapBytes.keep()
		same("the first time")
		assert.equal(stale(), 0)
		same("nothing changed")
		for _, one in CHANGES do
			one.change()
			same(one.name)
		end
		world:step(30)
		same("some time later")
	end),

	["wherever runs end, and however many tiles change"] = closing(function(_world: any)
		MapBytes.keep()
		local rand = Rand.new(7)
		local walls = { "air", "stone-wall", "copper-wall", "air" }
		local floors = { "grass", "stone", "stone", "colored-floor" }
		local overlays = { "air", "ore-lead", "air" }
		for turn = 1, 150 do
			-- One row more often than the others: sections begin and end in it.
			for _ = 1, rand:randomInt(1, 4) do
				local at = if turn % 2 == 0
					then rand:randomInt(0, 7) * 1024 + rand:randomInt(-2, 258)
					else rand:randomInt(0, WIDTH * HEIGHT - 1)
				local tile = Vars.world.tiles:geti(math.clamp(at, 0, WIDTH * HEIGHT - 1))
				local what = rand:randomInt(0, 3)
				if what <= 1 then
					tile:setBlock(block(walls[rand:randomInt(1, #walls)]), Team.sharded, 0)
				elseif what == 2 then
					tile:setFloor(block(floors[rand:randomInt(1, #floors)]))
				else
					tile:setOverlay(block(overlays[rand:randomInt(1, #overlays)]))
				end
			end
			same(`turn {turn}`)
		end
	end),

	["only what changed is written again"] = closing(function(_world: any)
		MapBytes.keep()
		written()
		Vars.world:tile(60, 45):setNet(block("router"), Team.sharded, 0)
		assert.truthy(
			stale() >= 1 and stale() <= 2,
			"the section that it is in, and the one before if it may have seen it"
		)
		local kept = Vars.world.tiles.kept
		local before = table.clone(kept.blocks)
		written()
		local again = 0
		for section, bytes in kept.blocks do
			again += if bytes ~= before[section] then 1 else 0
		end
		assert.truthy(again <= 3, `{again} of {#kept.blocks} sections were written again`)
	end),

	["nothing is kept of a map that is made, nor of an editor's"] = closing(function(_world: any)
		local world = Vars.world
		MapBytes.keep()
		assert.truthy(world.tiles.kept ~= nil)
		world:beginMapLoad()
		assert.equal(world.tiles.kept, nil)
		MapBytes.keep()
		assert.equal(world.tiles.kept, nil, "not while it is made")
		world:setGenerating(false)
		local rules = Vars.state.rules
		local was = rules.editor
		rules.editor = true
		MapBytes.keep()
		rules.editor = was
		assert.equal(world.tiles.kept, nil, "not an editor's")
		MapBytes.keep()
		assert.truthy(world.tiles.kept ~= nil)
	end),

	["a player's world is written with it, and read as it is"] = closing(function(world: any)
		local reader = Api.packetReader()
		assert.equal(
			{ world:join({ id = "a", name = "a", client = true, deltas = true, names = reader.names }) },
			{ true }
		)
		assert.truthy(Vars.world.tiles.kept ~= nil)
		same("after one joined")
		local stream = DataInputStream.new(ByteArrayInputStream.new(written()))
		assert.equal(stream:readShort(), WIDTH)
		assert.equal(stream:readShort(), HEIGHT)
	end),
})
