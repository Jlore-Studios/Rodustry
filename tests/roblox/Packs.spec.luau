--!strict
-- Rodustry: original file (GPL-3.0).
-- Content packs: what content an asset shows (roblox/server/ContentFilter), what of a pack a player gets
-- (roblox/server/Packs), and the client's end (roblox/client/Packs).

local assert = require("../assert")
local fs = require("@lune/fs")
local host = require("./host")
local hosted = require("./hosted")
local json = require("../../tools/json")
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local Api = require("../../src/api")
local ContentType = require("../../src/core/ctype/ContentType")
local Core = require("../../src/core/arc/Core")
local Sprites = require("../../src/view/Sprites")
local Vars = require("../../src/core/Vars") :: any

local function image(name: string): any
	return { image = `rbxassetid://{name}`, width = 32, height = 32 }
end

local function names(of: { [string]: any }): { string }
	local out = {}
	for name in of do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

local function children(of: any): { string }
	local out = {}
	for _, child in of:GetChildren() do
		table.insert(out, child.Name)
	end
	table.sort(out)
	return out
end

-- A server with these packs, whose content is loaded, and a player's machine.
local function setup(packs: { any }, world: (() -> any)?): any
	local it: any = { now = 0, planets = nil }
	local server = host.new()
	it.Packs = server.load("roblox/server/Packs")
	it.packs = it.Packs.new(packs, function(): { string }?
		return it.planets
	end, function(): number
		return it.now
	end, world)
	server.makers.RemoteFunction = function(): any
		it.remote = {}
		return it.remote
	end
	it.packs:serve()
	assert.truthy(it.remote.Parent ~= nil)
	it.player = roblox.Instance.new("Folder")
	it.gui = roblox.Instance.new("Folder")
	it.gui.Name = "PlayerGui"
	it.gui.Parent = it.player
	-- A Player isn't an Instance that Lune can make, so it is a folder that has a UserId.
	it.player = setmetatable({ UserId = 7 }, {
		__index = function(_self: any, name: string): any
			assert.equal(name, "FindFirstChild")
			return function(_player: any, child: string): any
				return it.gui.Parent:FindFirstChild(child)
			end
		end,
	})
	local machine = host.new()
	it.asked = {}
	machine.replicated.RodustryPacks = {
		InvokeServer = function(_self: any, name: any): any
			table.insert(it.asked, name or "list")
			return it.remote.OnServerInvoke(it.player, name)
		end,
	}
	it.assets = machine.load("roblox/client/render/Assets").new()
	it.client = machine.load("roblox/client/Packs").new(it.assets)
	return it
end

local SPRITES = {
	duo = image("duo"),
	["duo-top"] = image("duo-top"),
	breach = image("breach"),
	["block-breach-ui"] = image("block-breach-ui"),
	["item-beryllium"] = image("item-beryllium"),
	["item-graphite"] = image("item-graphite"),
	button = image("button"),
}

local function withContent(run: () -> ())
	return function()
		local world =
			Api.createWorld({ map = { width = 10, height = 10, blocks = { { block = "core-shard", x = 5, y = 5 } } } })
		local ok, err = xpcall(run, function(problem: any): string
			return `{problem}\n{debug.traceback()}`
		end)
		world:close()
		if not ok then
			error(err, 0)
		end
	end
end

return keep({ Core, Vars }, {
	["a sprite's name says whose it is"] = withContent(function()
		local filter = host.new().load("roblox/server/ContentFilter").new()
		local function of(name: string): { string }?
			local contents = filter:contentOf(name)
			if contents == nil then
				return nil
			end
			local out = {}
			for i, content in contents do
				out[i] = `{content:getContentType().name} {content.name}`
			end
			return out
		end
		for name, content in
			{
				duo = "block duo",
				["duo-top"] = "block duo",
				["block-duo-full"] = "block duo",
				["conveyor-0-1"] = "block conveyor",
				-- The longest name counts: there is a block "duct" too.
				["duct-bridge-top"] = "block duct-bridge",
				["sand-floor1"] = "block sand-floor",
				["item-copper"] = "item copper",
				["item-copper-ui"] = "item copper",
				["liquid-water"] = "liquid water",
				["status-boss-ui"] = "status boss",
				["unit-dagger-ui"] = "unit dagger",
				-- A block whose name begins like a type's.
				["unit-cargo-loader-top"] = "block unit-cargo-loader",
				["sector-atlas"] = "sector atlas",
			} :: { [string]: string }
		do
			assert.equal(of(name), { content }, name)
		end
		for _, name in { "button", "cracks-1-0", "unit", "item-", "", "white", "blocked-duo", "atlas" } do
			assert.equal(of(name), nil, name)
		end
	end),

	["a world has the assets of its planets' content, and those of none"] = withContent(function()
		local filter = host.new().load("roblox/server/ContentFilter").new()
		local rows = json.decode(fs.readFile("data/upstream/sprites.json")) :: { any }
		local held = { serpulo = 0, erekir = 0 }
		for _, row in rows do
			local name = row[1]
			local serpulo, erekir = filter:allows(name, { "serpulo" }), filter:allows(name, { "erekir" })
			assert.equal(filter:allows(name, nil), true)
			-- Upstream hides two items, which are on no planet.
			local hidden = string.find(name, "fissile-matter", 1, true) ~= nil
				or string.find(name, "dormant-cyst", 1, true) ~= nil
			assert.equal(filter:allows(name, { "serpulo", "erekir" }), not hidden, name)
			assert.equal(serpulo or erekir, not hidden, name)
			held.serpulo += if serpulo then 0 else 1
			held.erekir += if erekir then 0 else 1
		end
		assert.truthy(held.serpulo > 500 and held.erekir > 500)
		-- As the content itself says, whatever its name.
		for _, planet in { "serpulo", "erekir" } do
			local on = Vars.content:getByName(ContentType.planet, planet)
			for _, kind in { "block", "unit" } do
				for _, content in Vars.content:getBy((ContentType :: any)[kind]) do
					local expected = content:isOnPlanet(on)
					assert.equal(filter:allows(`{kind}-{content.name}-ui`, { planet }), expected, content.name)
				end
			end
		end
		assert.equal(filter:allows("sector-atlas", { "erekir" }), true)
		assert.equal(filter:allows("sector-atlas", { "serpulo" }), false)
		assert.equal(filter:allows("sector-groundZero", { "serpulo" }), true)
		assert.equal(filter:allows("sector-groundZero", { "erekir" }), false)
		assert.equal(filter:allows("erekir", { "serpulo" }), false)
		assert.equal(filter:allows("erekir", { "erekir" }), true)
		assert.equal(filter:allows("sun", { "serpulo" }), true)
		-- No planet has nothing, and an unknown one no more.
		for _, planets in { {}, { "nowhere" } } :: { { string } } do
			assert.equal(filter:allows("duo", planets), false)
			assert.equal(filter:allows("button", planets), true)
		end
	end),

	["a machine gets the packs of its world, without what the world holds back"] = withContent(function()
		local it = setup({
			{ name = "base", sprites = SPRITES, sounds = { shoot = "rbxassetid://1" } },
			{ name = "erekir", planets = { "erekir" }, sprites = { smite = image("smite") } },
		})
		it.planets = { "serpulo" }
		assert.equal(it.client:update(), true)
		assert.equal(it.asked, { "list", "base" })
		assert.equal(names(it.assets.assets), { "button", "duo", "duo-top", "item-graphite" })
		assert.equal(it.assets:get("duo"), SPRITES.duo)
		assert.equal(it.client.sounds, { shoot = "rbxassetid://1" })
		-- Not by its name either.
		assert.equal(it.remote.OnServerInvoke(it.player, "erekir"), nil)
		assert.equal(it.remote.OnServerInvoke(it.player, "none"), nil)
		for _, name in { 5, true, {} } :: { any } do
			assert.equal(it.remote.OnServerInvoke(it.player, name), nil)
		end

		-- What it has isn't sent again, until a world allows something else.
		it.asked = {}
		assert.equal(it.client:update(), true)
		assert.equal(it.asked, { "list" })
		it.asked, it.planets = {}, { "serpulo", "erekir" }
		assert.equal(it.client:update(), true)
		assert.equal(it.asked, { "list", "base", "erekir" })
		assert.equal(#names(it.assets.assets), 8)
		it.asked, it.planets = {}, { "erekir", "serpulo" }
		assert.equal(it.client:update(), true)
		assert.equal(it.asked, { "list" })
		-- One of all planets has everything.
		it.planets = nil
		assert.equal(it.client:update(), true)
		assert.equal(it.asked, { "list", "list", "base", "erekir" })
	end),

	["a pack's Instances go to the one player who asked"] = withContent(function()
		local function part(name: string): any
			local made = roblox.Instance.new("Part")
			made.Name = name
			return made
		end
		local it = setup({
			{ name = "models", instances = { part("duo"), part("breach"), part("sky") } },
			{ name = "plain", sprites = {} },
		})
		it.planets = { "serpulo" }
		assert.equal(it.packs:get(it.player, "plain").instances, 0)
		assert.equal(it.gui:GetChildren(), {})
		assert.equal(it.packs:get(it.player, "models"), { sprites = {}, sounds = {}, instances = 2 })
		local folder = it.gui:FindFirstChild("RodustryPacks")
		assert.equal(children(folder), { "models" })
		assert.equal(children(folder.models), { "duo", "sky" })
		-- Again, in place of what was there.
		it.planets = nil
		assert.equal(it.packs:get(it.player, "models").instances, 3)
		assert.equal(children(it.gui), { "RodustryPacks" })
		assert.equal(children(folder), { "models" })
		assert.equal(children(folder.models), { "breach", "duo", "sky" })
		-- One who is leaving has no PlayerGui.
		it.gui.Parent = nil
		it.gui = roblox.Instance.new("Folder")
		it.gui.Parent = roblox.Instance.new("Folder")
		assert.equal(it.packs:get(it.player, "models").instances, 0)
	end),

	["packs are read from a folder of ModuleScripts"] = withContent(function()
		local server = host.new()
		local Packs = server.load("roblox/server/Packs")
		assert.equal(Packs.read(nil), {})
		local child = { Name = "duo" }
		local function script(name: string, class: string, path: string?): any
			return {
				Name = name,
				path = path,
				IsA = function(_self: any, other: string): boolean
					return class == other
				end,
				GetChildren = function(): { any }
					return { child }
				end,
			}
		end
		-- Any two modules do: what matters is which fields are taken.
		local pack = { planets = { "serpulo" }, sprites = SPRITES, sounds = {}, other = 1 }
		for field, value in pack :: any do
			server.load("roblox/shared/RateLimit")[field] = value
		end
		local folder = {
			GetChildren = function(): { any }
				return {
					script("b", "ModuleScript", "roblox/shared/RateLimit"),
					script("notes", "StringValue"),
					script("a", "ModuleScript", "roblox/shared/Frames"),
				}
			end,
		}
		assert.equal(
			Packs.read(folder),
			{
				{ name = "a", instances = { child } },
				{ name = "b", planets = { "serpulo" }, sprites = SPRITES, sounds = {}, instances = { child } },
			} :: any
		)
	end),

	["the sprites of a world's own packs are in the atlas while the player is in that world"] = withContent(function()
		local world: any = {
			key = "1",
			packs = {
				{ sprites = { ["dp-tin"] = image("tin"), ["dp-wall"] = image("wall") } },
				{ sprites = { ["dp-ore"] = image("ore") } },
			},
		}
		local it = setup({ { name = "base", sprites = SPRITES } }, function(): any
			return world
		end)
		local atlas, net, client = Core.atlas, Vars.net, true
		Vars.net = {
			client = function(): boolean
				return client
			end,
		}
		local function shown(): { string }
			local out = {}
			for _, name in { "dp-tin", "dp-wall", "dp-ore", "dp-new" } do
				local has = Core.atlas:has(name)
				assert.equal(it.assets:get(name) ~= nil, has)
				if has then
					table.insert(out, name)
				end
			end
			return out
		end
		local ok, err = pcall(function()
			-- While the game loads there is no atlas yet.
			Core.atlas = nil :: any
			assert.equal(it.client:update(), false)
			Core.atlas = Sprites.atlas()
			assert.equal(shown(), {})
			assert.equal(it.client:update(), true)
			assert.equal(shown(), { "dp-tin", "dp-wall", "dp-ore" })
			-- Once for each world.
			it.asked = {}
			assert.equal(it.client:update(), true)
			assert.equal(it.asked, { "list" })

			-- The next world has others, and the one after it none.
			world = { key = "2", packs = { { sprites = { ["dp-new"] = image("new"), ["dp-tin"] = image("tin2") } } } }
			assert.equal(it.client:update(), true)
			assert.equal(shown(), { "dp-tin", "dp-new" })
			assert.equal(it.assets:get("dp-tin").image, "rbxassetid://tin2")
			world = { key = "3", packs = { { sprites = {} } } }
			assert.equal(it.client:update(), true)
			assert.equal(shown(), {})
			assert.equal(it.packs:get(it.player, ""), nil)

			-- Nor does a game of the player's own.
			world = { key = "4", packs = { { sprites = { ["dp-new"] = image("new") } } } }
			assert.equal(it.client:update(), true)
			assert.equal(shown(), { "dp-new" })
			client = false
			assert.equal(it.client:update(), true)
			assert.equal(shown(), {})
			assert.equal(#names(it.assets.assets), 7)
		end)
		Core.atlas, Vars.net = atlas, net
		if not ok then
			error(err, 0)
		end
	end),

	["what a save brought has no sprites, and the place can have them among its own packs"] = function()
		local PACK = [[{
			"name": "tin",
			"content": [{ "type": "item", "name": "tin", "data": { "color": "aabbcc" } }],
			"sprites": { "tin": { "image": "rbxassetid://1", "width": 32, "height": 32 } }
		}]]
		local function round(packs: { string }?): any
			local blocks = { { block = "core-shard", x = 10, y = 10 } }
			return { mode = "survival", map = { width = 30, height = 30, blocks = blocks }, packs = packs }
		end
		-- The place's: one for the content that is new, one for the game's own, and one of another planet's.
		local mine = {
			{
				name = "mine",
				sprites = { ["dp-tin"] = image("2"), ["dp-more"] = image("3"), duo = image("4") },
			},
			{ name = "far", planets = { "erekir" }, sprites = { ["dp-far"] = image("5") } },
		}
		-- What a player is sent: by the pack's name, the sprites' images.
		local function sent(it: any): { [string]: { [string]: string } }
			local remote = it.place.functions.RodustryPacks
			local player: any = {
				UserId = 7,
				FindFirstChild = function(): any
					return nil
				end,
			}
			local out = {}
			for _, one in remote.OnServerInvoke(player) do
				local images = {}
				for name, sprite in remote.OnServerInvoke(player, one.name).sprites do
					images[name] = sprite.image
				end
				out[one.name] = images
			end
			return out
		end
		local own = { duo = "rbxassetid://4" }
		local save: buffer?
		hosted.setup(function(it)
			it.start({
				rounds = function(number: number): any
					local made = round(if number == 1 then { PACK } else nil)
					made.planets = { "serpulo" }
					return made
				end,
				packs = mine,
			})
			-- The world's own comes before the place's.
			assert.equal(sent(it), {
				mine = own,
				[""] = { ["dp-tin"] = "rbxassetid://1", ["dp-more"] = "rbxassetid://3" },
			})
			save = it.server:save()
			-- A world without such content has none of it.
			assert.equal(it.server:nextRound(), true)
			assert.equal(sent(it), { mine = own })
		end)
		hosted.setup(function(it)
			it.start({
				rounds = function(): any
					return { save = save, planets = { "serpulo" } }
				end,
				packs = mine,
			})
			assert.equal(sent(it), {
				mine = own,
				[""] = { ["dp-tin"] = "rbxassetid://2", ["dp-more"] = "rbxassetid://3" },
			})
		end)
	end,

	["a client asks until it has them, and only for the last world that began"] = withContent(function()
		local it = setup({ { name = "base", sprites = SPRITES } })
		local invoke, waits = it.remote.OnServerInvoke, {}
		local function wait(seconds: number)
			table.insert(waits, seconds)
			coroutine.yield()
		end
		it.remote.OnServerInvoke = function()
			return nil
		end
		local first = coroutine.create(function()
			it.client:follow(wait)
		end)
		coroutine.resume(first)
		coroutine.resume(first)
		assert.equal(#waits, 2)
		it.remote.OnServerInvoke = coroutine.yield
		coroutine.resume(first)
		-- The second finds the first busy, and takes over.
		local second = coroutine.create(function()
			it.client:follow(wait)
		end)
		coroutine.resume(second)
		assert.equal(#waits, 3)
		coroutine.resume(first, nil)
		assert.equal(coroutine.status(first), "dead")
		it.remote.OnServerInvoke = invoke
		coroutine.resume(second)
		assert.equal(coroutine.status(second), "dead")
		assert.equal(#names(it.assets.assets), 7)

		-- Not for ever.
		it.remote.OnServerInvoke = function()
			return nil
		end
		table.clear(waits)
		it.client:follow(function(seconds)
			table.insert(waits, seconds)
		end)
		assert.equal(#waits, 9)
	end),

	["a player asks for no more than so many, and a client that misses one asks again"] = withContent(function()
		local it = setup({ { name = "base", sprites = SPRITES } })
		local answers = 0
		for _ = 1, 100 do
			answers += if it.remote.OnServerInvoke(it.player) ~= nil then 1 else 0
		end
		assert.equal(answers, it.Packs.ASKS)
		assert.equal(it.client:update(), false)
		it.now = 1
		-- The list, and then no more.
		assert.equal(it.client:update(), false)
		assert.equal(names(it.assets.assets), {})
		it.now = 3
		assert.equal(it.client:update(), true)
		assert.equal(#names(it.assets.assets), 7)

		-- The server is gone: no error, and the next try is a new one.
		local invoke = it.remote.OnServerInvoke
		it.remote.OnServerInvoke = function()
			error("gone")
		end
		assert.equal(it.client:update(), false)
		it.remote.OnServerInvoke = invoke
		it.now = 10
		assert.equal(it.client:update(), true)
		-- Not two at once.
		it.remote.OnServerInvoke = coroutine.yield
		local thread = coroutine.create(function()
			it.client:update()
		end)
		coroutine.resume(thread)
		it.asked = {}
		assert.equal(it.client:update(), false)
		assert.equal(it.asked, {})
		coroutine.resume(thread, {})
		assert.equal(it.client.busy, false)
	end),
})
