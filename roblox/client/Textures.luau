--!strict
-- Rodustry: original file (GPL-3.0).
-- The images that the game loads by a file's name apart from its atlas (sprites/clouds.png), as Core.assets' loader. The
-- place shows an image by its name (render/Assets), so one of upstream's has a name and a size, and no pixels: a client
-- isn't sent the file. A file that is there, a map's preview or a mod's, loads with its pixels.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pictures = require("./Pictures")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local Texture = require(graphics:WaitForChild("Texture")) :: any
local FileType = (require(arc:WaitForChild("Files")) :: any).FileType
local GameFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("GameFiles")) :: any
local TextureLoader = require(arc:WaitForChild("assets"):WaitForChild("loaders"):WaitForChild("TextureLoader")) :: any

local Textures = setmetatable({}, TextureLoader)
Textures.__index = Textures

-- resolver gives a name's file, as upstream's FileHandleResolver does.
function Textures.new(resolver: (name: string) -> any): any
	return setmetatable(TextureLoader.new(resolver), Textures)
end

-- Whether a file can be read here. One of the game's own that isn't for clients is there by name alone (Files.has).
local function comes(fileName: string, file: any): boolean
	return file:exists() and (file:type() ~= FileType.internal or GameFiles.forClients(fileName))
end

function Textures.loadAsync(self: any, manager: any, fileName: string, file: any, parameter: any?)
	if Pictures[fileName] == nil or comes(fileName, file) then
		TextureLoader.loadAsync(self, manager, fileName, file, parameter)
	end
end

function Textures.loadSync(self: any, manager: any, fileName: string, file: any, parameter: any?): any
	local size = Pictures[fileName]
	if size == nil or comes(fileName, file) then
		return TextureLoader.loadSync(self, manager, fileName, file, parameter)
	end
	-- Its name is the one tools/upload gives the image.
	local texture = Texture.new((string.gsub(fileName, "^sprites/", "")), size[1], size[2])
	if parameter ~= nil then
		texture:setFilter(parameter.minFilter, parameter.magFilter)
		texture:setWrap(parameter.wrapU, parameter.wrapV)
	end
	return texture
end

return Textures
