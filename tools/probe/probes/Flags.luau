--!strict
-- Rodustry: original file (GPL-3.0).
-- What a part's other properties are worth, for 2,000 plain parts that stand: its shadow, whether rays and touches find it,
-- its material, how clear it is. And what lies over each other: so many pictures as large as the view, one over the other.
--# selene: allow(undefined_variable)
local Lighting = game:GetService("Lighting")

local Meter = require("../Meter")
local Scenes = require("../Scenes")
local Ways = require("../Ways")

local COUNT = 2000

local function plain(name: string, change: (part: BasePart) -> ()): Meter.Way
	return {
		name = name,
		make = function(folder)
			for _, sprite in Scenes.fill(folder, Ways.plain, COUNT, 1) do
				change(sprite.part)
			end
			return nil
		end,
	}
end

local function layers(count: number, make: Scenes.Make): Meter.Way
	return {
		name = `{count} decals as large as the view, one over the other`,
		make = function(folder)
			local page = Ways.pages(1)[1]
			for n = 1, count do
				local sprite = make(page, n, 24)
				sprite.part.CFrame = CFrame.new(0, n * Meter.LEVEL, 0) * CFrame.Angles(0, sprite.turn, 0)
				sprite.part.Parent = folder
			end
			return nil
		end,
	}
end

return function(options: Meter.Options?): { rows: { Meter.Row }, text: string }
	return Meter.run("Flags", {
		plain("as the game's", function() end),
		plain("CastShadow", function(part)
			part.CastShadow = true
		end),
		plain("CanQuery, CanTouch and CanCollide", function(part)
			part.CanQuery, part.CanTouch, part.CanCollide = true, true, true
		end),
		plain("Plastic", function(part)
			part.Material = Enum.Material.Plastic
		end),
		plain("Neon", function(part)
			part.Material = Enum.Material.Neon
		end),
		plain("half clear", function(part)
			part.Transparency = 0.5
		end),
		plain("clear", function(part)
			part.Transparency = 1
		end),
		{
			name = "Lighting.GlobalShadows off",
			make = function(folder)
				Scenes.fill(folder, Ways.plain, COUNT, 1)
				local before = Lighting.GlobalShadows
				Lighting.GlobalShadows = false
				return nil, function()
					Lighting.GlobalShadows = before
				end
			end,
		},
		Scenes.standing("cylinders, seen as discs", Ways.disc, COUNT, 1),
		layers(4, Ways.whole),
		layers(16, Ways.whole),
	}, options)
end
