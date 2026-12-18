--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/BaseShield.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and init; no building or drawing.

-- A campaign base's shield dome: it absorbs enemy bullets inside its radius and pushes enemy
-- units out, killing any stuck deep inside.
--
-- The translation: the protected statics paramBuild, bulletConsumer and unitConsumer are module
-- fields, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BaseShieldBuild comes with the buildings. The two static consumers run over
--     its bullets and units, so each errors until then, and paramBuild stays unset.
--   - Rendering: drawPlace.
local Block = require("../../Block")

local BaseShield = setmetatable({}, Block)
BaseShield.__index = BaseShield

export type BaseShield = any

local function notPorted(what: string): never
	error(`BaseShield: not yet ported ({what})`, 3)
end

--protected static BaseShieldBuild paramBuild (nil until a building's update sets it)
--protected static Effect paramEffect
BaseShield.bulletConsumer = function(_bullet: any)
	notPorted("buildings")
end

BaseShield.unitConsumer = function(_unit: any)
	notPorted("buildings")
end

function BaseShield.construct(self: BaseShield, name: string)
	Block.construct(self, name)
	--TODO game rule? or field? should vary by base.
	self.radius = 200
	self.sides = 24

	self.shieldColor = nil

	self.hasPower = true
	self.update = true
	self.solid = true
	self.rebuildable = false
	self.allowedInPayloads = false
end

function BaseShield.new(name: string): BaseShield
	local self = setmetatable({}, BaseShield)
	BaseShield.construct(self, name)
	return self
end

function BaseShield.init(self: BaseShield)
	Block.init(self)

	self:updateClipRadius(self.radius)
end

function BaseShield.drawPlace(_self: BaseShield, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- Whether x is a BaseShield: its class, or a superclass of its class, is BaseShield.
function BaseShield.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BaseShield then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BaseShield
