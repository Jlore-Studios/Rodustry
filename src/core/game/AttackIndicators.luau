--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/AttackIndicators.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated Indicator struct is written out here.

-- Updates and stores attack indicators for the minimap.
--
-- The translation: Java's build generates Indicator from the @Struct IndicatorStruct { int pos; float time }, a long
-- with pos in its low 32 bits and time's bits in its high ones. A LongSeq keeps a long as two halves, so an
-- indicator's pos is items[2i + 1] and its time items[2i + 2]. Indicator.get, pos and time read and write those.
local IntIntMap = require("../arc/struct/IntIntMap")
local LongSeq = require("../arc/struct/LongSeq")
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local Time = require("../arc/util/Time")

local duration = 15 * 60

local scratch = buffer.create(4)

-- Float.intBitsToFloat of a high half.
local function toTime(hi: number): number
	buffer.writeu32(scratch, 0, hi)
	return buffer.readf32(scratch, 0)
end

local function fromTime(ticks: number): number
	buffer.writef32(scratch, 0, ticks)
	return buffer.readu32(scratch, 0)
end

local AttackIndicators = {}
AttackIndicators.__index = AttackIndicators

export type AttackIndicators = typeof(setmetatable(
	{} :: { indicators: LongSeq.LongSeq, posToIndex: IntIntMap.IntIntMap },
	AttackIndicators
))

function AttackIndicators.new(): AttackIndicators
	return setmetatable({
		indicators = LongSeq.new(false, 16),
		posToIndex = IntIntMap.new(),
	}, AttackIndicators)
end

function AttackIndicators.list(self: AttackIndicators): LongSeq.LongSeq
	return self.indicators
end

function AttackIndicators.clear(self: AttackIndicators)
	self.indicators:clear()
	self.posToIndex:clear()
end

function AttackIndicators.add(self: AttackIndicators, x: number, y: number)
	local pos = Point2.pack(x, y)
	local index = self.posToIndex:get(pos, -1)

	-- there is an existing indicator...
	if index ~= -1 then
		-- reset its time (new attack)
		self.indicators.items[2 * index + 2] = 0
	else
		-- new indicator created
		self.indicators:add(0, bit32.band(pos, 0xffffffff))
		self.posToIndex:put(pos, self.indicators.size - 1)
	end
end

function AttackIndicators.update(self: AttackIndicators)
	local items = self.indicators.items
	local i = 0
	while i < self.indicators.size do
		local ticks = Num.f32(toTime(items[2 * i + 2]) + Time.delta)
		items[2 * i + 2] = fromTime(ticks)

		if ticks >= duration then
			local pos = Num.int32(items[2 * i + 1])
			-- remove the indicator as it has timed out, make sure to not skip the next one
			self.indicators:removeIndex(i)
			self.posToIndex:remove(pos)

			if self.indicators.size > 0 then
				-- relocation of head to this new index
				self.posToIndex:put(Num.int32(items[2 * i + 1]), i)
			end

			i -= 1
		end
		i += 1
	end
end

return AttackIndicators
