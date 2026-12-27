--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes a place whose client says every ten seconds which methods of Roblox's its frames call, from which line, how often, how long they take
-- there and how much they hand over. From the repository's root:
--
--   lune run tools/namecalls && rojo build build/namecalls/place.project.json -o build/RodustryNamecalls.rbxl
--
-- Open that in Studio and play: the client's output has the table (Meter.luau). It is the demo place in all else, with the pictures and sounds that
-- build/ has. Only the client's own files are looked at, so what Roblox's scripts and the server call isn't in it.
local fs = require("@lune/fs")
local serde = require("@lune/serde") :: any

local rewrite = require("@self/rewrite")

local FROM, OUT = "roblox/client", "build/namecalls"

local function copy(from: string, to: string)
	fs.writeDir(to)
	for _, name in fs.readDir(from) do
		local path = `{from}/{name}`
		if fs.isDir(path) then
			copy(path, `{to}/{name}`)
			continue
		end
		local source = fs.readFile(path)
		if string.match(name, "%.luau$") ~= nil then
			local changed = rewrite.rewrite(if name == "init.client.luau" then "client.luau" else path, source)
			if changed ~= source then
				-- On the line of the first that isn't a comment, so that line numbers stay the file's own.
				local lines = string.split(changed, "\n")
				for i, line in lines do
					if line ~= "" and string.sub(line, 1, 2) ~= "--" then
						lines[i] = `local {rewrite.NAME} = require(game.ReplicatedStorage:WaitForChild("RodustryNamecalls"):WaitForChild("Meter")) `
							.. line
						break
					end
				end
				changed = table.concat(lines, "\n")
			end
			source = changed
		end
		fs.writeFile(`{to}/{name}`, source)
	end
end

if fs.isDir(OUT) then
	fs.removeDir(OUT)
end
for _, folder in { "build", OUT } do
	if not fs.isDir(folder) then
		fs.writeDir(folder)
	end
end
copy(FROM, `{OUT}/client`)

local project = serde.decode("json", fs.readFile("demo.project.json"))
local function up(tree: any)
	for key, value in tree do
		if key == "$path" then
			if type(value) == "table" then
				value.optional = "../../" .. value.optional
			else
				tree[key] = if value == FROM then "client" else "../../" .. value
			end
		elseif type(value) == "table" then
			up(value)
		end
	end
end
up(project.tree)
project.name = "RodustryNamecalls"
project.tree.ReplicatedStorage.RodustryNamecalls = { ["$path"] = "../../tools/namecalls/studio" }
fs.writeFile(`{OUT}/place.project.json`, serde.encode("json", project, true))
print(`now: rojo build {OUT}/place.project.json -o build/RodustryNamecalls.rbxl`)
