--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawWeave.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- The weave region with its sweeping accent line.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Pal = require("../../graphics/Pal")
local Vars = require("../../Vars")

local DrawWeave = setmetatable({}, DrawBlock)
DrawWeave.__index = DrawWeave

export type DrawWeave = any

function DrawWeave.construct(self: DrawWeave)
	DrawBlock.construct(self)
	self.weave = nil
	self.x = 0
	self.y = 0
end

function DrawWeave.new(): DrawWeave
	local self = setmetatable({}, DrawWeave)
	DrawWeave.construct(self)
	return self
end

function DrawWeave.draw(self: DrawWeave, build: any)
	Draw.rect(self.weave, build.x, build.y, build:totalProgress())
	Draw.color(Pal.accent)
	Draw.alpha(build:warmup())
	Lines.lineAngleCenter(
		build.x + self.x + Mathf.sin(build:totalProgress(), 6, Vars.tilesize / 3 * build.block.size),
		build.y + self.y,
		90,
		build.block.size * Vars.tilesize / 2
	)
	Draw.reset()
end

function DrawWeave.icons(self: DrawWeave, _block: any): { any }
	return { self.weave }
end

function DrawWeave.load(self: DrawWeave, block: any)
	self.weave = Core.atlas:find(block.name .. "-weave")
end

-- Whether x is a DrawWeave: its class, or a superclass of its class, is DrawWeave.
function DrawWeave.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawWeave then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawWeave
