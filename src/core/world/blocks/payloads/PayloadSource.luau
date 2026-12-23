--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Generic building that produces other buildings (upstream's summary): a
-- sandbox source that makes whichever block or unit it is configured with,
-- for free, and slides it out.
--
-- The translation: Block.class and UnitType.class, the config keys, are
-- those modules, and the handlers swap the building's configured payload
-- out and restart its scale as upstream's do. canProduce's two forms (a
-- Block, a UnitType) are one method, told apart as it runs.
local Block = require("../../Block")
local BuildPayload = require("./BuildPayload")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local ItemSelection = require("../ItemSelection")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PayloadBlock = require("./PayloadBlock")
local Rules = require("../../../game/Rules")
local TypeIO = require("../../../io/TypeIO")
local UnitPayload = require("./UnitPayload")
local UnitType = require("../../../type/UnitType")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PayloadSource = setmetatable({}, PayloadBlock)
PayloadSource.__index = PayloadSource

export type PayloadSource = any

function PayloadSource.construct(self: PayloadSource, name: string)
	PayloadBlock.construct(self, name)

	self.size = 3
	self.update = true
	self.outputsPayload = true
	self.hasPower = false
	self.rotate = true
	self.configurable = true
	self.selectionRows = 8
	self.selectionColumns = 8
	--make sure to display large units.
	self.clipSize = 120
	self.noUpdateDisabled = true
	self.clearOnDoubleTap = true
	self.regionRotated1 = 1
	self.acceptsUnitPayloads = false
	self.commandable = true

	self:config(Block, function(build: any, block: any)
		if self:canProduce(block) and build.configBlock ~= block then
			build.configBlock = block
			build.unit = nil
			build.payload = nil
			build.scl = 0
		end
	end)

	self:config(UnitType, function(build: any, unit: any)
		if self:canProduce(unit) and build.unit ~= unit then
			build.unit = unit
			build.configBlock = nil
			build.payload = nil
			build.scl = 0
		end
	end)

	self:configClear(function(build: any)
		build.configBlock = nil
		build.unit = nil
		build.payload = nil
		build.scl = 0
	end)
end

function PayloadSource.new(name: string): PayloadSource
	local self = setmetatable({}, PayloadSource)
	PayloadSource.construct(self, name)
	return self
end

function PayloadSource.getPlanConfigs(self: PayloadSource, options: any)
	options:addSeq(Vars.content:blocks():select(function(b: any): boolean
		return self:canProduce(b)
	end))
	options:addSeq(Vars.content:units():select(function(t: any): boolean
		return self:canProduce(t)
	end))
end

function PayloadSource.icons(self: PayloadSource): { any }
	return { self.region, self.outRegion, self.topRegion }
end

function PayloadSource.drawPlanRegion(self: PayloadSource, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.outRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
end

-- canProduce(block) and canProduce(unitType): what the source may make.
function PayloadSource.canProduce(self: PayloadSource, x: any): boolean
	if Block.instanceOf(x) then
		return not x.removed
			and x:isVisible()
			and x.size < self.size
			and x.allowedInPayloads
			and not Rules.isBanned(Vars.state.rules, x)
			and x:environmentBuildable()
	elseif UnitType.instanceOf(x) then
		return not x.removed and not x:isHidden() and not x:isBanned() and x:supportsEnv(Vars.state.rules.env)
	end
	error("ClassCastException: not a Block or a UnitType", 2)
end

local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local PayloadSourceBuild = setmetatable({}, PayloadBlockBuild)
PayloadSourceBuild.__index = PayloadSourceBuild
PayloadSource.PayloadSourceBuild = PayloadSourceBuild
PayloadSource.buildClass = PayloadSourceBuild

export type PayloadSourceBuild = any

function PayloadSourceBuild.construct(self: PayloadSourceBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.unit = nil
	self.configBlock = nil
	self.commandPos = nil
	self.scl = 0
end

function PayloadSourceBuild.getCommandPosition(self: PayloadSourceBuild): any?
	return self.commandPos
end

function PayloadSourceBuild.onCommand(self: PayloadSourceBuild, target: any)
	self.commandPos = target
end

function PayloadSourceBuild.buildConfiguration(self: PayloadSourceBuild, into: any)
	local block, content = self.block, Vars.content
	local function canProduce(made: any): boolean
		return block:canProduce(made)
	end
	ItemSelection.buildTable(
		block,
		into,
		content:blocks():select(canProduce):addAll(content:units():select(canProduce)),
		function(): any
			return self:config()
		end,
		function(value: any)
			self:configure(value)
		end,
		block.selectionRows,
		block.selectionColumns
	)
end

function PayloadSourceBuild.config(self: PayloadSourceBuild): any?
	return if self.unit == nil then self.configBlock else self.unit
end

function PayloadSourceBuild.acceptPayload(_self: PayloadSourceBuild, _source: any, _payload: any): boolean
	return false
end

function PayloadSourceBuild.updateTile(self: PayloadSourceBuild)
	PayloadBlockBuild.updateTile(self)
	if self.payload == nil then
		self.scl = 0
		if self.unit ~= nil then
			self.payload = UnitPayload.new(self.unit:create(self.team))

			local p = self.payload.unit
			if self.commandPos ~= nil and p:isCommandable() then
				p:command():commandPosition(self.commandPos)
			end

			Events.fire(EventType.UnitCreateEvent.new(p, self))
		elseif self.configBlock ~= nil then
			self.payload = BuildPayload.new(self.configBlock, self.team)
		end
		self.payVector:setZero()
		self.payRotation = self:rotdeg()
	end
	self.scl = Mathf.lerpDelta(self.scl, 1, f32(0.1))

	self:moveOutPayload()
end

function PayloadSourceBuild.draw(self: PayloadSourceBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)
	Draw.rect(block.outRegion, self.x, self.y, self:rotdeg())
	Draw.rect(block.topRegion, self.x, self.y)

	Draw.scl(self.scl)
	self:drawPayload()
	Draw.reset()
end

function PayloadSourceBuild.version(_self: PayloadSourceBuild): number
	return 1
end

function PayloadSourceBuild.write(self: PayloadSourceBuild, write: any)
	PayloadBlockBuild.write(self, write)
	write:s(if self.unit == nil then -1 else self.unit.id)
	write:s(if self.configBlock == nil then -1 else self.configBlock.id)
	TypeIO.writeVecNullable(write, self.commandPos)
end

function PayloadSourceBuild.read(self: PayloadSourceBuild, read: any, revision: number)
	PayloadBlockBuild.read(self, read, revision)
	self.unit = Vars.content:unit(read:s())
	self.configBlock = Vars.content:block(read:s())
	if revision >= 1 then
		self.commandPos = TypeIO.readVecNullable(read)
	end
end

-- Whether x is a PayloadSource: its class, or a superclass of its class, is PayloadSource.
function PayloadSource.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadSource then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadSource
