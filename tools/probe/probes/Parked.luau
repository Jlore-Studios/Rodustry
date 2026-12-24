--!strict
-- Rodustry: original file (GPL-3.0).
-- 1,000 parts that nobody sees: what they cost Roblox where the game parks them (10,000 studs down), a little outside the view, clear, with their gui
-- off, or out of the world. And what it costs to bring 100 of them back and send them away in each frame, both ways.
--# selene: allow(undefined_variable)
local Meter = require("../Meter")
local Scenes = require("../Scenes")
local Ways = require("../Ways")

local COUNT, TURNS = 1000, 100

local function parked(name: string, make: Scenes.Make, how: (Ways.Sprite, number) -> ()): Meter.Way
	return {
		name = name,
		make = function(folder)
			local sprites = Scenes.fill(folder, make, COUNT, 1)
			for n, sprite in sprites do
				how(sprite, n)
			end
			return nil
		end,
	}
end

local function away(sprite: Ways.Sprite)
	sprite.part.CFrame = Scenes.AWAY
end

return function(options: Meter.Options?): { rows: { Meter.Row }, text: string }
	local ways: { Meter.Way } = {
		parked("SurfaceGuis, 10,000 studs down", Ways.gui, away),
		parked("Decals, 10,000 studs down", Ways.decal, away),
		parked("plain parts, 10,000 studs down", Ways.plain, away),
		parked("SurfaceGuis, beside the view", Ways.gui, function(sprite)
			sprite.part.CFrame += Vector3.new(60, 0, 0)
		end),
		parked("SurfaceGuis in the view, off", Ways.gui, function(sprite)
			(sprite.gui :: SurfaceGui).Enabled = false
		end),
		parked("SurfaceGuis in the view, labels clear", Ways.gui, function(sprite)
			(sprite.label :: ImageLabel).ImageTransparency = 1
		end),
		parked("SurfaceGuis, out of the world", Ways.gui, function(sprite)
			sprite.part.Parent = nil
		end),
		parked("clear parts in the view", Ways.clear, function() end),
	}
	for _, way in { { "SurfaceGuis", Ways.gui }, { "Decals", Ways.decal }, { "MeshParts", Ways.mesh } } :: { { any } } do
		for _, byParent in { false, true } do
			table.insert(
				ways,
				{
					name = `{way[1]}: {TURNS} come and go in each frame, {if byParent
						then "by Parent"
						else "by BulkMoveTo"}`,
					make = function(folder: Folder)
						local _, parts, frames = Scenes.fill(folder, way[2], COUNT, 1)
						local some, there, gone = {}, {}, {}
						for n = 1, TURNS do
							some[n], there[n], gone[n] = parts[n], frames[n], Scenes.AWAY
						end
						return function(frame: number)
							local on = frame % 2 == 0
							if byParent then
								for _, part in some do
									part.Parent = if on then folder else nil
								end
							else
								workspace:BulkMoveTo(
									some,
									if on then there else gone,
									Enum.BulkMoveMode.FireCFrameChanged
								)
							end
						end
					end,
				} :: Meter.Way
			)
		end
	end
	return Meter.run("Parked", ways, options)
end
