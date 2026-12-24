--!strict
-- Rodustry: original file (GPL-3.0).
-- What of a real fight costs Roblox. It does what a client told Roblox in 40 frames of tools/play/fight.txt (tools/frame/recorder), again and again, with some of it
-- left out, so that a row less than the one with everything is what that costs. The images are other ones of the same number and size.
--
--# selene: allow(undefined_variable)
local Meter = require("../Meter")
local Recording = require("../Recording")

local MOVES = { move = true }
-- What an interface's change is, if it isn't a color.
local PLACE = { Position = true, Size = true }

return function(): { text: string }
	local folder = script.Parent.Parent:FindFirstChild("replay")
	if folder == nil or folder:FindFirstChild("1") == nil then
		return { text = "### Replay\n\nno recording: see docs/lanes/objects.md" }
	end
	local recording = Recording.read(folder)
	local ways: { Meter.Way } = {}
	local function way(name: string, options: Recording.Options)
		table.insert(ways, {
			name = name,
			make = function(into: Folder): any
				return recording.make(into, options)
			end,
		})
	end
	local function without(...: string): (kind: string, name: string, side: string) -> boolean
		local names = { ... }
		return function(_kind: string, name: string): boolean
			return table.find(names, name) == nil
		end
	end

	way("all of it", { world = "changes", interface = "changes" })
	way("all of it, standing", { world = "still", interface = "still" })
	way("the world", { world = "changes" })
	way("the world, standing", { world = "still" })
	way("the interface", { interface = "changes" })
	way("the interface, standing", { interface = "still" })
	way("the world: moves only", {
		world = "changes",
		wants = function(kind: string, name: string): boolean
			return MOVES[kind] == true or name == "CFrame"
		end,
	})
	way("the world: all but moves", {
		world = "changes",
		wants = function(kind: string, name: string): boolean
			return MOVES[kind] == nil and name ~= "CFrame"
		end,
	})
	way("the world: no Size", { world = "changes", wants = without("Size") })
	way("the world: no colors", { world = "changes", wants = without("Color", "Color3", "Transparency") })
	way("the world: no parts of images", {
		world = "changes",
		wants = without("UVScale", "UVOffset", "TextureContent"),
	})
	way("the world: nothing new or destroyed", {
		world = "changes",
		wants = function(kind: string): boolean
			return kind ~= "new" and kind ~= "destroy"
		end,
	})
	way("the world: none that wait far below", {
		world = "changes",
		has = function(_made: any, away: boolean): boolean
			return not away
		end,
	})
	way("the world: all on one page", { world = "changes", onePage = true })
	way("the interface: none that are hidden", {
		interface = "changes",
		has = function(_made: any, away: boolean): boolean
			return not away
		end,
	})
	way("the interface: no Rotation", { interface = "changes", wants = without("Rotation") })
	way("the interface: no ZIndex", { interface = "changes", wants = without("ZIndex") })
	way("the interface: no Position and Size", {
		interface = "changes",
		wants = function(_kind: string, name: string): boolean
			return not PLACE[name]
		end,
	})
	way("the interface: colors only", {
		interface = "changes",
		wants = function(_kind: string, name: string): boolean
			return string.find(name, "Color", 1, true) ~= nil or string.find(name, "Transparency", 1, true) ~= nil
		end,
	})
	way("all of it, again", { world = "changes", interface = "changes" })

	local result = Meter.run("Replay", ways, { seconds = 4, look = recording.look })
	local text = `{result.text}\n\n{recording.frames} frames.`
	for key, why in recording.refused do
		text ..= `\nNot taken: {key}: {why}`
	end
	print(text)
	return { text = text }
end
