--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/Battery.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and init; no building or drawer.

-- Stores power in its buffered consumer and gives it back: it never needs to update, and
-- its light shifts from the empty color to the full one as it charges.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BatteryBuild, upstream's inner class, comes with the buildings.
--   - The drawer: checkDrawDefault installs a DrawMulti (a DrawDefault, a DrawPower holding
--     these light colors, a DrawRegion) when none is set, and none of world/draw is ported,
--     so drawer stays nil, hand-made or built (upstream makes its DrawMulti in init, past
--     the constructed dump a content build reads), and load, icons, drawPlanRegion and
--     getRegionsToOutline error. The spec's content compare sets this one field aside.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Color = require("../../../arc/graphics/Color")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local PowerDistributor = require("./PowerDistributor")

local Battery = setmetatable({}, PowerDistributor)
Battery.__index = Battery

export type Battery = any

local function notPorted(what: string): never
	error(`Battery: not yet ported ({what})`, 3)
end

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

-- Upstream installs the DrawMulti here when drawer is nil; world/draw isn't ported, so the
-- drawer stays nil, as PowerGenerator's does.
function Battery.checkDrawDefault(_self: Battery) end

function Battery.load(_self: Battery)
	notPorted("drawer")
end

function Battery.drawPlanRegion(_self: Battery, _plan: any, _list: any)
	notPorted("drawer")
end

function Battery.icons(_self: Battery): { any }
	return notPorted("drawer")
end

function Battery.getRegionsToOutline(_self: Battery, _out: any)
	notPorted("drawer")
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
