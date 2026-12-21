--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/Battery.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and drawer; no building.

-- Stores power in its buffered consumer and gives it back: it never needs to update, and
-- its light shifts from the empty color to the full one as it charges.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BatteryBuild, upstream's inner class, comes with the buildings.
--   - checkDrawDefault installs its DrawMulti in init as upstream's does (its DrawPower is
--     upstream's field-setting anonymous subclass as one instance, holding these same two
--     colors), so a content battery's drawer matches the initialized dump. load, icons and
--     drawPlanRegion delegate to it and error where Block's load and the atlas do.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Color = require("../../../arc/graphics/Color")
local DrawDefault = require("../../draw/DrawDefault")
local DrawMulti = require("../../draw/DrawMulti")
local DrawPower = require("../../draw/DrawPower")
local DrawRegion = require("../../draw/DrawRegion")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local PowerDistributor = require("./PowerDistributor")

local Battery = setmetatable({}, PowerDistributor)
Battery.__index = Battery

export type Battery = any

function Battery.construct(self: Battery, name: string)
	PowerDistributor.construct(self, name)
	self.drawer = nil

	self.emptyLightColor = Color.valueOf("f8c266")
	self.fullLightColor = Color.valueOf("fb9567")

	self.outputsPower = true
	self.consumesPower = true
	self.canOverdrive = false
	self.flags = EnumSet.of(BlockFlag.battery)
	--TODO could be supported everywhere...
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.destructible = true
	--batteries don't need to update
	self.update = false
end

function Battery.new(name: string): Battery
	local self = setmetatable({}, Battery)
	Battery.construct(self, name)
	return self
end

function Battery.init(self: Battery)
	Block.init(self)

	self:checkDrawDefault()
end

function Battery.checkDrawDefault(self: Battery)
	if self.drawer == nil then
		local power = DrawPower.new()
		power.emptyLightColor = self.emptyLightColor
		power.fullLightColor = self.fullLightColor
		self.drawer = DrawMulti.new({ DrawDefault.new(), power, DrawRegion.new("-top") })
	end
end

function Battery.load(self: Battery)
	self:checkDrawDefault()

	Block.load(self)
	self.drawer:load(self)
end

function Battery.drawPlanRegion(self: Battery, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function Battery.icons(self: Battery): { any }
	return self.drawer:finalIcons(self)
end

function Battery.getRegionsToOutline(self: Battery, out: any)
	self.drawer:getRegionsToOutline(self, out)
end

-- Whether x is a Battery: its class, or a superclass of its class, is Battery.
function Battery.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Battery then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Battery
