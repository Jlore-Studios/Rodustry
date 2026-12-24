--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether what lies over something is drawn over it, one level (0.03 studs) higher. It times nothing: it stays on the screen for a picture. The left
-- half has today's SurfaceGuis, the right half Decals with UVScale, and both should look the same. In each stack the disc
-- furthest right is on top, over the one before it. Each stack is made with the levels the wrong way around, and moved into place a second later
-- by BulkMoveTo, as the game moves what it made before.
--
--   1  one page, made from the lowest up                 5  a small one over a large one, and a large one over small ones
--   2  one page, made from the highest down              6  pictures, a plain part and a half clear one in turn
--   3  two pages in turn, made from the highest down     7  a picture, a label on a SurfaceGui, a picture, a label
--   4  as 3, half clear                                  8  as 3, with 12 to a stack, each a little further right
--# selene: allow(undefined_variable)
local Meter = require("../Meter")
local Ways = require("../Ways")

-- One sprite of a stack: how it is made, its page and cell, its size, and where its middle is from the stack's.
type One = { make: any, page: number, cell: number, size: number, x: number, z: number, clear: boolean }

local function fade(sprite: Ways.Sprite)
	if sprite.decal ~= nil then
		sprite.decal.Transparency = 0.4
	elseif sprite.label ~= nil then
		sprite.label.ImageTransparency = 0.4
	end
end

-- The stack of a row, from the lowest up. way is the half's.
local function stackOf(row: number, way: any, first: number): { One }
	local stack: { One } = {}
	local function add(make: any, page: number, size: number, x: number, z: number)
		local n = #stack + 1
		table.insert(
			stack,
			{ make = make, page = page, cell = first + n * 3, size = size, x = x, z = z, clear = row == 4 }
		)
	end
	if row == 5 then
		add(way, 1, 1.2, -0.3, 0)
		add(way, 2, 0.4, -0.7, 0.2)
		add(way, 1, 0.4, 0.1, 0.2)
		add(way, 2, 1.2, 0.6, 0)
	elseif row == 8 then
		for n = 1, 12 do
			add(way, n % 2 + 1, 1, (n - 6.5) * 0.12, 0)
		end
	else
		for n = 1, 4 do
			local make = way
			if row == 6 and n % 2 == 0 then
				make = if n == 2 then Ways.plain else Ways.faint
			elseif row == 7 and n % 2 == 0 then
				make = Ways.gui
			end
			add(make, if row <= 2 then 1 else n % 2 + 1, 1, (n - 2.5) * 0.35, (n % 2) * 0.12)
		end
	end
	return stack
end

return function(): { text: string }
	Meter.stage()
	local before = workspace:FindFirstChild("ProbeLooks")
	if before ~= nil then
		before:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ProbeLooks"
	folder.Parent = workspace
	local pages = Ways.pages(2)
	local parts: { BasePart }, frames: { CFrame } = {}, {}
	for half, way in { Ways.gui, Ways.decal } :: { any } do
		for row = 1, 8 do
			for at = 1, 4 do
				local x, z = (if half == 1 then -10.6 else 0.5) + (at - 0.5) * 2.5, -5 + (row - 0.5) * 1.25
				local stack = stackOf(row, way, at * 20 + row)
				for n = 1, #stack do
					-- The order they are made in, and the level that each is on at first and in the end.
					local level = if row == 1 then n else #stack + 1 - n
					local one = stack[level]
					local sprite = one.make(pages[one.page], one.cell, one.size)
					if one.clear then
						fade(sprite)
					end
					local turned = CFrame.Angles(0, sprite.turn, 0)
					sprite.part.CFrame = CFrame.new(x + one.x, (#stack - level) * Meter.LEVEL, z + one.z) * turned
					sprite.part.Parent = folder
					table.insert(parts, sprite.part)
					table.insert(frames, CFrame.new(x + one.x, level * Meter.LEVEL, z + one.z) * turned)
				end
			end
		end
	end
	task.wait(1)
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	local text = "### Order\n\nto be looked at: the right half should be as the left"
	print(text)
	return { text = text }
end
