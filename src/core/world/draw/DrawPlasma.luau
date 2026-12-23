--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPlasma.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Layered spinning plasma regions over DrawFlame's light fields.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local DrawFlame = require("./DrawFlame")
local Mathf = require("../../arc/math/Mathf")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local DrawPlasma = setmetatable({}, DrawFlame)
DrawPlasma.__index = DrawPlasma

export type DrawPlasma = any

function DrawPlasma.construct(self: DrawPlasma)
	DrawFlame.construct(self)
	self.x = 0
	self.y = 0
	self.regions = nil
	self.suffix = "-plasma-"
	self.plasmas = 4

	self.plasma1 = Color.valueOf("ffd06b")
	self.plasma2 = Color.valueOf("ff361b")
end

function DrawPlasma.new(): DrawPlasma
	local self = setmetatable({}, DrawPlasma)
	DrawPlasma.construct(self)
	return self
end

function DrawPlasma.load(self: DrawPlasma, block: any)
	block.emitLight = true
	self.regions = table.create(self.plasmas)
	for i = 0, self.plasmas - 1 do
		self.regions[i + 1] = Core.atlas:find(block.name .. self.suffix .. i)
	end
end

function DrawPlasma.drawLight(self: DrawPlasma, build: any)
	Drawf.light(
		build.x,
		build.y,
		(110 + Mathf.absin(5, 5)) * build:warmup(),
		Tmp.c1:set(self.plasma2):lerp(self.plasma1, Mathf.absin(7, 0.2)),
		0.8 * build:warmup()
	)
end

function DrawPlasma.draw(self: DrawPlasma, build: any)
	Draw.blend(Blending.additive)
	for i = 0, #self.regions - 1 do
		local r = self.regions[i + 1].width * self.regions[i + 1]:scl()
			- 3
			+ Mathf.absin(Time.time, 2 + i * 1, 5 - i * 0.5)
		Draw.color(self.plasma1, self.plasma2, i / #self.regions)
		Draw.alpha((0.3 + Mathf.absin(Time.time, 2 + i * 2, 0.3 + i * 0.05)) * build:warmup())
		Draw.rect(self.regions[i + 1], build.x + self.x, build.y + self.y, r, r, build:totalProgress() * (12 + i * 6))
	end
	Draw.color()
	Draw.blend()
end

-- Whether x is a DrawPlasma: its class, or a superclass of its class, is DrawPlasma.
function DrawPlasma.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPlasma then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPlasma
