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

-- What to ask it for: a file's bytes by its path, the paths of all that a client may ask for (a line each), or all of the
-- files of one of these folders, by path. Their files are small, and the game reads them one after another as it starts.
GameFiles.LIST = "*"
GameFiles.FOLDERS = table.freeze({ "baseparts/", "maps/default/", "previews/" })
-- Or, with a language after it, "start/pt_BR", for all that a client reads before its first frame (atStart), by path.
GameFiles.START = "start/"

-- What is in that answer, of what there is. The texts are what I18NBundle looks for, from the general to the special.
function GameFiles.atStart(locale: string): { string }
	local out = {
		GameFiles.LIST,
		"locales",
		"bundles/bundle.properties",
		"bundles/global.properties",
		"sprites/block_colors.png",
		"sprites/error.png",
	}
	local language = string.match(locale, "^%w+")
	if language ~= nil then
		table.insert(out, `bundles/bundle_{language}.properties`)
		if language ~= locale then
			table.insert(out, `bundles/bundle_{locale}.properties`)
		end
	end
	return out
end

-- Whether a client has a use for a file: the texts, what the menus and logic list, and what a player's own game is made
-- of, the maps, their pictures and the parts of the enemy's bases.
function GameFiles.forClients(path: string): boolean
	return path == "basepartnames"
		or path == "contributors"
		or path == "locales"
		or path == "logicids.dat"
		or path == "sprites/block_colors.png"
		or path == "sprites/error.png"
		or string.match(path, "^bundles/[%w_]+%.properties$") ~= nil
		or string.match(path, "^baseparts/[%w_%- ]+%.msch$") ~= nil
		or string.match(path, "^previews/[%w_%-]+%.%w+$") ~= nil
		or string.match(path, "^maps/[%w_%-/]+%.msav$") ~= nil
end

-- The paths of the files there are, in order.
function GameFiles.list(folder: Instance?): { string }
	local out: { string } = {}
	local function walk(at: Instance, path: string)
		if at:FindFirstChild("t1") ~= nil or at:FindFirstChild("b1") ~= nil then
			table.insert(out, path)
			return
		end
		for _, child in at:GetChildren() do
			walk(child, if path == "" then child.Name else `{path}/{child.Name}`)
		end
	end
	if folder ~= nil then
		walk(folder, "")
	end
	table.sort(out)
	return out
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
