--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/BeamNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and the bar slots; no building, links or drawing.

-- Erekir's node: it shoots a beam down each row and column to the first powered block in
-- range, and relinks whenever the world changes. PowerNodes are invisible to it.
--
-- The translation: the private static maxRange, the preview bound getNodeLinks searches
-- within, is a module field, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BeamNodeBuild, upstream's inner class, comes with the buildings, and
--     with it getNodeLinks, which searches the team's building tree.
--   - Rendering: drawPlace and drawLaser; changePlacementPath, which is Placement's.
--     UI: setBars stores PowerNode's balance bars, their contents error.
--     The beam regions stay nil, as every block's do.
local Block = require("../../Block")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local PowerBlock = require("./PowerBlock")
local PowerNode = require("./PowerNode")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BeamNode = setmetatable({}, PowerBlock)
BeamNode.__index = BeamNode

export type BeamNode = any

--maximum expected range of any beam node; used for previews
BeamNode.maxRange = 30

local function notPorted(what: string): never
	error(`BeamNode: not yet ported ({what})`, 3)
end

function BeamNode.construct(self: BeamNode, name: string)
	PowerBlock.construct(self, name)
	self.range = 5

	self.laser = nil
	self.laserEnd = nil

	self.laserColor1 = Color.white
	self.laserColor2 = Color.valueOf("ffd9c2")
	self.pulseScl = 7
	self.pulseMag = f32(0.05)
	self.laserWidth = f32(0.4)

	self.consumesPower = false
	self.outputsPower = false
	self.drawDisabled = false
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.allowDiagonal = false
	self.underBullets = true
	self.priority = TargetPriority.transport
end

function BeamNode.new(name: string): BeamNode
	local self = setmetatable({}, BeamNode)
	BeamNode.construct(self, name)
	return self
end

function BeamNode.setBars(self: BeamNode)
	Block.setBars(self)

	self:addBar("power", PowerNode.makePowerBalance())
	self:addBar("batteries", PowerNode.makeBatteryBalance())
end

function BeamNode.setStats(self: BeamNode)
	Block.setStats(self)

	self.stats:add(Stat.powerRange, self.range, StatUnit.blocks)
end

function BeamNode.init(self: BeamNode)
	Block.init(self)

	self:updateClipRadius(f32((self.range + 1) * Vars.tilesize))
end

function BeamNode.drawPlace(_self: BeamNode, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function BeamNode.changePlacementPath(_self: BeamNode, _points: any, _rotation: number, _diagonalOn: boolean?)
	notPorted("Placement")
end

-- Iterates through linked nodes of a block at a tile. All returned buildings are beam nodes.
function BeamNode.getNodeLinks(_tile: any, _block: any, _team: any, _others: (any) -> ())
	notPorted("World")
end

-- Note that x1 and y1 are expected to be coordinates of the node to draw the beam from.
function BeamNode.drawLaser(
	_self: BeamNode,
	_x1: number,
	_y1: number,
	_x2: number,
	_y2: number,
	_size1: number,
	_size2: number
)
	notPorted("rendering")
end

-- Whether x is a BeamNode: its class, or a superclass of its class, is BeamNode.
function BeamNode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BeamNode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BeamNode
