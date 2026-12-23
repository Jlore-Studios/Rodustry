--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ShockMine.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering and the damage stat's contents.

-- A mine an enemy unit sets off by stepping on it: lightning tendrils in every direction, and a
-- ring of bullets if it has a bullet type. It damages itself as it fires.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (the building's
-- draw; the team region stays nil) and stats (setStats' damage value formats its bundle text into the table).
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Bullets = require("../../../content/Bullets")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local Strings = require("../../../arc/util/Strings")

local f32 = Num.f32

local ShockMine = setmetatable({}, Block)
ShockMine.__index = ShockMine

export type ShockMine = any

-- Lightning is the bullets lane's, and required on first use.
local function lightning(): any
	return (require :: any)("../../../entities/Lightning")
end

function ShockMine.construct(self: ShockMine, name: string)
	Block.construct(self, name)
	self.timerDamage = self.timers
	self.timers += 1

	self.cooldown = 80
	self.tileDamage = 5
	self.damage = 13
	self.length = 10
	self.tendrils = 6
	self.lightningColor = Pal.lancerLaser
	self.shots = 6
	self.inaccuracy = 0
	self.bullet = nil
	self.teamAlpha = f32(0.3)
	self.teamTopRegion = nil -- Java's teamRegion, beside Block's own (ContentRegions)

	self.update = false
	self.destructible = true
	self.solid = false
	self.targetable = false
end

function ShockMine.new(name: string): ShockMine
	local self = setmetatable({}, ShockMine)
	ShockMine.construct(self, name)
	return self
end

function ShockMine.setStats(self: ShockMine)
	Block.setStats(self)
	self.stats:add(Stat.damage, function(table_: any)
		local text = Core.bundle:format("bullet.lightning", { self.tendrils, Strings.autoFixed(self.damage, 2) })
		table_:add((string.gsub(text, "%[stat%]", "[white]")))
	end)
end

-- Upstream's inner class ShockMineBuild.
local ShockMineBuild: any = setmetatable({}, Building)
ShockMineBuild.__index = ShockMineBuild
ShockMine.ShockMineBuild = ShockMineBuild
ShockMine.buildClass = ShockMineBuild

function ShockMineBuild.drawTeam(_self: any)
	--no
end

function ShockMineBuild.draw(self: any)
	Building.draw(self)
	Draw.color(self.team.color, self.block.teamAlpha)
	Draw.rect(self.block.teamTopRegion, self.x, self.y)
	Draw.color()
end

function ShockMineBuild.drawCracks(_self: any)
	--no
end

function ShockMineBuild.unitOn(self: any, unit: any)
	local block = self.block
	if self.enabled and unit.team ~= self.team and self:timer(block.timerDamage, block.cooldown) then
		self:triggered()
		self:damage(block.tileDamage)
	end
end

function ShockMineBuild.triggered(self: any)
	local block = self.block
	for _ = 1, block.tendrils do
		lightning().create(
			Bullets.damageLightningGround,
			self.team,
			block.lightningColor,
			block.damage,
			self.x,
			self.y,
			Mathf.random(360),
			block.length
		)
	end
	if block.bullet ~= nil then
		for i = 0, block.shots - 1 do
			-- Upstream's create(owner, x, y, angle), written out: every other argument is what it passes on.
			block.bullet:create(
				self,
				self,
				self.team,
				self.x,
				self.y,
				f32(f32(f32(360 / block.shots) * i) + Mathf.random(block.inaccuracy)),
				-1,
				1,
				1,
				nil,
				nil,
				-1,
				-1
			)
		end
	end
end

-- Whether x is a ShockMine: its class, or a superclass of its class, is ShockMine.
function ShockMine.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShockMine then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShockMine
