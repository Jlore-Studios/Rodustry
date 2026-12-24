--!strict
-- Rodustry: original file (GPL-3.0).
-- What Roblox does about each property that the game sets: 1,000 sprites stand, and in each frame 200 of them get another
-- value of one property. The rows that change nothing are what the others are to be held to. `step` is what setting them
-- took our script, and `more` what came after.
--# selene: allow(undefined_variable)
local Meter = require("../Meter")
local Scenes = require("../Scenes")
local Ways = require("../Ways")

local COUNT, CHANGED = 1000, 200

type Change = (sprite: Ways.Sprite, n: number, on: boolean) -> ()

local function changing(name: string, make: Scenes.Make, change: Change?): Meter.Way
	return {
		name = name,
		make = function(folder)
			local sprites = Scenes.fill(folder, make, COUNT, 1)
			if change == nil then
				return nil
			end
			return function(frame)
				local on = frame % 2 == 0
				for n = 1, CHANGED do
					change(sprites[n * 4], n, on)
				end
			end
		end,
	}
end

local RED, WHITE = Color3.new(1, 0.4, 0.4), Color3.new(1, 1, 1)
local LARGE, SMALL = Vector3.new(0.44, 0.001, 0.44), Vector3.new(0.4, 0.001, 0.4)
local ASIDE = CFrame.new(0.02, 0, 0)

local function size(sprite: Ways.Sprite, _n: number, on: boolean)
	sprite.part.Size = if on then LARGE else SMALL
end
local function move(sprite: Ways.Sprite, _n: number, on: boolean)
	sprite.part.CFrame *= if on then ASIDE else ASIDE:Inverse()
end
local function color(sprite: Ways.Sprite, _n: number, on: boolean)
	sprite.part.Color = if on then RED else WHITE
end
local function clear(sprite: Ways.Sprite, _n: number, on: boolean)
	sprite.part.Transparency = if on then 0.5 else 0.4
end

return function(options: Meter.Options?): { rows: { Meter.Row }, text: string }
	local ways: { Meter.Way } = {
		changing("SurfaceGui: nothing", Ways.gui),
		changing("SurfaceGui: CFrame", Ways.gui, move),
		changing("SurfaceGui: Size", Ways.gui, size),
		changing("SurfaceGui: ImageColor3", Ways.gui, function(sprite, _, on)
			(sprite.label :: ImageLabel).ImageColor3 = if on then RED else WHITE
		end),
		changing("SurfaceGui: ImageTransparency", Ways.gui, function(sprite, _, on)
			(sprite.label :: ImageLabel).ImageTransparency = if on then 0.5 else 0.4
		end),
		changing("SurfaceGui: ImageRectOffset", Ways.gui, function(sprite, _, on)
			(sprite.label :: ImageLabel).ImageRectOffset = Vector2.new(if on then 32 else 64, 0)
		end),
		changing("Decal: nothing", Ways.decal),
		changing("Decal: CFrame", Ways.decal, move),
		changing("Decal: Size", Ways.decal, size),
		changing("Decal: Color3", Ways.decal, function(sprite, _, on)
			(sprite.decal :: Decal).Color3 = if on then RED else WHITE
		end),
		changing("Decal: Transparency", Ways.decal, function(sprite, _, on)
			(sprite.decal :: Decal).Transparency = if on then 0.5 else 0.4
		end),
		changing("Decal: UVOffset", Ways.decal, function(sprite, _, on)
			(sprite.decal :: Decal).UVOffset = Vector2.new(if on then 1 / 16 else 2 / 16, 0)
		end),
		changing("Texture: OffsetStudsU", Ways.texture, function(sprite, _, on)
			(sprite.decal :: Texture).OffsetStudsU = if on then 0.4 else 0.8
		end),
		changing("MeshPart: nothing", Ways.mesh),
		changing("MeshPart: CFrame", Ways.mesh, move),
		changing("MeshPart: Size", Ways.mesh, size),
		changing("MeshPart: Color", Ways.mesh, color),
		changing("MeshPart: Transparency", Ways.mesh, clear),
		changing("plain part: nothing", Ways.faint),
		changing("plain part: Size", Ways.faint, size),
		changing("plain part: Color", Ways.faint, color),
		changing("plain part: Transparency", Ways.faint, clear),
	}
	return Meter.run("Properties", ways, options)
end
