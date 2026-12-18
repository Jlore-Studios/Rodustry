--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/RegenProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building, drawer, drawing or stats.

-- Heals every damaged allied block in a square range continuously, a percent of its health each
-- tick, stacking with no other projector.
--
-- The translation: the private statics taken, mendMap and lastUpdateFrame are module fields, as
-- statics are; lastUpdateFrame is a long, so it is two halves (lastUpdateFrameHi, lastUpdateFrameLo).
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: RegenProjectorBuild comes with the buildings, and with it the statics' use.
--   - The drawer: DrawBlock and DrawDefault (world/draw) aren't ported, so drawer stays nil in a
--     hand-made block and load, icons and drawPlanRegion error. A content build's dumped drawer
--     replaces it, as every dumped value does.
--   - Rendering: drawPlace. Stats: setStats. The ambient sound is nil, as every sound is.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local IntFloatMap = require("../../../arc/struct/IntFloatMap")
local IntSet = require("../../../arc/struct/IntSet")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")

local f32 = Num.f32

local RegenProjector = setmetatable({}, Block)
RegenProjector.__index = RegenProjector

export type RegenProjector = any

RegenProjector.taken = IntSet.new()
--map building pos to mend amount (TODO just use buildings as keys? no lookup)
RegenProjector.mendMap = IntFloatMap.new()
RegenProjector.lastUpdateFrameHi = 4294967295
RegenProjector.lastUpdateFrameLo = 4294967295

local function notPorted(what: string): never
	error(`RegenProjector: not yet ported ({what})`, 3)
end

function RegenProjector.construct(self: RegenProjector, name: string)
	Block.construct(self, name)
	self.range = 14
	--per frame
	self.healPercent = f32(12 / 60)
	self.optionalMultiplier = 2
	self.optionalUseTime = 60 * 8

	self.drawer = nil -- new DrawDefault() (world/draw isn't ported)

	self.effectChance = f32(0.003)
	self.baseColor = Pal.accent
	self.effect = Fx.regenParticle

	self.solid = true
	self.update = true
	self.group = BlockGroup.projectors
	self.hasPower = true
	self.hasItems = true
	self.emitLight = true
	self.suppressable = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.rotateDraw = false
	self.flags = EnumSet.of(BlockFlag.blockRepair)
	self.ambientSound = nil -- Sounds.loopRegen (sounds aren't ported)
	self.ambientSoundVolume = f32(0.45)
end

function RegenProjector.new(name: string): RegenProjector
	local self = setmetatable({}, RegenProjector)
	RegenProjector.construct(self, name)
	return self
end

function RegenProjector.drawPlace(_self: RegenProjector, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function RegenProjector.drawPlanRegion(_self: RegenProjector, _plan: any, _list: any)
	notPorted("drawer")
end

function RegenProjector.outputsItems(_self: RegenProjector): boolean
	return false
end

function RegenProjector.icons(_self: RegenProjector): { any }
	return notPorted("drawer")
end

function RegenProjector.load(_self: RegenProjector)
	notPorted("drawer")
end

function RegenProjector.setStats(_self: RegenProjector)
	notPorted("Stats")
end

-- Whether x is a RegenProjector: its class, or a superclass of its class, is RegenProjector.
function RegenProjector.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RegenProjector then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RegenProjector
