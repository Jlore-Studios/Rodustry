--!strict
-- Rodustry: original file (GPL-3.0).
-- NOT TO BE MERGED, as roblox/client/render/Trials: each switch takes away what it says, in a world that is running, and switched back it is
-- the same picture.
local assert = require("../assert")
local busyworld = require("./busyworld")
local host = require("./host")
local keep = require("../keep")
local meshes = require("./meshes")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Core = require("../../src/core/arc/Core") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 1280, 720

-- What is seen: a line for each part of the world that isn't far below.
local function seen(folder: any): ({ string }, { [string]: boolean }, number)
	local lines, textures, wide = {}, {}, 0
	for _, part in folder:FindFirstChild("Sprites"):GetChildren() do
		if part.CFrame.Y < -5000 then
			continue
		end
		local decal = part:FindFirstChildOfClass("Decal")
		local ok, texture = pcall(function(): any
			return decal.Texture
		end)
		local name = if ok then tostring(texture) else ""
		if name ~= "" then
			textures[name] = true
		end
		wide += part.Size.X
		table.insert(lines, `{name} {part.CFrame} {part.Size}`)
	end
	table.sort(lines)
	return lines, textures, wide
end

local function count(of: { [string]: boolean }): number
	local n = 0
	for _ in of do
		n += 1
	end
	return n
end

return keep({ Core, Vars }, {
	["each switch takes away what it says, and switched back it is the same picture"] = function()
		local world = host.new()
		world.services.AssetService = meshes.service(world.contents)
		world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
			for i, part in parts do
				part.CFrame = frames[i]
			end
		end
		local folder, assets = roblox.Instance.new("Folder"), Assets.new()
		assets.assets = setmetatable({}, {
			__index = function(_self: any, name: any): any
				return { image = `rbxassetid://{name}`, width = 32, height = 32 }
			end,
		}) :: any
		local busy = busyworld.new(4, WIDTH, HEIGHT)
		local ok, why = pcall(function()
			local view = world.load("roblox/client/render/WorldView").new(assets, folder)
			local trials = world.load("roblox/client/render/Trials")
			local function frame(names: string): ({ string }, { [string]: boolean }, number)
				trials.set(names)
				busyworld.frame(busy, 200, 200, 4)
				view:show(busy.list, WIDTH)
				busy.list:begin()
				return seen(folder)
			end
			frame("")
			local plain, textures, wide = frame("")
			assert.truthy(#plain > 20 and count(textures) > 5, "there is much to see")
			local lines, one, same = frame("page")
			assert.equal(#lines, #plain, "as many parts of one image")
			assert.equal(count(one), 1, "one image")
			assert.near(same, wide, 1e-3, "and as large")
			local small, _, narrow = frame("small")
			assert.equal(#small, #plain, "as many small parts")
			assert.truthy(narrow < wide * 0.3, "a quarter as wide")
			local half = frame("half")
			assert.truthy(math.abs(#half * 2 - #plain) <= 1, "half of the parts")
			assert.equal(#frame("none"), 0, "none")
			local again = frame("")
			assert.equal(table.concat(again, "\n"), table.concat(plain, "\n"), "the picture is what it was")
		end)
		busy.close()
		if not ok then
			error(why, 0)
		end
	end,
})
