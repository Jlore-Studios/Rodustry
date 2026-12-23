--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/DebugCollisionRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: avoidance's int[] is a buffer.

-- Draws what collides, for finding faults: hitboxes, the edges of solid tiles, and units' boxes and circles.
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EntityProcess = require("../entities/EntityProcess")
local Fill = require("../arc/graphics/g2d/Fill")
local Groups = require("../gen/Groups")
local Layer = require("./Layer")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rect = require("../arc/math/geom/Rect")
local Sized = require("../entities/Sized")
local Tmp = require("../arc/util/Tmp")
local Vars: any = require("../Vars")
local World = require("../core/World")

local f32, toInt = Num.f32, Num.toInt
local tilesize = Vars.tilesize

local DebugCollisionRenderer = {}

local edges = { 1, -1, 1, 1, -1, 1, -1, -1 }

function DebugCollisionRenderer.draw()
	local camera, world = Core.camera, Vars.world
	local rect = camera:bounds(Rect.new())
	Draw.draw(Layer.overlayUI, function()
		--hitboxes
		Draw.color(Color.green, f32(0.3))
		Groups.draw:each(function(d: any)
			if EntityProcess.is(d, "HitboxComp") and rect:overlaps(Tmp.r1:setCentered(d.x, d.y, d:clipSize())) then
				Fill.square(d.x, d.y, Sized.hitSize(d) / 2)
			end
		end)

		--tile hitboxes for units
		Lines.stroke(f32(0.4), Color.magenta)

		local rx = Mathf.clampInt(toInt(f32(camera.width / tilesize / 2)) + 1, 0, world:width() // 2)
		local ry = Mathf.clampInt(toInt(f32(camera.height / tilesize / 2)) + 1, 0, world:height() // 2)

		for x = -rx, rx do
			for y = -ry, ry do
				local wx = World.toTile(camera.position.x) + x
				local wy = World.toTile(camera.position.y) + y
				local tile = world:tile(wx, wy)
				if tile ~= nil and tile:solid() then
					for i = 0, 3 do
						local other = tile:nearby(i)
						if other == nil or not other:solid() then
							local j = (i + 1) % 4
							Lines.line(
								wx * tilesize + edges[i * 2 + 1] * tilesize / 2,
								wy * tilesize + edges[i * 2 + 2] * tilesize / 2,
								wx * tilesize + edges[j * 2 + 1] * tilesize / 2,
								wy * tilesize + edges[j * 2 + 2] * tilesize / 2
							)
						end
					end
				end

				if Vars.debugDrawAvoidance and tile ~= nil then
					local avoid = Vars.avoidance:getAvoidance()
					if avoid ~= nil and buffer.readi32(avoid, tile:array() * 4) ~= 0 then
						Draw.color(0, 1, 1, 0.25)
						Fill.square(tile:worldx(), tile:worldy(), 4)
					end
				end
			end
		end

		Groups.draw:each(function(d: any)
			if
				EntityProcess.is(d, "UnitComp")
				and rect:overlaps(Tmp.r1:setCentered(d.x, d.y, d:clipSize()))
				and not d:isFlying()
			then
				d:hitboxTile(Tmp.r1)

				Lines.rect(Tmp.r1)
			end
		end)

		--physics hitboxes
		Lines.stroke(0.5)
		Draw.color(Color.red, 0.5)
		Groups.draw:each(function(d: any)
			if EntityProcess.is(d, "UnitComp") and rect:overlaps(Tmp.r1:setCentered(d.x, d.y, d:clipSize())) then
				Lines.circle(d.x, d.y, f32(d.hitSize * Vars.unitCollisionRadiusScale))
			end
		end)
		Draw.reset()
	end)

	Draw.reset()
end

return DebugCollisionRenderer
