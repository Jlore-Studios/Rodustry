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
