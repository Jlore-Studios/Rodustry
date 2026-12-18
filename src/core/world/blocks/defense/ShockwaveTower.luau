--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShockwaveTower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building, drawing or stats.

-- Emits a damaging shockwave at enemy bullets in range: each bullet loses wave damage, split past
-- falloffCount bullets, and dies if that covers its own.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ShockwaveTowerBuild comes with the buildings, and with it the wave.
--   - Rendering: drawPlace and the heat region, which stays nil. Stats: setStats. The shoot sound
--     is nil, as every sound is.
local Block = require("../../Block")
local Color = require("../../../arc/graphics/Color")
local Fx = require("../../../content/Fx")
local Pal = require("../../../graphics/Pal")

local ShockwaveTower = setmetatable({}, Block)
ShockwaveTower.__index = ShockwaveTower

export type ShockwaveTower = any

local function notPorted(what: string): never
	error(`ShockwaveTower: not yet ported ({what})`, 3)
end

function ShockwaveTower.construct(self: ShockwaveTower, name: string)
	Block.construct(self, name)
	self.timerCheck = self.timers
	self.timers += 1

	self.range = 110
	self.reload = 60 * 1.5
	self.bulletDamage = 160
	self.falloffCount = 20
	self.shake = 2
	--checking for bullets every frame is costly, so only do it at intervals even when ready.
	self.checkInterval = 8
	self.shootSound = nil -- Sounds.shockwaveTower (sounds aren't ported)
	self.waveColor = Pal.accent
	self.heatColor = Pal.turretHeat
	self.shapeColor = Color.valueOf("f29c83")
	self.cooldownMultiplier = 1
	self.hitEffect = Fx.hitSquaresColor
	self.waveEffect = Fx.pointShockwave

	--TODO switch to drawers eventually or something
	self.shapeRotateSpeed = 1
	self.shapeRadius = 6
	self.shapeSides = 4

	self.heatRegion = nil

	self.update = true
	self.solid = true
end

function ShockwaveTower.new(name: string): ShockwaveTower
	local self = setmetatable({}, ShockwaveTower)
	ShockwaveTower.construct(self, name)
	return self
end

function ShockwaveTower.setStats(_self: ShockwaveTower)
	notPorted("Stats")
end

function ShockwaveTower.drawPlace(_self: ShockwaveTower, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- Whether x is a ShockwaveTower: its class, or a superclass of its class, is ShockwaveTower.
function ShockwaveTower.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShockwaveTower then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShockwaveTower
