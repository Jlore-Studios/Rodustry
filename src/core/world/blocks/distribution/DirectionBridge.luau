--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DirectionBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- A bridge that only faces one way: what it holds crosses up to range tiles to the
-- same bridge straight ahead of it.
--
-- The translation: drawPlace(x, y, rotation, valid, line) is the 4-argument
-- drawPlace with an optional last argument. The statics currentPlan and otherPlan
-- are module fields, as statics are; otherDst and planFinder are upstream's private
-- instance fields, the finder its own lambda over those statics.
local Angles = require("../../../arc/math/Angles")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Layer = require("../../../graphics/Layer")
local Lod = require("../../../graphics/Lod")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Placement = require("../../../input/Placement")
local Pal = require("../../../graphics/Pal")
local Renderer = require("../../../core/Renderer")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize

local DirectionBridge = setmetatable({}, Block)
DirectionBridge.__index = DirectionBridge

export type DirectionBridge = any

DirectionBridge.currentPlan = nil
DirectionBridge.otherPlan = nil

function DirectionBridge.construct(self: DirectionBridge, name: string)
	Block.construct(self, name)
	self.otherDst = 0
	self.planFinder = function(other: any): boolean
		local currentPlan: any = DirectionBridge.currentPlan
		if
			other.block == self
			and currentPlan ~= other
			and Mathf.clampInt(other.x - currentPlan.x, -1, 1) == Geometry.d4x(currentPlan.rotation)
			and Mathf.clampInt(other.y - currentPlan.y, -1, 1) == Geometry.d4y(currentPlan.rotation)
		then
			local dst = math.max(math.abs(other.x - currentPlan.x), math.abs(other.y - currentPlan.y))
			if dst <= self.otherDst then
				DirectionBridge.otherPlan = other
				self.otherDst = dst
			end
		end
		return false
	end

	self.bridgeRegion = nil
	self.bridgeBotRegion = nil
	self.bridgeLiquidRegion = nil
	self.arrowRegion = nil
	self.dirRegion = nil

	self.range = 4

	self.update = true
	self.solid = true
	self.rotate = true
	self.group = BlockGroup.transportation
	self.noUpdateDisabled = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
	self.drawArrow = false
	self.allowDiagonal = false
	self.regionRotated1 = 1
	self.drawCached = true
end

function DirectionBridge.new(name: string): DirectionBridge
	local self = setmetatable({}, DirectionBridge)
	DirectionBridge.construct(self, name)
	return self
end

function DirectionBridge.init(self: DirectionBridge)
	self:updateClipRadius(f32((self.range + f32(0.5)) * Vars.tilesize))
	Block.init(self)
end

function DirectionBridge.drawPlanRegion(self: DirectionBridge, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.dirRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

function DirectionBridge.drawPlanConfigTop(self: DirectionBridge, plan: any, list: any)
	-- Upstream's planFinder, currentPlan, otherPlan and otherDst: the nearest plan of this block ahead of it.
	local otherDst, otherPlan = self.range, nil :: any
	Block.findPlan(list, plan.x, plan.y, self.range * 2 + 1, function(other: any): boolean
		if
			other.block == self
			and plan ~= other
			and math.clamp(other.x - plan.x, -1, 1) == Geometry.d4x(plan.rotation)
			and math.clamp(other.y - plan.y, -1, 1) == Geometry.d4y(plan.rotation)
		then
			local dst = math.max(math.abs(other.x - plan.x), math.abs(other.y - plan.y))
			if dst <= otherDst then
				otherPlan = other
				otherDst = dst
			end
		end
		return false
	end)

	if otherPlan ~= nil then
		self:drawBridge(plan.rotation, plan:drawx(), plan:drawy(), otherPlan:drawx(), otherPlan:drawy(), nil)
	end
end

function DirectionBridge.icons(self: DirectionBridge): { any }
	return { self.region, self.dirRegion }
end

function DirectionBridge.changePlacementPath(self: DirectionBridge, points: any, rotation: number)
	-- Upstream's overlapper: whether one point reaches the other.
	Placement.calculateNodes(points, self, rotation, function(point: any, other: any): boolean
		return math.max(math.abs(point.x - other.x), math.abs(point.y - other.y)) <= self.range
	end)
end

-- drawPlace(x, y, rotation, valid) and drawPlace(x, y, rotation, valid, line).
function DirectionBridge.drawPlace(
	self: DirectionBridge,
	x: number,
	y: number,
	rotation: number,
	valid: boolean,
	line: boolean?
)
	if line == nil then
		Block.drawPlace(self, x, y, rotation, valid)

		self:drawPlace(x, y, rotation, valid, true)
		return
	end

	local world, range = Vars.world, self.range
	local length = range
	-- The bridge of this block and the player's team at a tile.
	local function bridgeAt(tile: any): any
		local build = if tile ~= nil then tile.build else nil
		return if Building.instanceOf(build, DirectionBridge.DirectionBridgeBuild)
				and build.block == self
				and build.team == (Vars.player :: any):team()
			then build
			else nil
	end

	if line then
		--find input links
		for d = 0, 3 do
			if d == (rotation + 2) % 4 then
				continue
			end

			local dx, dy = Geometry.d4x(d), Geometry.d4y(d)

			for i = 1, range do
				local from = bridgeAt(world:tile(x - dx * i, y - dy * i))

				if from ~= nil then
					if from.rotation == d then
						Drawf.dashLine(
							Pal.place,
							from.x + dx * (tilesize / 2 + 2),
							from.y + dy * (tilesize / 2 + 2),
							from.x + dx * i * tilesize,
							from.y + dy * i * tilesize
						)

						Drawf.square(from.x, from.y, from.block.size * tilesize / 2 + 2.5, 0, Pal.place)
					end
					--always stop when a bridge is encountered, as it blocks incoming bridges from this side
					break
				end
			end
		end
	end

	local found: any = nil
	local dx, dy = Geometry.d4x(rotation), Geometry.d4y(rotation)

	--find the output link
	for i = 1, range do
		local build = bridgeAt(world:tile(x + dx * i, y + dy * i))

		if build ~= nil then
			length = i
			found = build
			break
		end
	end

	if line or found ~= nil then
		Drawf.dashLine(
			Pal.placing,
			x * tilesize + dx * (tilesize / 2 + 2),
			y * tilesize + dy * (tilesize / 2 + 2),
			x * tilesize + dx * length * tilesize,
			y * tilesize + dy * length * tilesize
		)
	end

	if found ~= nil then
		if line then
			Drawf.square(found.x, found.y, found.block.size * tilesize / 2 + 2.5, 0)
		else
			Drawf.square(found.x, found.y, 2)
		end
	end
end

function DirectionBridge.drawBridge(
	self: DirectionBridge,
	rotation: number,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	liquidColor: any
)
	local size, bridgeRegion, bridgeBotRegion = self.size, self.bridgeRegion, self.bridgeBotRegion
	local bridgeLiquidRegion = self.bridgeLiquidRegion
	local bridgeOpacity = Renderer.bridgeOpacity
	Draw.alpha(bridgeOpacity)
	local angle = Angles.angle(x1, y1, x2, y2)
	local cx = (x1 + x2) / 2
	local cy = (y1 + y2) / 2
	local len = math.max(math.abs(x1 - x2), math.abs(y1 - y2)) - size * tilesize

	Draw.rect(bridgeRegion, cx, cy, len, bridgeRegion.height * bridgeRegion:scl(), angle)
	if liquidColor ~= nil then
		Draw.color(liquidColor, f32(liquidColor.a * bridgeOpacity))
		Draw.rect(bridgeLiquidRegion, cx, cy, len, bridgeLiquidRegion.height * bridgeLiquidRegion:scl(), angle)
		Draw.color()
		Draw.alpha(bridgeOpacity)
	end
	if bridgeBotRegion:found() then
		Draw.color(0.4, 0.4, 0.4, f32(f32(0.4) * bridgeOpacity))
		Draw.rect(bridgeBotRegion, cx, cy, len, bridgeBotRegion.height * bridgeBotRegion:scl(), angle)
		Draw.reset()
	end
	Draw.alpha(bridgeOpacity)

	if Lod.l1 then
		Draw.alpha(Lod.alpha1)
		for i = 6, len + size * tilesize - 5, 5 do
			Draw.rect(self.arrowRegion, x1 + Geometry.d4x(rotation) * i, y1 + Geometry.d4y(rotation) * i, angle)
		end
	end

	Draw.reset()
end

function DirectionBridge.positionsValid(self: DirectionBridge, x1: number, y1: number, x2: number, y2: number): boolean
	if x1 == x2 then
		return math.abs(y1 - y2) <= self.range
	elseif y1 == y2 then
		return math.abs(x1 - x2) <= self.range
	else
		return false
	end
end

-- Java's DirectionBridge.DirectionBridgeBuild.
local DirectionBridgeBuild = setmetatable({}, Building)
DirectionBridgeBuild.__index = DirectionBridgeBuild
DirectionBridge.DirectionBridgeBuild = DirectionBridgeBuild
DirectionBridge.buildClass = DirectionBridgeBuild

function DirectionBridgeBuild.construct(self: any, block: any)
	Building.construct(self, block)
	-- The bridge linked to this one from each rotation, 0 to 3: Java's array of four, whose empty places are nil.
	self.occupied = {}
	self.lastLink = nil
end

function DirectionBridgeBuild.drawCached(self: any)
	Draw.rect(self.block.region, self.x, self.y)
	Draw.rect(self.block.dirRegion, self.x, self.y, self:rotdeg())
end

function DirectionBridgeBuild.draw(self: any)
	local link = self:findLink()
	if link ~= nil then
		Draw.z(Layer.power - 1)
		self.block:drawBridge(self.rotation, self.x, self.y, link.x, link.y, nil)
	end
end

function DirectionBridgeBuild.drawSelect(self: any)
	self.block:drawPlace(self.tile.x, self.tile.y, self.rotation, true, false)
	--draw incoming bridges
	for dir = 0, 3 do
		if dir ~= self.rotation then
			local dx, dy = Geometry.d4x(dir), Geometry.d4y(dir)
			local found = self.occupied[(dir + 2) % 4 + 1]

			if found ~= nil then
				local length = math.max(math.abs(found:tileX() - self:tileX()), math.abs(found:tileY() - self:tileY()))
				Drawf.dashLine(
					Pal.place,
					found.x - dx * (tilesize / 2 + 2),
					found.y - dy * (tilesize / 2 + 2),
					found.x - dx * length * tilesize,
					found.y - dy * length * tilesize
				)

				Drawf.square(found.x, found.y, 2, 45, Pal.place)
			end
		end
	end
end

function DirectionBridgeBuild.findLink(self: any): any?
	local block, tile = self.block, self.tile
	local dx, dy = Geometry.d4x(self.rotation), Geometry.d4y(self.rotation)
	for i = 1, block.range do
		local other = tile:nearby(dx * i, dy * i)
		if other ~= nil then
			local build = other.build
			if
				Building.instanceOf(build, DirectionBridgeBuild)
				and build.block == block
				and build.team == self.team
			then
				return build
			end
		end
	end
	return nil
end

-- Whether x is a DirectionBridge: its class, or a superclass of its class, is DirectionBridge.
function DirectionBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DirectionBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DirectionBridge
