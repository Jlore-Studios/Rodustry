--!strict
-- Rodustry: original file (GPL-3.0).
-- The images that the game loads by a file's name apart from its atlas (sprites/clouds.png), as Core.assets' loader. The
-- place shows an image by its name (render/Assets), so one of upstream's has a name and a size, and no pixels: a client
-- isn't sent the file. A file that is there, a map's preview or a mod's, loads with its pixels.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local Texture = require(graphics:WaitForChild("Texture")) :: any
local TextureLoader = require(arc:WaitForChild("assets"):WaitForChild("loaders"):WaitForChild("TextureLoader")) :: any

local Textures = setmetatable({}, TextureLoader)
Textures.__index = Textures

-- The files of upstream's core/assets/sprites, and their sizes in pixels.
Textures.SIZES = table.freeze({
	["sprites/caustics.png"] = { 256, 256 },
	["sprites/clouds.png"] = { 256, 256 },
	["sprites/distortAlpha.png"] = { 128, 128 },
	["sprites/error.png"] = { 48, 48 },
	["sprites/fog.png"] = { 256, 256 },
	["sprites/noise.png"] = { 128, 128 },
	["sprites/noiseAlpha.png"] = { 128, 128 },
	["sprites/rays.png"] = { 512, 512 },
	["sprites/schematic-background.png"] = { 32, 32 },
	["sprites/space.png"] = { 2048, 2048 },
}) :: { [string]: { number } }

-- resolver gives a name's file, as upstream's FileHandleResolver does.
function Textures.new(resolver: (name: string) -> any): any
	return setmetatable(TextureLoader.new(resolver), Textures)
end

function Textures.loadAsync(self: any, manager: any, fileName: string, file: any, parameter: any?)
	if Textures.SIZES[fileName] == nil or file:exists() then
		TextureLoader.loadAsync(self, manager, fileName, file, parameter)
	end
end

function Textures.loadSync(self: any, manager: any, fileName: string, file: any, parameter: any?): any
	local size = Textures.SIZES[fileName]
	if size == nil or file:exists() then
		return TextureLoader.loadSync(self, manager, fileName, file, parameter)
	end
	-- Named as a file's texture is.
	local texture = Texture.new(file:name(), size[1], size[2])
	if parameter ~= nil then
		texture:setFilter(parameter.minFilter, parameter.magFilter)
		texture:setWrap(parameter.wrapU, parameter.wrapV)
	end
	return texture
end

return Textures
