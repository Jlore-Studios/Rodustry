--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/SeaBush.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the loading of its regions; rand is seeded with 0.

-- An underwater bush whose lobes wave.
--
-- Partial (port/status.json): botRegion and centerRegion are @Load fields, which Block.load fills once that is
-- ported. rand, the generator drawBase reseeds from each tile's position before it draws, is seeded with 0 here rather
-- than from the clock, as Rodustry's core never reads it (CLAUDE.md, Purity).
local Angles = require("../../../arc/math/Angles")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Prop = require("./Prop")
local Rand = require("../../../arc/math/Rand")
local Time = require("../../../arc/util/Time")

local f32 = Num.f32

local SeaBush = setmetatable({}, Prop)
SeaBush.__index = SeaBush

export type SeaBush = any

SeaBush.rand = Rand.new()

function SeaBush.construct(self: SeaBush, name: string)
	Prop.construct(self, name)
	self.botRegion = nil
	self.centerRegion = nil

	self.lobesMin = 7
	self.lobesMax = 7
	self.botAngle = 60
	self.origin = f32(0.1)
	self.sclMin = 30
	self.sclMax = 50
	self.magMin = 5
	self.magMax = 15
	self.timeRange = 40
	self.spread = 0

	self.variants = 0
	self.obstructsLight = false
end

function SeaBush.new(name: string): SeaBush
	local self = setmetatable({}, SeaBush)
	SeaBush.construct(self, name)
	return self
end

function SeaBush.drawBase(self: SeaBush, tile: any)
	local rand = SeaBush.rand
	Draw.z(self.layer)
	rand:setSeed(tile:pos())
	local offset = rand:random(180)
	local lobes = rand:randomInt(self.lobesMin, self.lobesMax)
	for i = 0, lobes - 1 do
		local ba = f32(f32(f32(f32(i / lobes) * 360) + offset) + rand:range(self.spread))
		-- Java draws from the generator in the order of its arguments.
		local at = f32(Time.time + rand:random(0, self.timeRange))
		local scl = rand:random(self.sclMin, self.sclMax)
		local angle = f32(ba + Mathf.sin(at, scl, rand:random(self.magMin, self.magMax)))
		local w, h = self.region.width * self.region:scl(), self.region.height * self.region:scl()
		local region = if Angles.angleDist(ba, 225) <= self.botAngle then self.botRegion else self.region

		Draw.rect(
			region,
			tile:worldx() - Angles.trnsx(angle, self.origin) + w * 0.5,
			tile:worldy() - Angles.trnsy(angle, self.origin),
			w,
			h,
			self.origin * 4,
			h / 2,
			angle
		)
	end

	if self.centerRegion:found() then
		Draw.rect(self.centerRegion, tile:worldx(), tile:worldy())
	end
end

return SeaBush
