--!strict
-- Rodustry: original file (GPL-3.0).
-- A scene for the demo place until the port draws a world of its own: shapes that show, at a glance, whether the
-- renderer puts, turns, colors and stacks things as the draw list says. Remove it once the world's renderer is in.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local g2d = core:WaitForChild("arc"):WaitForChild("graphics"):WaitForChild("g2d")
local Draw = require(g2d:WaitForChild("Draw")) :: any
local Fill = require(g2d:WaitForChild("Fill")) :: any
local Lines = require(g2d:WaitForChild("Lines")) :: any

local DemoScene = {}

-- Draws it around the world's origin. ticks is the time, in ticks.
function DemoScene.draw(ticks: number)
	-- The tiles of a small floor, red to the right and green upward.
	for x = -4, 4 do
		for y = -4, 4 do
			Draw.color(0.3 + x * 0.06, 0.3 + y * 0.06, 0.35)
			Fill.rect(x * 8, y * 8, 7.5, 7.5)
		end
	end
	-- A square that turns counterclockwise over them, with a smaller, clearer one on top.
	Draw.color(1, 0.8, 0.3)
	Fill.rect(0, 0, 16, 16, ticks)
	Draw.color(0, 0, 0, 0.5)
	Fill.rect(0, 0, 8, 8, ticks)
	-- An arrow that points up: north.
	Draw.color(1, 1, 1)
	Fill.tri(-6, 44, 6, 44, 0, 56)
	Lines.stroke(2)
	Lines.line(0, 36, 0, 44)
	-- A hexagon's outline, and one filled.
	Lines.poly(-60, 0, 6, 12)
	Draw.color(0.4, 0.7, 1)
	Fill.poly(60, 0, 6, 12)
	Draw.reset()
end

return DemoScene
