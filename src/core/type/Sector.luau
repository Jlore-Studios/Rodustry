--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Sector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: a sector is being played for its owner on a server too (OwnedCampaign).

-- A small section of a planet.
--
-- The translation:
--   - near() and near(cons) are one method: with a consumer it calls it per neighbour, without one it fills and
--     returns the static tmpSeq1, a module local here. The nested SectorRect is Sector.SectorRect.
--   - threats, the static name list, is a module field beside the threat field. Java's float steps in makeRect,
--     getLight and displayThreat round with Num.f32, mostly inside Vec3's and Plane's own operations.
--   - save is a Saves.SaveSlot, held but never made here.

local Blocks = require("../content/Blocks") :: any
local Core = require("../arc/Core")
local Fonts = require("../ui/Fonts")
local Iconc = require("../gen/Iconc")
local ItemSeq = require("./ItemSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local OwnedCampaign = require("../net/OwnedCampaign")
local Plane = require("../arc/math/geom/Plane")
local SectorDifficulty = require("./SectorDifficulty")
local SectorInfo = require("../game/SectorInfo")
local Seq = require("../arc/struct/Seq")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local Vec3 = require("../arc/math/geom/Vec3")

local f32 = Num.f32

local Sector = {}
Sector.__index = Sector

export type Sector = any

Sector.threats = { "low", "medium", "high", "extreme", "eradication" }
local tmpSeq1 = Seq.new()

local SectorRect = {}
SectorRect.__index = SectorRect
Sector.SectorRect = SectorRect

function SectorRect.new(radius: number, center: any, top: any, right: any, rotation: number): any
	local self = setmetatable({}, SectorRect) :: any
	self.center = center
	self.top = top
	self.right = right
	self.result = Vec3.new()
	self.radius = radius
	self.rotation = rotation
	return self
end

-- project's x, y and z, each float step as Vec3.add takes it, without the vector.
function SectorRect.coordinates(self: any, sx: number, sy: number): (number, number, number)
	local nx = f32(f32(sx - 0.5) * 2)
	local ny = f32(f32(sy - 0.5) * 2)
	local center, right, top = self.center, self.right, self.top
	return f32(f32(center.x + f32(right.x * nx)) + f32(top.x * ny)),
		f32(f32(center.y + f32(right.y * nx)) + f32(top.y * ny)),
		f32(f32(center.z + f32(right.z * nx)) + f32(top.z * ny))
end

function SectorRect.project(self: any, sx: number, sy: number): any
	local result = self.result
	result.x, result.y, result.z = self:coordinates(sx, sy)
	return result
end

function Sector.construct(self: Sector, planet: any, tile: any)
	self.save = nil
	self.preset = nil
	self.shieldTarget = nil
	self.info = SectorInfo.new()
	self.threat = 0
	self.generateEnemyBase = false

	self.planet = planet
	self.tile = tile
	self.plane = Plane.new()
	-- empty sector tile needs a special rect
	if #tile.corners == 0 then
		self.rect = SectorRect.new(1, Vec3.Zero:cpy(), Vec3.Y:cpy(), Vec3.X:cpy(), 0)
	else
		self.rect = self:makeRect()
	end
	self.id = tile.id
end

function Sector.new(planet: any, tile: any): Sector
	local self = setmetatable({}, Sector)
	Sector.construct(self, planet, tile)
	return self
end

function Sector.near(self: Sector, cons: ((any) -> ())?): any
	if cons ~= nil then
		for _, tile in self.tile.tiles do
			cons(self.planet:getSector(tile))
		end
		return nil
	end
	tmpSeq1:clear()
	for _, tile in self.tile.tiles do
		tmpSeq1:add(self.planet:getSector(tile))
	end
	return tmpSeq1
end

function Sector.isNear(self: Sector, other: any): boolean
	for _, tile in self.tile.tiles do
		if self.planet:getSector(tile) == other then
			return true
		end
	end
	return false
end

function Sector.displayThreat(self: Sector): string
	local step = f32(0.25)
	local Color = require("../arc/graphics/Color")
	local color = Tmp.c1:set(Color.white):lerp(Color.scarlet, Mathf.round(self.threat, step)):toString()
	local key = if self.preset ~= nil and Mathf.equal(self.preset.difficulty, SectorDifficulty.unreasonable)
		then "unreasonable"
		else Sector.threats[math.min(Num.toInt(f32(self.threat / step)), #Sector.threats - 1) + 1]
	return "[#" .. color .. "]" .. Core.bundle:get("threat." .. key)
end

function Sector.unlocked(self: Sector): boolean
	return self:hasBase() or (self.preset ~= nil and self.preset.alwaysUnlocked)
end

function Sector.allowLaunchSchematics(self: Sector): boolean
	return if self.preset ~= nil and self.preset.overrideLaunchDefaults
		then self.preset.allowLaunchSchematics
		else self.planet.allowLaunchSchematics
end

function Sector.allowLaunchLoadout(self: Sector): boolean
	return if self.preset ~= nil and self.preset.overrideLaunchDefaults
		then self.preset.allowLaunchLoadout
		else self.planet.allowLaunchLoadout
end

local function infoKey(self: Sector): string
	return `{self.planet.name}-s-{self.id}-info`
end

function Sector.saveInfo(self: Sector)
	Core.settings:putJson(infoKey(self), self.info)
end

function Sector.loadInfo(self: Sector)
	self.info = Core.settings:getJson(infoKey(self), SectorInfo :: any, SectorInfo.new)

	-- fix an old naming bug; this doesn't happen with new saves, but old saves need manual fixes
	local info = self.info
	if info.resources:contains(Blocks.water) then
		info.resources:remove(Blocks.water)
		info.resources:add((require :: any)("../content/Liquids").water)
	end

	-- content that is gone reads as nil, which a Seq holds
	if info.resources:containsBoolf(function(u: any): boolean
		return u == nil
	end) then
		info.resources = info.resources:select(function(u: any): boolean
			return u ~= nil
		end)
	end
end

-- Removes any sector info.
function Sector.clearInfo(self: Sector)
	self.info = SectorInfo.new()
	Core.settings:remove(infoKey(self))
end

function Sector.isShielded(self: Sector): boolean
	return self.preset ~= nil
		and self.preset.shieldSectors.size > 0
		and not self:isCaptured()
		and self.preset.shieldSectors:containsBoolf(function(s: any): boolean
			return not s:isCaptured()
		end)
end

function Sector.isAttacked(self: Sector): boolean
	if self:isBeingPlayed() then
		return Vars.state.rules.waves or Vars.state.rules.attackMode
	end
	return self.save ~= nil and (self.info.waves or self.info.attack) and self.info.hasCore
end

function Sector.hasBase(self: Sector): boolean
	return self.save ~= nil
		and self.info.hasCore
		and not (Vars.state:isGame() and Vars.state.rules.sector == self and Vars.state.gameOver)
end

function Sector.isFrozen(self: Sector): boolean
	return self:isAttacked() and not self:isBeingPlayed()
end

function Sector.hasEnemyBase(self: Sector): boolean
	return ((self.generateEnemyBase and self.preset == nil) or (self.preset ~= nil and self.preset.captureWave == 0))
		and (self.save == nil or self.info.attack or not self:hasBase())
end

function Sector.isBeingPlayed(self: Sector): boolean
	--after the launch dialog, a sector is no longer considered being played
	return Vars.state:isGame()
		and Vars.state.rules.sector == self
		and not Vars.state.gameOver
		and not OwnedCampaign.isGuest()
end

function Sector.name(self: Sector): string
	if self.preset ~= nil and self.info.name == nil and (self.preset.requireUnlock or self.preset.showHidden) then
		return self.preset.localizedName
	end
	if self.info.name == nil and self.planet.sectors.size == 1 then
		return self.planet.localizedName
	end
	return if self.info.name == nil then tostring(self.id) else self.info.name
end

function Sector.setName(self: Sector, name: string?)
	self.info.name = name
	self:saveInfo()
end

function Sector.icon(self: Sector): any
	local info, preset = self.info, self.preset
	if info.contentIcon ~= nil then
		return info.contentIcon.uiIcon
	elseif info.icon ~= nil then
		return Fonts.getLargeIcon(info.icon)
	end
	return if preset ~= nil
			and preset.requireUnlock
			and preset:isUnlocked()
			and preset.uiIcon:found()
		then preset.uiIcon
		else nil
end

function Sector.iconChar(self: Sector): string?
	if self.info.contentIcon ~= nil then
		return self.info.contentIcon:emoji()
	end
	if self.info.icon ~= nil then
		-- An icon that isn't known is Java's char 0, as an ObjectIntMap's get gives 0.
		return utf8.char(Iconc.codes[self.info.icon] or 0)
	end
	return nil
end

function Sector.isCaptured(self: Sector): boolean
	if self:isBeingPlayed() then
		return not Vars.state.rules.waves and not Vars.state.rules.attackMode
	end
	return self.save ~= nil and not self.info.waves and not self.info.attack
end

function Sector.hasSave(self: Sector): boolean
	return self.save ~= nil
end

function Sector.locked(self: Sector): boolean
	return not self:unlocked()
end

function Sector.getLight(self: Sector): number
	local normal = Tmp.v31:set(self.tile.v):rotate(Vec3.Y, -self.planet:getRotation()):nor()
	local light = Tmp.v32:set(self.planet.solarSystem.position):sub(self.planet.position):nor()
	return f32(f32(normal:dot(light) + 1) / 2)
end

function Sector.getSize(self: Sector): number
	return if self.planet.generator == nil then 1 else self.planet.generator:getSectorSize(self)
end

function Sector.removeItems(self: Sector, items: any)
	local copy = items:copy()
	copy:each(function(i: any, a: number)
		copy:set(i, -a)
	end)
	self:addItems(copy)
end

function Sector.removeItem(self: Sector, item: any, amount: number)
	local seq = ItemSeq.new()
	seq:add(item, -amount)
	self:addItems(seq)
end

function Sector.addItems(self: Sector, items: any)
	if self:isBeingPlayed() then
		-- The played game's core storage: Team.items() errors until Teams/ItemModule wiring lands there.
		local core = Vars.state.rules.defaultTeam:core()
		if core ~= nil then
			local storage = Vars.state.rules.defaultTeam:items()
			local cap = core.storageCapacity
			items:each(function(item: any, amount: number)
				storage:add(item, math.min(cap - storage:get(item), amount))
			end)
		end
	elseif self:hasBase() then
		items:each(function(item: any, amount: number)
			self.info.items:add(item, math.min(self.info.storageCapacity - self.info.items:get(item), amount))
		end)
		self.info.items:checkNegative()
		self:saveInfo()
	end
end

function Sector.items(self: Sector): any
	local count = ItemSeq.new()
	if self:isBeingPlayed() then
		if Vars.state.rules.defaultTeam:core() ~= nil then
			count:add(Vars.state.rules.defaultTeam:items())
		end
	else
		count:add(self.info.items)
	end
	return count
end

function Sector.toString(self: Sector): string
	return self.planet.name .. "#" .. self.id .. " (" .. self:name() .. ")"
end

Sector.__tostring = Sector.toString

function Sector.makeRect(self: Sector): any
	local corners = table.create(#self.tile.corners)
	for i, corner in self.tile.corners do
		corners[i] = corner.v:cpy():setLength(self.planet.radius)
	end
	Tmp.v33:setZero()
	for _, c in corners do
		Tmp.v33:add(c)
	end
	local center = Tmp.v33:scl(f32(1 / #corners)):cpy()
	local radius = f32(Tmp.v33:dst(corners[1]) * f32(0.98))
	self.plane:set(corners[1], corners[3], corners[5])
	local planeTop = self.plane:project(center:cpy():add(0, 1, 0)):sub(center):setLength(radius)
	local planeRight = self.plane:project(center:cpy():rotate(Vec3.Y, -4)):sub(center):setLength(radius)
	local first = corners[2]:cpy():sub(center)
	local angle = first:angle(planeTop)
	return SectorRect.new(radius, center, planeTop, planeRight, angle)
end

function Sector.instanceOf(x: any): boolean
	return getmetatable(x) == Sector
end

return Sector
