--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/math/WindowedMean.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: the field mean is meanField; values is a Luau array, from 1.

-- A simple class keeping track of the mean of a stream of values within a certain window. the WindowedMean will only
-- return a value in case enough data has been sampled. After enough data has been sampled the oldest sample will be
-- replaced by the newest in case a new sample is added.
-- @author badlogicgames@gmail.com
--
-- The translation:
-- - The field mean shares its name with the method mean(), so it is meanField.
-- - values is a Luau array: Java's values[i] is values[i + 1], and every index stays Java's. An index outside it
--   errors, as Java's ArrayIndexOutOfBoundsException does, after the same side effects (add's lastValue++).
-- - getWindowValues returns a Luau array.
local Mathf = require("./Mathf")
local Num = require("../../java/Num")

local f32, int32, imod = Num.f32, Num.int32, Num.imod

local FLOAT_MAX_VALUE = f32(3.4028234663852886e38)
local FLOAT_MIN_NORMAL = 2 ^ -126

local WindowedMean = {}
WindowedMean.__index = WindowedMean

type Fields = {
	values: { number },
	addedValues: number,
	lastValue: number,
	meanField: number,
	dirty: boolean,
}
export type WindowedMean = typeof(setmetatable({} :: Fields, WindowedMean))

-- Java's values[index], which throws outside the array.
local function at(values: { number }, index: number): number
	if index < 0 or index >= #values then
		error(`Index {index} out of bounds for length {#values}`, 3)
	end
	return values[index + 1]
end

-- constructor, windowSize specifies the number of samples we will continuously get the mean and variance from. the
-- class will only return meaning full values if at least windowSize values have been added.
-- @param windowSize size of the sample window
function WindowedMean.new(windowSize: number): WindowedMean
	if windowSize < 0 then
		error(`NegativeArraySizeException: {windowSize}`, 2)
	end
	return setmetatable({
		values = table.create(windowSize, 0),
		addedValues = 0,
		lastValue = 0,
		meanField = 0,
		dirty = true,
	}, WindowedMean)
end

function WindowedMean.reset(self: WindowedMean)
	self.addedValues = 0
	self.lastValue = 0
	self.meanField = 0
end

function WindowedMean.get(self: WindowedMean, index: number): number
	return at(self.values, Mathf.modInt(int32(index + self.lastValue), #self.values))
end

-- @return whether the value returned will be meaningful
function WindowedMean.hasEnoughData(self: WindowedMean): boolean
	return self.addedValues >= #self.values
end

-- clears this WindowedMean. The class will only return meaningful values after enough data has been added again.
function WindowedMean.clear(self: WindowedMean)
	self.addedValues = 0
	self.lastValue = 0
	local values = self.values
	for i = 1, #values do
		values[i] = 0
	end
	self.dirty = true
end

function WindowedMean.fill(self: WindowedMean, value: number)
	self.dirty = true
	local values = self.values
	for i = 1, #values do
		values[i] = value
	end
	self.addedValues = #values
end

-- adds a new sample to this mean. In case the window is full the oldest value will be replaced by this new value.
-- @param value The value to add
function WindowedMean.add(self: WindowedMean, value: number)
	local values = self.values
	if self.addedValues < #values then
		self.addedValues += 1
	end
	local index = self.lastValue
	self.lastValue += 1
	at(values, index)
	values[index + 1] = value
	if self.lastValue > #values - 1 then
		self.lastValue = 0
	end
	self.dirty = true
end

-- returns the mean of the samples added to this instance. Only returns meaningful results when at least window_size
-- samples as specified in the constructor have been added.
-- @return the mean
function WindowedMean.mean(self: WindowedMean): number
	if self:hasEnoughData() then
		if self.dirty then
			local values = self.values
			local mean = 0
			for i = 1, #values do
				mean = f32(mean + values[i])
			end

			self.meanField = f32(mean / #values)
			self.dirty = false
		end
		return self.meanField
	else
		return 0
	end
end

-- @return raw mean; can be used before this window has enough data.
function WindowedMean.rawMean(self: WindowedMean): number
	if self:hasEnoughData() then
		return self:mean()
	elseif self.addedValues == 0 then
		return 0
	else
		local sum = 0
		for i = 0, self.lastValue - 1 do
			sum = f32(sum + at(self.values, i))
		end
		return f32(sum / self.addedValues)
	end
end

-- @return the oldest value in the window
function WindowedMean.oldest(self: WindowedMean): number
	return if self.addedValues < #self.values then at(self.values, 0) else at(self.values, self.lastValue)
end

-- @return the value last added
function WindowedMean.latest(self: WindowedMean): number
	local values = self.values
	return at(values, if self.lastValue - 1 == -1 then #values - 1 else self.lastValue - 1)
end

-- @return The standard deviation
function WindowedMean.standardDeviation(self: WindowedMean): number
	if not self:hasEnoughData() then
		return 0
	end

	local mean = self:mean()
	local values = self.values
	local sum = 0
	for i = 1, #values do
		sum = f32(sum + f32(f32(values[i] - mean) * f32(values[i] - mean)))
	end

	return f32(math.sqrt(f32(sum / #values)))
end

function WindowedMean.lowest(self: WindowedMean): number
	local lowest = FLOAT_MAX_VALUE
	for _, value in self.values do
		lowest = Num.min(lowest, value)
	end
	return lowest
end

function WindowedMean.highest(self: WindowedMean): number
	local lowest = FLOAT_MIN_NORMAL
	for _, value in self.values do
		lowest = Num.max(lowest, value)
	end
	return lowest
end

function WindowedMean.getCount(self: WindowedMean): number
	return self.addedValues
end

function WindowedMean.getWindowSize(self: WindowedMean): number
	return #self.values
end

-- @return A new array containing all values currently in the window of the stream, in order from oldest to latest.
-- The length of the array is smaller than the window size if not enough data has been added.
function WindowedMean.getWindowValues(self: WindowedMean): { number }
	local values = self.values
	local windowValues = table.create(self.addedValues, 0)
	if self:hasEnoughData() then
		for i = 0, #windowValues - 1 do
			windowValues[i + 1] = values[imod(i + self.lastValue, #values) + 1]
		end
	else
		table.move(values, 1, self.addedValues, 1, windowValues)
	end
	return windowValues
end

return WindowedMean
