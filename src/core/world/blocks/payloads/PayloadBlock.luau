--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the blends read; no building, pushing or regions.

-- The base of the payload blocks that hold one payload and slide it in and
-- out: how fast it moves and turns, and whether a neighbour feeds it
-- (blends, the alignment read every one of them shares).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadBlockBuild, upstream's inner class, comes with
--     the buildings, and with it the payload carrying.
--   - pushOutput past its progress threshold: the units it shoves are
--     Groups' (M9).
--   - Rendering: load and findFactoryRegion (the atlas). The regions stay
--     nil, as every block's do.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Num = require("../../../java/Num")
local Vars = require("../../../Vars")

local f32 = Num.f32
local idiv = Num.idiv
local imod = Num.imod

local PayloadBlock = setmetatable({}, Block)
PayloadBlock.__index = PayloadBlock

export type PayloadBlock = any

local function notPorted(what: string): never
	error(`PayloadBlock: not yet ported ({what})`, 3)
end

function PayloadBlock.construct(self: PayloadBlock, name: string)
	Block.construct(self, name)
	self.payloadSpeed = f32(0.7)
	self.payloadRotateSpeed = 3

	self.regionSuffix = ""
	self.topRegion = nil
	self.outRegion = nil
	self.inRegion = nil

	self.update = true
	self.sync = true
	self.group = BlockGroup.payloads
	self.acceptsUnitPayloads = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space, Env.underwater))
end

function PayloadBlock.new(name: string): PayloadBlock
	local self = setmetatable({}, PayloadBlock)
	PayloadBlock.construct(self, name)
	return self
end

function PayloadBlock.load(_self: PayloadBlock)
	notPorted("rendering")
end

function PayloadBlock.findFactoryRegion(_self: PayloadBlock, _suf: string): any
	return notPorted("rendering")
end

-- Whether the building in the given direction feeds this one: it outputs
-- payloads, and lines up with this block, facing it if it rotates.
function PayloadBlock.blends(build: any, direction: number): boolean
	local size = build.block.size
	local trns = idiv(build.block.size, 2) + 1
	local accept = build:nearby(Geometry.d4(direction).x * trns, Geometry.d4(direction).y * trns)
	if accept == nil or not accept.block.outputsPayload then
		return false
	end

	--if size is the same, block must either be facing this one, or not be rotating
	if
		accept.block.size == size
		and imod(math.abs(accept:tileX() - build:tileX()), size) == 0 --check alignment
		and imod(math.abs(accept:tileY() - build:tileY()), size) == 0
		and (
			(
				accept.block.rotate
				and accept:tileX() + Geometry.d4(accept.rotation).x * size == build:tileX()
				and accept:tileY() + Geometry.d4(accept.rotation).y * size == build:tileY()
			)
			or not accept.block.rotate
			or not accept.block.outputFacing
		)
	then
		return true
	end

	--if the other block is smaller, check alignment
	if accept.block.size ~= size then
		--check orientation; make sure it's aligned properly with this block.
		local aligned
		if imod(accept.rotation, 2) == 0 then
			--check Y alignment
			aligned = math.abs(accept.y - build.y)
				<= math.abs(size * Vars.tilesize - accept.block.size * Vars.tilesize) / 2
		else
			--check X alignment
			aligned = math.abs(accept.x - build.x)
				<= math.abs(size * Vars.tilesize - accept.block.size * Vars.tilesize) / 2
		end
		--make sure it's facing this block
		return aligned and (not accept.block.rotate or accept:front() == build or not accept.block.outputFacing)
	end

	return false
end

function PayloadBlock.pushOutput(_payload: any, progress: number)
	local thresh = f32(0.55)
	if progress >= thresh then
		notPorted("Groups")
	end
end

-- Whether x is a PayloadBlock: its class, or a superclass of its class, is PayloadBlock.
function PayloadBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadBlock
