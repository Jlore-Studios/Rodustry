--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/pattern/ShootMulti.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: all of it.

-- A pattern that runs each bullet of a source pattern through every destination pattern.
--
-- The translation: ShootMulti(source, dest...) and ShootMulti() are new(source?, dest?) - the varargs dest is a
-- Luau array (CLAUDE.md, rule 3), as upstream keeps dest as an array. Each pattern's handler is a function
-- (ShootPattern.BulletHandler), and the composed Mover applies the source's first, as upstream's does.
local Num = require("../../java/Num")
local ShootPattern = require("./ShootPattern")

local f32 = Num.f32

local ShootMulti = setmetatable({}, ShootPattern)
ShootMulti.__index = ShootMulti

export type ShootMulti = any

function ShootMulti.construct(self: ShootMulti, source: any?, dest: { any }?)
	ShootPattern.construct(self)
	self.source = nil
	self.dest = {}

	if source ~= nil then
		self.source = source
		self.dest = if dest ~= nil then dest else {}
	end
end

function ShootMulti.new(source: any?, dest: { any }?): ShootMulti
	local self = setmetatable({}, ShootMulti)
	ShootMulti.construct(self, source, dest)
	return self
end

-- deep copy needed for flips
function ShootMulti.flip(self: ShootMulti)
	self.source = self.source:copy()
	self.source:flip()
	local dest = table.clone(self.dest)
	self.dest = dest
	for i = 1, #dest do
		dest[i] = dest[i]:copy()
		dest[i]:flip()
	end
end

function ShootMulti.shoot(
	self: ShootMulti,
	totalShots: number,
	handler: ShootPattern.BulletHandler,
	barrelIncrementer: (() -> ())?
)
	self.source:shoot(
		totalShots,
		function(x: number, y: number, rotation: number, delayTicks: number, move: ((any) -> ())?)
			for _, pattern in self.dest do
				pattern:shoot(
					totalShots,
					function(x2: number, y2: number, rot2: number, delay2: number, mover: ((any) -> ())?)
						local both: ((any) -> ())? = nil
						if move ~= nil or mover ~= nil then
							both = function(b: any)
								if move ~= nil then
									move(b)
								end
								if mover ~= nil then
									mover(b)
								end
							end
						end
						handler(f32(x + x2), f32(y + y2), f32(rotation + rot2), f32(delayTicks + delay2), both)
					end,
					nil
				)
			end
		end,
		barrelIncrementer
	)
end

function ShootMulti.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShootMulti then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShootMulti
