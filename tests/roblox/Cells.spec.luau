--!strict
-- Rodustry: original file (GPL-3.0).
-- The images of sheets (roblox/client/render/Cells), and the parts that show one's cells (PartBackend).
local assert = require("../assert")
local host = require("./host")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")

local function setup(): (any, any, any)
	local world = host.new()
	local service = pixels.service()
	world.services.AssetService = service
	world.workspace.BulkMoveTo = function() end
	return world.load("roblox/client/render/Cells"), service, world
end

local function red(): buffer
	local data = buffer.create(4 * 2 * 4)
	for at = 0, buffer.len(data) - 4, 4 do
		buffer.writeu32(data, at, 0x800000ff)
	end
	return data
end

return {
	["a sheet is content that can't be edited, and its image goes"] = function()
		local Cells, service = setup()
		local create, written = service.CreateEditableImage, nil :: any
		function service.CreateEditableImage(self: any, options: any): any
			written = create(self, options)
			return written
		end
		local got: any = nil
		Cells.make(4, 2, red(), function(object: any)
			got = object
		end)
		assert.equal(got.Size, roblox.Vector2.new(4, 2))
		assert.equal(got.content, roblox.Content.fromUri("opaque:1"))
		assert.equal({ pixels.at(written, 3, 1) }, { 255, 0, 0, 128 })
		assert.equal(service.count(), 0)
	end,

	["without memory for it there is none, and nothing is left"] = function()
		local Cells, service = setup()
		local ready = 0
		local function count()
			ready += 1
		end
		service.stays = false
		Cells.make(4, 2, red(), count)
		assert.equal(service.count(), 0)
		service.stays, service.memory = true, 0
		Cells.make(4, 2, red(), count)
		assert.equal(ready, 0)
		service.memory = nil
		Cells.make(4, 2, red(), count)
		assert.equal(ready, 1)
	end,

	["a part shows the cell that it is told"] = function()
		local _, _, world = setup()
		local backend = world.load("roblox/client/render/PartBackend").new(Assets.new(), roblox.Instance.new("Folder"))
		local content = roblox.Content.fromUri("opaque:7")
		local object = { Size = roblox.Vector2.new(64, 32), content = content }
		local sprite =
			backend:create({ kind = "image", object = object, cells = true, u = 0, v = 0, u2 = 1, v2 = 1 } :: any)
		local decal = sprite.part:FindFirstChildOfClass("Decal")
		assert.equal(decal.TextureContent, content)
		backend:setPart(sprite, 0.25, 0.5, 0.5, 0.75)
		assert.equal(decal.UVOffset, roblox.Vector2.new(0.25, 0.5))
		assert.equal(decal.UVScale, roblox.Vector2.new(0.25, 0.25))
		backend:setPart(sprite, 0, 0, 0.5, 0.25)
		assert.equal(decal.UVOffset, roblox.Vector2.new(0, 0))
		assert.equal(decal.UVScale, roblox.Vector2.new(0.5, 0.25))
	end,
}
