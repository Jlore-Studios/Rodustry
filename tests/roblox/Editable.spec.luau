--!strict
-- Rodustry: original file (GPL-3.0).
-- The images made as the game runs, where Roblox gives none (roblox/client/render/Editable): a published game may have none until its
-- owner allows it. Roblox was seen to give images then that error whenever they are used.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local host = require("./host")
local keep = require("../keep")
local pixels = require("./pixels")
local players = require("./players")
local Vars = require("../../src/core/Vars") :: any

local WHY = "EditableImage is not accessible. Go to the Security Tab in Experience Settings to enable this API."

-- An AssetService as a published game has it that may make no images.
local function refusing(): any
	local service = pixels.service()
	for _, name in { "CreateEditableImage", "CreateEditableImageAsync" } do
		local create = service[name]
		service[name] = function(self: any, what: any): any
			local image = create(self, what)
			for key, value in image do
				if type(value) == "function" then
					image[key] = function()
						error(WHY, 0)
					end
				end
			end
			return image
		end
	end
	return service
end

local function setup(service: any): (any, any)
	local world = host.new()
	world.services.AssetService = service
	return world.load("roblox/client/render/Editable"), world
end

local tests = {}

tests["where the game may make no images there are none, and the log says so once"] = function()
	local service = refusing()
	local Editable, world = setup(service)
	assert.equal(Editable.refused(), false)
	assert.equal(Editable.new(8, 8), nil)
	assert.equal(Editable.refused(), true)
	assert.equal(Editable.new(8, 8), nil)
	-- Nobody asks Roblox again.
	assert.equal(service.made, 1)
	assert.equal(#world.warnings, 1)
	assert.truthy(string.find(world.warnings[1], "Allow Mesh / Image APIs", 1, true))
end

tests["no memory for an image is no refusal"] = function()
	local service = pixels.service()
	local Editable, world = setup(service)
	service.memory = 0
	assert.equal(Editable.new(8, 8), nil)
	assert.equal(Editable.refused(), false)
	service.memory = nil
	local image = Editable.new(8, 4)
	assert.equal(image.Size, (require("@lune/roblox") :: any).Vector2.new(8, 4))
	-- Trying it leaves nothing in it.
	assert.equal(image.writes, 0)
	assert.equal(#world.warnings, 0)
end

-- Every frame failed, and after some seconds of them the player was sent away. A frame that fails here ends the test.
tests["the whole client goes on without them"] = clients.playing(false, function(shown: clients.Shown)
	local player = shown.player
	shown.load()
	shown.frame(60)
	assert.truthy(shown.reads("Play"))
	assert.equal(player.kicked, nil)
	local told = 0
	for _, text in player.world.warnings do
		told += if string.find(text, "Allow Mesh / Image APIs", 1, true) then 1 else 0
	end
	assert.equal(told, 1)
end, function(player: players.Player)
	player.world.services.AssetService = refusing()
end)

return keep({ Vars, Core, FileSystem }, tests)
