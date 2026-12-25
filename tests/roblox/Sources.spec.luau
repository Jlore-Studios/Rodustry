--!strict
-- Rodustry: original file (GPL-3.0).
-- The pixels of sprites (roblox/client/render/Sources): read once, by any number that ask.
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local Assets = require("../../roblox/client/render/Assets")

local function setup(): (any, any, any)
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	local assets = Assets.new()
	assets:add({ duo = { image = "rbxassetid://1", width = 32, height = 32 } })
	return world.load("roblox/client/render/Sources").new(assets), service, assets
end

return {
	["reads a sprite once, and gives a part of one its own size"] = function()
		local sources, service = setup()
		local whole = sources:get("duo", 0, 0, 1, 1)
		assert.equal(whole.Size.X, 32)
		assert.equal(sources:get("duo", 0, 0, 1, 1), whole)
		assert.equal(#service.read, 1)
		local part = sources:get("duo", 0.25, 0.5, 0.5, 1)
		assert.equal(part.Size.X, 8)
		assert.equal(part.Size.Y, 16)
		-- What was read for the part is let go.
		assert.equal(service.count(), 2)
	end,

	["coordinates that run back give the pixels mirrored"] = function()
		local sources, service = setup()
		local create = service.CreateEditableImageAsync
		service.CreateEditableImageAsync = function(self: any, content: any): any
			local image = create(self, content)
			for i = 0, 32 * 32 - 1 do
				buffer.writeu32(image.data, i * 4, i)
			end
			return image
		end
		local function first(image: any): number
			return buffer.readu32(image.data, 0)
		end
		assert.equal(first(sources:get("duo", 0, 0, 1, 1)), 0)
		assert.equal(first(sources:get("duo", 1, 0, 0, 1)), 31)
		assert.equal(first(sources:get("duo", 0, 1, 1, 0)), 31 * 32)
		assert.equal(first(sources:get("duo", 1, 1, 0, 0)), 32 * 32 - 1)
		assert.equal(first(sources:get("duo", 0.5, 0.25, 0.25, 0.5)), 8 * 32 + 15)
	end,

	["a page is read once for the sprites on it, and the last one stays"] = function()
		local sources, service, assets = setup()
		local create = service.CreateEditableImageAsync
		service.CreateEditableImageAsync = function(self: any, content: any): any
			local image = create(self, content)
			for i = 0, 32 * 32 - 1 do
				buffer.writeu32(image.data, i * 4, i)
			end
			return image
		end
		local page, other = "rbxassetid://3", "rbxassetid://4"
		assets:add({
			-- The page has only a part of it: its own corner would be outside.
			hail = { image = page, width = 16, height = 8, left = -4, top = 2 },
			wave = { image = page, width = 8, height = 8, left = 20, top = 10 },
			lancer = { image = other, width = 8, height = 8, left = 0, top = 0 },
		})
		local function first(image: any): number
			return buffer.readu32(image.data, 0)
		end
		local hail = sources:get("hail", 0.25, 0.5, 0.5, 1)
		assert.equal({ hail.Size.X, hail.Size.Y, first(hail) }, { 4, 4, 6 * 32 })
		assert.equal(first(sources:get("hail", 0.5, 0.5, 0.25, 1)), 6 * 32 + 3)
		local wave = sources:get("wave", 0, 0, 1, 1)
		assert.equal({ wave.Size.X, wave.Size.Y, first(wave) }, { 8, 8, 10 * 32 + 20 })
		assert.equal(#service.read, 1)
		assert.equal(service.count(), 4)
		-- Another page takes its place.
		sources:get("lancer", 0, 0, 1, 1)
		assert.equal(#service.read, 2)
		assert.equal(service.count(), 5)
	end,

	["those who ask for sprites of a page while it is read share it"] = function()
		local sources, service, assets = setup()
		local create = service.CreateEditableImageAsync
		local readers: { thread } = {}
		service.CreateEditableImageAsync = function(self: any, content: any): any
			table.insert(readers, coroutine.running())
			coroutine.yield()
			return create(self, content)
		end
		local page, other = "rbxassetid://3", "rbxassetid://4"
		assets:add({
			a = { image = page, width = 8, height = 8, left = 0, top = 0 },
			b = { image = page, width = 4, height = 4, left = 8, top = 0 },
			c = { image = page, width = 2, height = 2, left = 0, top = 8 },
			d = { image = other, width = 1, height = 1, left = 0, top = 0 },
		})
		local got: { [string]: number } = {}
		local function ask(name: string, next: string?)
			sources:ask(name, 0, 0, 1, 1, function(image: any)
				got[name] = if image == nil then 0 else image.Size.X
				if next ~= nil then
					ask(next)
				end
			end)
		end
		ask("a")
		-- Who has b reads another page at once, before c gets to go on.
		ask("b", "d")
		ask("c")
		assert.equal(#readers, 1)
		service.CreateEditableImageAsync = create
		assert.truthy(coroutine.resume(readers[1]))
		assert.equal(got, { a = 8, b = 4, c = 2, d = 1 })
		assert.equal(service.read, { page, other, page })
	end,

	["who says what else it will ask for has each page read once, all of them side by side"] = function()
		local sources, service, assets = setup()
		local create = service.CreateEditableImageAsync
		local readers: { thread } = {}
		service.CreateEditableImageAsync = function(self: any, content: any): any
			table.insert(readers, coroutine.running())
			coroutine.yield()
			return create(self, content)
		end
		local page, other = "rbxassetid://3", "rbxassetid://4"
		assets:add({
			a = { image = page, width = 8, height = 8, left = 0, top = 0 },
			b = { image = other, width = 4, height = 4, left = 8, top = 0 },
			c = { image = page, width = 2, height = 2, left = 0, top = 8 },
			d = { image = other, width = 1, height = 1, left = 0, top = 0 },
		})
		local got: { number } = {}
		local asked = 0
		local thread = coroutine.create(function()
			local others: (() -> { any })? = nil
			others = function(): { any }
				others = nil
				asked += 1
				local parts = {}
				for _, name in { "a", "b", "c", "d", "a", "nothing" } do
					table.insert(parts, { name = name, u = 0, v = 0, u2 = 1, v2 = 1 })
				end
				return parts
			end
			for _, name in { "a", "b", "c", "d" } do
				table.insert(got, sources:get(name, 0, 0, 1, 1, others).Size.X)
			end
		end)
		assert.truthy(coroutine.resume(thread))
		assert.equal({ #readers, asked }, { 2, 1 })
		-- The second is there first.
		assert.truthy(coroutine.resume(readers[2]))
		assert.equal(got, {})
		assert.truthy(coroutine.resume(readers[1]))
		assert.equal(got, { 8, 4, 2, 1 })
		assert.equal(service.read, { other, page })
		-- With all of them known, nobody is asked for more.
		assert.equal(
			sources:get("a", 0, 0, 1, 1, function(): { any }
				error("it is known")
			end).Size.X,
			8
		)
	end,

	["a page that can't be read is nil for all who wait"] = function()
		local sources, service, assets = setup()
		local create = service.CreateEditableImageAsync
		local reader: thread? = nil
		service.CreateEditableImageAsync = function(self: any, content: any): any
			reader = coroutine.running()
			coroutine.yield()
			return create(self, content)
		end
		service.locked["rbxassetid://3"] = true
		assets:add({
			a = { image = "rbxassetid://3", width = 8, height = 8, left = 0, top = 0 },
			b = { image = "rbxassetid://3", width = 4, height = 4, left = 8, top = 0 },
		})
		local got: { any } = {}
		for _, name in { "a", "b" } do
			sources:ask(name, 0, 0, 1, 1, function(image: any)
				table.insert(got, image == nil)
			end)
		end
		assert.truthy(coroutine.resume(reader :: thread))
		assert.equal(got, { true, true })
		assert.equal(#service.read, 1)
	end,

	["those who ask while it is read wait for the same one"] = function()
		local sources, service = setup()
		local create = service.CreateEditableImageAsync
		local reader: thread? = nil
		service.CreateEditableImageAsync = function(self: any, content: any): any
			reader = coroutine.running()
			coroutine.yield()
			return create(self, content)
		end
		local got = {}
		for i = 1, 3 do
			sources:ask("duo", 0, 0, 1, 1, function(image: any)
				got[i] = image
			end)
		end
		assert.equal(#got, 0)
		assert.truthy(coroutine.resume(reader :: thread))
		assert.equal(#service.read, 1)
		assert.truthy(got[1] ~= nil and got[1] == got[2] and got[2] == got[3])
		-- Now it is here, so it comes at once.
		sources:ask("duo", 0, 0, 1, 1, function(image: any)
			got[4] = image
		end)
		assert.equal(got[4], got[1])
	end,

	["what can't be read is nil, until there are more images"] = function()
		local sources, service, assets = setup()
		assert.equal(sources:get("hail", 0, 0, 1, 1), nil)
		service.locked["rbxassetid://1"] = true
		assert.equal(sources:get("duo", 0, 0, 1, 1), nil)
		assert.equal(sources:get("duo", 0, 0, 1, 1), nil)
		assert.equal(#service.read, 1)
		service.locked["rbxassetid://1"] = nil
		assets:add({ hail = { image = "rbxassetid://2", width = 32, height = 32 } })
		assert.equal(sources:get("hail", 0, 0, 1, 1), nil)
		sources:retry()
		assert.truthy(sources:get("hail", 0, 0, 1, 1) ~= nil)
		assert.truthy(sources:get("duo", 0, 0, 1, 1) ~= nil)
	end,

	["without memory for a part, there is none"] = function()
		local sources, service = setup()
		service.memory = 0
		assert.equal(sources:get("duo", 0, 0, 0.5, 0.5), nil)
		assert.equal(service.count(), 0)
	end,
}
