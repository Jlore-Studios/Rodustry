--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's own files in a place, as tools/files packs them: the folder RodustryFiles of ServerStorage. A file is a folder
-- of its name with its pieces in it, StringValues: "t1" and on for text, "b1" and on for bytes as Base64.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local util = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc"):WaitForChild("util")
local Base64Coder = require(util:WaitForChild("serialization"):WaitForChild("Base64Coder")) :: any

local GameFiles = {}

-- The remote function that hands them to clients.
GameFiles.REMOTE = "RodustryFiles"

-- Whether a client has a use for a file: the texts, and what the menus and logic list.
function GameFiles.forClients(path: string): boolean
	return path == "contributors"
		or path == "locales"
		or path == "logicids.dat"
		or path == "sprites/block_colors.png"
		or path == "sprites/error.png"
		or string.match(path, "^bundles/[%w_]+%.properties$") ~= nil
end

-- A file's bytes, "bundles/bundle.properties", or nil if there is none.
function GameFiles.read(folder: Instance?, path: string): buffer?
	local at = folder
	for _, name in string.split(path, "/") do
		at = if at ~= nil then at:FindFirstChild(name) else nil
	end
	if at == nil then
		return nil
	end
	for _, kind in { "t", "b" } do
		local pieces = {}
		while true do
			local piece = at:FindFirstChild(kind .. (#pieces + 1))
			if piece == nil or not piece:IsA("StringValue") then
				break
			end
			table.insert(pieces, piece.Value)
		end
		if #pieces > 0 then
			local text = table.concat(pieces)
			return if kind == "t" then buffer.fromstring(text) else Base64Coder.decode(text)
		end
	end
	return nil
end

return table.freeze(GameFiles)
