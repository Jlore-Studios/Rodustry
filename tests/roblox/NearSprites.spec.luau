--!strict
-- Rodustry: original file (GPL-3.0).
-- Which sprite of the last frame is which of this one's, as the world has it (SpriteFrame's option near). A part that goes far costs Roblox several
-- times what one costs that goes a little way, and items on belts are drawn by where they are: each step of one gives the others another place in the
-- list. So each is the part that was nearest, and what comes or goes on one belt moves nothing on another.

local assert = require("../assert")
local busyworld = require("./busyworld")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local meshes = require("./meshes")
local newBackend = require("./backend")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Board = require("../../src/view/Board")
local Core: any = require("../../src/core/arc/Core")
local Draw = require("../../src/core/arc/graphics/g2d/Draw")
local Rand = require("../../src/core/arc/math/Rand")
local Space = require("../../roblox/shared/Space")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Vars: any = require("../../src/core/Vars")

local NEAR, REACH = 8, 1000

type Item = { x: number, y: number, region: any, owner: any? }

-- Shows items as belts draw theirs: sorted by where they are.
local function setup(options: any?): (any, any, (items: { Item }, reach: number?) -> ())
	local list, backend = drawn.setup(), newBackend()
	local sprites: any = SpriteFrame.new(backend, options or { near = NEAR })
	return sprites,
		backend,
		function(items: { Item }, reach: number?)
			local sorted = table.clone(items)
			table.sort(sorted, function(a: Item, b: Item): boolean
				return if a.x + a.y ~= b.x + b.y then a.x + a.y < b.x + b.y else a.x < b.x
			end)
			list:begin()
			Draw.reset()
			for _, item in sorted do
				list:own(item.owner)
				Draw.rect(item.region, item.x, item.y, 5, 5)
			end
			list:own(nil)
			list:finish()
			local far = reach or REACH
			sprites:show(list, -far, -far, far, far)
		end
end

local function cleanup()
	Core.batch, Core.camera, Core.atlas = nil, nil, nil
end

-- Twelve belts that are far from each other, with twenty items on each, 3.2 units apart.
local function belts(region: any): { Item }
	local items = {}
	for row = 0, 11 do
		for n = 0, 19 do
			table.insert(items, { x = n * 3.2 + row * 1.3, y = row * 24, region = region })
		end
	end
	return items
end

-- Where each sprite is that shows.
local function places(backend: any): { [any]: { number } }
	local out = {}
	for _, sprite in backend.visible() do
		out[sprite] = { sprite.x, sprite.y }
	end
	return out
end

-- How far the sprites went that show in both, how many show in only one, and how many are elsewhere.
local function went(before: { [any]: { number } }, after: { [any]: { number } }): (number, number, number, number)
	local far, came, gone, count = 0, 0, 0, 0
	for sprite, at in after do
		local was = before[sprite]
		if was == nil then
			came += 1
		else
			local way = math.abs(at[1] - was[1]) + math.abs(at[2] - was[2])
			far, count = math.max(far, way), count + if way > 0 then 1 else 0
		end
	end
	for sprite in before do
		gone += if after[sprite] == nil then 1 else 0
	end
	return far, came, gone, count
end

-- A map whose belts are full: ten rows, each of an item of its own or of the one two rows down, from a source to a void past a router that lets some of them go
-- another way. The upper ones are slower.
local ITEMS = { "copper", "lead", "sand", "copper", "coal", "sand", "scrap", "lead", "coal", "scrap" }
local LONG = 46
local function factory(): any
	local blocks: { any } = { { block = "core-foundation", x = 70, y = 70 } }
	for row in ITEMS do
		local y = row * 4
		local belt = if row % 2 == 0 then "conveyor" else "titanium-conveyor"
		table.insert(blocks, { block = "item-source", x = 5, y = y })
		for x = 6, LONG do
			table.insert(blocks, { block = if x % 15 == 0 then "router" else belt, x = x, y = y, rotation = 0 })
			if x % 15 == 0 then
				table.insert(blocks, { block = belt, x = x, y = y + 1, rotation = 1 })
				table.insert(blocks, { block = "item-void", x = x, y = y + 2 })
			end
		end
		table.insert(blocks, { block = "item-void", x = LONG + 1, y = y })
	end
	return { width = 90, height = 90, floor = "stone", ground = {}, blocks = blocks }
end

local tests = {
	["where one item leaves a belt, each other stays the part it is"] = function()
		local _, backend, show = setup()
		local items = belts(Core.atlas:find("plain"))
		show(items)
		local before = places(backend)
		-- All go a little, and the first of each third belt is gone.
		for i = #items, 1, -1 do
			items[i].x += 1.1
			if i % 60 == 0 then
				table.remove(items, i)
			end
		end
		show(items)
		local far, came, gone = went(before, places(backend))
		assert.near(far, 1.1, 1e-3)
		assert.equal({ came, gone }, { 0, 4 })

		-- What stands stays where it is, whatever comes and goes elsewhere: one is new, and is the part of the one that went.
		before = places(backend)
		table.remove(items, 1)
		table.insert(items, 100, { x = 500, y = 500, region = Core.atlas:find("plain") })
		show(items)
		assert.equal({ select(2, went(before, places(backend))) }, { 0, 0, 1 })
		cleanup()
	end,

	["without it, they change places"] = function()
		local _, backend, show = setup({})
		local items = belts(Core.atlas:find("plain"))
		show(items)
		local before = places(backend)
		table.remove(items, 1)
		show(items)
		local far, _, _, count = went(before, places(backend))
		assert.truthy(far > 40 and count > 200, `{count} go as far as {far}`)
		cleanup()
	end,

	["what goes with what drew it is still found where it went"] = function()
		local sprites, backend, show = setup()
		local items = belts(Core.atlas:find("plain"))
		for _, item in items do
			item.owner = item
		end
		show(items)
		local before = places(backend)
		-- Two tiles a glide, and then a frame in which one isn't there any more.
		for _ = 1, 5 do
			for _, item in items do
				item.y += 16
			end
			sprites:glide()
		end
		table.remove(items, 7)
		show(items)
		local far, came, gone = went(before, places(backend))
		assert.near(far, 80, 1e-3)
		assert.equal({ came, gone }, { 0, 1 })
		cleanup()
	end,

	["as the view grows, what comes into it takes hidden parts, and is looked for nowhere"] = function()
		local sprites, backend, show = setup()
		local region = Core.atlas:find("plain")
		local function look(reach: number, by: number): { [any]: { number } }
			local items, want = {}, {}
			for _, item in belts(region) do
				local x, y = item.x * 3 - 90 + by, item.y - 132
				table.insert(items, { x = x, y = y, region = region })
				-- However it is turned, some of it could be seen.
				local half = math.sqrt(50) / 2
				if math.abs(x) - half <= reach and math.abs(y) - half <= reach then
					table.insert(want, `{math.round(x * 100)} {math.round(y * 100)}`)
				end
			end
			show(items, reach)
			local now, seen = places(backend), {}
			for _, at in now do
				table.insert(seen, `{math.round(at[1] * 100)} {math.round(at[2] * 100)}`)
			end
			table.sort(want)
			table.sort(seen)
			assert.equal(seen, want, `{reach}`)
			return now
		end
		look(140, 0)
		local waited = 0
		setmetatable(sprites.waitPools, {
			__newindex = function(all: any, n: number, pool: any)
				waited += 1
				rawset(all, n, pool)
			end,
		})
		local made, came, by = #backend.sprites, 0, 0
		for _ = 1, 3 do
			local before, last = nil, math.huge
			for _, reach in { 90, 60, 40, 60, 90, 140 } do
				by += 0.4
				local now = look(reach, by)
				if before ~= nil and reach > last then
					local far, new, gone = went(before, now)
					assert.equal({ gone, far < 1 }, { 0, true }, `{reach}`)
					came += new
				end
				before, last = now, reach
			end
		end
		assert.equal(#backend.sprites, made)
		assert.truthy(came > 300, `{came} came`)
		assert.truthy(waited < came * 0.05, `{waited} waited of {came} that came`)
		cleanup()
	end,

	["every picture is the one that would be drawn anew, whatever comes and goes"] = function()
		local rand = Rand.new(11)
		local sprites, backend, show = setup({ near = NEAR })
		sprites.sized, sprites.keep = true, 3
		local regions = { Core.atlas:find("plain"), Core.atlas:find("wide"), Core.atlas:find("white") }
		local items: { Item } = {}
		-- On a grid that is wider than what a sprite may be off its place.
		local function place(far: number): number
			return rand:randomInt(-far * 4, far * 4) / 4
		end
		for n = 1, 160 do
			for i = #items, 1, -1 do
				local item = items[i]
				item.x += place(3)
				item.y += place(3)
				if rand:chance(0.06) then
					table.remove(items, i)
				elseif rand:chance(0.02) then
					item.x, item.y = place(300), place(300)
				end
			end
			-- Now and then nearly all go at once, and then many come.
			if n % 40 == 0 then
				while #items > 5 do
					table.remove(items)
				end
			end
			for _ = 1, if n % 40 == 5 then 150 else rand:randomInt(0, 6) do
				local item: Item = {
					x = place(300),
					y = place(300),
					region = regions[rand:randomInt(1, 3)],
				}
				item.owner = if rand:chance(0.3) then item else nil
				table.insert(items, item)
			end
			if n % 3 == 0 then
				sprites:glide()
			end
			show(items)
			local want, have = {}, {}
			for _, item in items do
				table.insert(want, `{item.region.name} {math.round(item.x * 4)} {math.round(item.y * 4)}`)
			end
			for _, sprite in backend.visible() do
				local name = if sprite.look.kind == "rect" then "white" else sprite.look.image
				table.insert(have, `{name} {math.round(sprite.x * 4)} {math.round(sprite.y * 4)}`)
				assert.equal({ sprite.width, sprite.height }, { 5, 5 })
			end
			table.sort(want)
			table.sort(have)
			assert.equal(have, want)
		end
		cleanup()
	end,

	["the belts of a factory that runs: nearly all parts that move go less than half a stud"] = function()
		local world = host.new()
		world.services.AssetService = meshes.service(world.contents)
		local where: { [any]: any } = {}
		local near, far, came, gone = 0, 0, 0, 0
		world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
			for i, part in parts do
				-- The belts under them turn from picture to picture (BoardParts).
				local decal = part:FindFirstChildOfClass("Decal")
				local known, texture = pcall(function()
					return decal.Texture
				end)
				if known and string.find(texture, "conveyor", 1, true) ~= nil then
					continue
				end
				local was, now = where[part], frames[i]
				if now.Y < -5000 then
					gone += if was ~= nil then 1 else 0
					where[part] = nil
					continue
				end
				if was == nil then
					came += 1
				elseif (now.Position - was.Position).Magnitude < 0.5 then
					near += 1
				else
					far += 1
				end
				where[part] = now
				part.CFrame = now
			end
		end
		local folder = roblox.Instance.new("Folder")
		local assets: any = Assets.new()
		assets.assets = setmetatable({}, {
			__index = function(_self: any, name: any): any
				return { image = `rbxassetid://{name}`, width = 32, height = 32 }
			end,
		})
		local busy = busyworld.new(0, 1280, 720, { waveTimer = false }, factory())
		busy.list.board = Board.new()
		local done, failure = pcall(function()
			for row, name in ITEMS do
				Vars.world:build(5, row * 4).outputItem = Vars.content:item(name)
			end
			local view = world.load("roblox/client/render/WorldView").new(assets, folder)
			-- A picture is drawn every fourth tick.
			local function picture()
				for _ = 1, 4 do
					busyworld.step(busy)
				end
				busyworld.frame(busy, 26 * 8, 22 * 8, 3)
				view:show(busy.list, 1280)
				busy.list:begin()
			end
			for _ = 1, 150 do
				picture()
			end
			near, far, came, gone = 0, 0, 0, 0
			for _ = 1, 100 do
				picture()
			end
		end)
		busy.close()
		assert.truthy(done, tostring(failure))
		assert.truthy(near > 10000, tostring(near))
		assert.truthy(far < near / 9, `{far} go far, and {near} don't`)
		-- Those that a source makes and a void takes.
		assert.truthy(came + gone < near / 20, `{came} come and {gone} go`)
		assert.truthy(Space.STUDS_PER_UNIT * NEAR < 0.5)
	end,
}

return keep({ Core, Vars }, tests)
