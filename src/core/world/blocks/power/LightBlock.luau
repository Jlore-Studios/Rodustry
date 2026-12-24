--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/LightBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: Integer.class, the config key, is Block.INTEGER.

-- A lamp: it burns power to throw light in a color the player (or a processor) picks, held
-- as the building's int config.
--
-- The translation: Integer.class, the config key, is Block.INTEGER (Block's header), and
-- the handler is upstream's assignment, live on anything holding a color field.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Icon = require("../../../gen/Icon")
local Idle = require("../../../entities/Idle")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Styles = require("../../../ui/Styles")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local LightBlock = setmetatable({}, Block)
LightBlock.__index = LightBlock

export type LightBlock = any

function LightBlock.construct(self: LightBlock, name: string)
	Block.construct(self, name)
	self.brightness = f32(0.9)
	self.radius = 200
	self.topRegion = nil

	self.hasPower = true
	self.update = true
	self.configurable = true
	self.saveConfig = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.swapDiagonalPlacement = true

	self:config(Block.INTEGER, function(tile: any, value: any)
		tile.color = value
	end)
end

function LightBlock.new(name: string): LightBlock
	local self = setmetatable({}, LightBlock)
	LightBlock.construct(self, name)
	return self
end

function LightBlock.init(self: LightBlock)
	self.lightRadius = f32(self.radius * f32(2.5))
	self.lightClipSize = Num.max(self.lightClipSize, f32(self.lightRadius * 3))
	self.emitLight = true

	Block.init(self)
end

function LightBlock.drawPlace(self: LightBlock, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	Drawf.dashCircle(
		x * Vars.tilesize + self.offset,
		y * Vars.tilesize + self.offset,
		f32(self.radius * 0.75),
		Pal.placing
	)
end

function LightBlock.changePlacementPath(self: LightBlock, points: any, rotation: number, _diagonalOn: boolean?)
	-- On first use: Placement needs the blocks.
	local Placement = (require :: any)("../../../input/Placement")
	local placeRadius2 = f32(Mathf.pow(f32(f32(self.radius * f32(0.7)) / Vars.tilesize), 2) * 3)
	Placement.calculateNodes(points, self, rotation, function(point: any, other: any): boolean
		return point:dst2(other) <= placeRadius2
	end)
end

function LightBlock.minimapColor(_self: LightBlock, tile: any): number
	local build = tile.build
	--make sure A is 255
	return if build == nil then 0 else Num.int32(bit32.bor(build.color, 0xff))
end

-- Upstream's inner class LightBuild.
local LightBuild: any = setmetatable({}, Building)
LightBuild.__index = LightBuild
LightBlock.LightBuild = LightBuild
LightBlock.buildClass = LightBuild

function LightBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.color = Pal.accent:rgba()
	self.smoothTime = 1
end

function LightBuild.configured(self: any, player: any, value: any)
	Building.configured(self, player, value)

	if not Vars.headless then
		local renderer: any = Vars.renderer
		renderer.minimap:update(self.tile)
	end
end

function LightBuild.control(self: any, type: any, p1: any, p2: any, p3: any, p4: any)
	if type == LAccess.color then
		self.color = Tmp.c1:fromDouble(p1):rgba8888()

		if not Vars.headless then
			local renderer: any = Vars.renderer
			renderer.minimap:update(self.tile)
		end
	end

	Building.control(self, type, p1, p2, p3, p4)
end

function LightBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.color then
		return Tmp.c1:setInt(self.color):toDoubleBits()
	end
	return Building.sense(self, sensor)
end

function LightBuild.draw(self: any)
	Building.draw(self)
	Draw.color(Tmp.c1:setInt(self.color):aFloat(f32(0.6)))
	Draw.rect(self.block.topRegion, self.x, self.y)
	Draw.color()
end

function LightBuild.updateTile(self: any)
	self.smoothTime = Mathf.lerpDelta(self.smoothTime, self.timeScale, f32(0.1))
end

-- Rests (Idle.luau), since nothing but the drawing goes by smoothTime, and that has it caught up first.
function LightBuild.idleFor(self: any): number
	return if getmetatable(self).updateTile == LightBuild.updateTile and self.enabled then Idle.steady(self) else 0
end

function LightBuild.catchUp(self: any, idle: any, from: number, to: number)
	self.smoothTime = Idle.lerps(idle, self.smoothTime, self.timeScale, f32(0.1), from, to)
end

function LightBuild.buildConfiguration(self: any, table_: any)
	table_
		:button(Icon.pencil, Styles.cleari, function()
			Vars.ui.picker:showColor(Tmp.c1:setInt(self.color):aFloat(0.5), false, function(res: any)
				self:configure(res:rgba())
			end)
			self:deselect()
		end)
		:size(40)
end

function LightBuild.onConfigureBuildTapped(self: any, other: any): boolean
	if self == other then
		self:deselect()
		return false
	end

	return true
end

function LightBuild.drawLight(self: any)
	Idle.settled(self)
	local block = self.block
	Drawf.light(
		self.x,
		self.y,
		f32(block.lightRadius * Num.min(self.smoothTime, 2)),
		Tmp.c1:setInt(self.color),
		f32(block.brightness * self.efficiency)
	)
end

function LightBuild.config(self: any): any
	return self.color
end

function LightBuild.write(self: any, write: any)
	Building.write(self, write)
	write:i(self.color)
end

function LightBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.color = read:i()
end

-- Whether x is a LightBlock: its class, or a superclass of its class, is LightBlock.
function LightBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LightBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LightBlock
