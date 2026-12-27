--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/modules/LiquidModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: data and storage; the current field is currentField.

-- A building's liquid storage: the amounts, the last liquid handled, the flow rates, and the read/write pair saves
-- use.
--
-- The translation:
--   - Java's float[] liquids is a Luau array of the same length, from 1: a liquid's slot is its id + 1. Amounts round
--     to a float as they are stored (Num.f32), as Java's float array and float arithmetic keep them, and sum
--     accumulates as a float does. The module's statics (flowWindowSize, the flow caches, the flow timer) are module
--     locals, as Java's are.
--   - The private current field is currentField, beside current() (CLAUDE.md, rule 3).
--   - LiquidConsumer and LiquidCalculator are Luau functions, taking a liquid and an amount.
--   - BlockModule's two read forms route through this one read(read, legacy?), nil reading as false, as the header
--     there says. read keeps Java's order: an amount lands in its slot before it is compared with the current one's.
local Bits = require("../../arc/struct/Bits")
local BlockModule = require("./BlockModule")
local ByteArrayOutputStream = require("../../java/ByteArrayOutputStream")
local Idle = require("../../entities/Idle")
local Interval = require("../../arc/util/Interval")
local Num = require("../../java/Num")
local Vars = require("../../Vars")
local WindowedMean = require("../../arc/math/WindowedMean")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local room = ByteArrayOutputStream.room

local LiquidModule = setmetatable({}, BlockModule)
LiquidModule.__index = LiquidModule

export type LiquidModule = any

-- Total number of samples of flow rate that are taken.
LiquidModule.flowWindowSize = 6
-- Interval between which samples are added to the window, in ticks.
LiquidModule.flowPollInterval = 10
-- Visual refresh rate of the value, in ticks. Doesn't affect values, just reduces high-frequency flickering.
LiquidModule.flowVisualRefreshInterval = 15

local flowTimer = Interval.new(2)
local cacheFlow: { any }? = nil
local cacheSums: { number }? = nil
local displayFlow: { number }? = nil
local cacheBits = Bits.new()

-- The buildings that rest until this changes (Idle.luau), or false.
LiquidModule.watch = false
-- Those that a change wakes only if it may leave less of a liquid (Idle.watchLess).
LiquidModule.watchLess = false

function LiquidModule.new(): LiquidModule
	local self = setmetatable({}, LiquidModule)
	self.liquids = table.create(Vars.content:liquids().size, 0)
	self.currentField = Vars.content:liquid(0)
	self.flow = nil
	return self
end

function LiquidModule.updateFlow(self: LiquidModule)
	if flowTimer:get(1, LiquidModule.flowPollInterval) then
		local len = Vars.content:liquids().size
		if #self.liquids ~= len then
			local grown: { number } = table.create(len, 0)
			for i = 1, math.min(#self.liquids, len) do
				grown[i] = self.liquids[i]
			end
			self.liquids = grown
		end

		if self.flow == nil or #(self.flow :: { any }) ~= len or cacheSums == nil or cacheFlow == nil then
			local flows: { any } = cacheFlow or {}
			if #flows ~= #self.liquids then
				flows = {}
				for _ = 1, #self.liquids do
					table.insert(flows, WindowedMean.new(LiquidModule.flowWindowSize))
				end
				cacheFlow = flows
				cacheSums = table.create(#self.liquids, 0)
				displayFlow = table.create(#self.liquids, -1)
			else
				for _, mean in flows do
					mean:reset()
				end
				local sums = cacheSums :: { number }
				for i = 1, #sums do
					sums[i] = 0
				end
				cacheBits:clear()
			end

			local shown = displayFlow :: { number }
			for i = 1, #shown do
				shown[i] = -1
			end

			self.flow = cacheFlow
		end

		local sums = cacheSums :: { number }
		local shown = displayFlow :: { number }
		local updateShown = flowTimer:get(LiquidModule.flowVisualRefreshInterval)

		for i = 1, #self.liquids do
			local mean = (self.flow :: { any })[i]
			mean:add(sums[i])
			if sums[i] > 0 then
				cacheBits:set(i - 1)
			end
			sums[i] = 0
			if updateShown then
				shown[i] = if mean:hasEnoughData() then f32(mean:mean() / LiquidModule.flowPollInterval) else -1
			end
		end
	end
end

function LiquidModule.stopFlow(self: LiquidModule)
	self.flow = nil
end

-- @return current liquid's flow rate in u/s; any value < 0 means 'not ready'.
function LiquidModule.getFlowRate(self: LiquidModule, liquid: any): number
	local shown = displayFlow
	if self.flow == nil or shown == nil then
		return -1
	end
	return f32(shown[liquid.id + 1] * 60)
end

function LiquidModule.hasFlowLiquid(self: LiquidModule, liquid: any): boolean
	return self.flow ~= nil and cacheBits:get(liquid.id)
end

-- Last received or loaded liquid. Only valid for liquid modules with 1 type of liquid.
function LiquidModule.current(self: LiquidModule): any
	return self.currentField
end

function LiquidModule.reset(self: LiquidModule, liquid: any, amount: number)
	if self.watch or self.watchLess then
		Idle.stirLiquids(self)
	end
	for i = 1, #self.liquids do
		self.liquids[i] = 0
	end
	self.liquids[liquid.id + 1] = f32(amount)
	self.currentField = liquid
end

function LiquidModule.set(self: LiquidModule, liquid: any, amount: number)
	if self.watch or self.watchLess then
		Idle.stirLiquids(self)
	end
	if amount >= self.liquids[self.currentField.id + 1] then
		self.currentField = liquid
	end
	self.liquids[liquid.id + 1] = f32(amount)
end

function LiquidModule.currentAmount(self: LiquidModule): number
	return self.liquids[self.currentField.id + 1]
end

function LiquidModule.get(self: LiquidModule, liquid: any): number
	return self.liquids[liquid.id + 1]
end

function LiquidModule.clear(self: LiquidModule)
	if self.watch or self.watchLess then
		Idle.stirLiquids(self)
	end
	for i = 1, #self.liquids do
		self.liquids[i] = 0
	end
end

function LiquidModule.add(self: LiquidModule, liquid: any, amount: number)
	local liquids, slot = self.liquids, liquid.id + 1
	local held = liquids[slot]
	local new = f32(held + f32(amount))
	if new == held and self.currentField == liquid and self.flow == nil then
		-- an amount too small for what is there to show it changes nothing
		return
	end
	if self.watch and (new ~= held or self.currentField ~= liquid) then
		Idle.stir(self)
	end
	if self.watchLess and new < held then
		Idle.stirLess(self)
	end
	liquids[slot] = new
	self.currentField = liquid

	if self.flow ~= nil then
		self:handleFlow(liquid, amount)
	end
end

function LiquidModule.handleFlow(self: LiquidModule, liquid: any, amount: number)
	local sums = cacheSums
	if self.flow ~= nil and sums ~= nil then
		sums[liquid.id + 1] = f32(sums[liquid.id + 1] + Num.max(f32(amount), 0))
	end
end

function LiquidModule.remove(self: LiquidModule, liquid: any, amount: number)
	-- cap to prevent negative removal
	local taken, least = -f32(amount), -self.liquids[liquid.id + 1]
	self:add(liquid, if taken > least then taken else Num.max(taken, least))
end

function LiquidModule.each(self: LiquidModule, cons: (any, number) -> ())
	for i = 1, #self.liquids do
		if self.liquids[i] > 0 then
			cons(Vars.content:liquid(i - 1), self.liquids[i])
		end
	end
end

function LiquidModule.sum(self: LiquidModule, calc: (any, number) -> number): number
	local sum = 0
	for i = 1, #self.liquids do
		if self.liquids[i] > 0 then
			sum = f32(sum + f32(calc(Vars.content:liquid(i - 1), self.liquids[i])))
		end
	end
	return sum
end

function LiquidModule.checkArrayCapacity(self: LiquidModule, size: number)
	if self.watch or self.watchLess then
		Idle.stirLiquids(self)
	end
	if #self.liquids ~= size then
		local grown: { number } = table.create(size, 0)
		for i = 1, math.min(#self.liquids, size) do
			grown[i] = self.liquids[i]
		end
		self.liquids = grown
	end
	cacheFlow = nil
	cacheSums = nil
	displayFlow = nil
	self.flow = nil
end

function LiquidModule.write(self: LiquidModule, write: any)
	local amount = 0
	for _, liquid in self.liquids do
		if liquid > 0 then
			amount += 1
		end
	end

	write:s(amount) -- amount of liquids

	for i = 0, #self.liquids - 1 do
		if self.liquids[i + 1] > 0 then
			write:s(i) -- liquid ID
			write:f(self.liquids[i + 1]) -- liquid amount
		end
	end
end

-- Not upstream's: what write writes, straight into a ByteArrayOutputStream (BuildingComp.writeAllTo).
function LiquidModule.writeTo(self: LiquidModule, out: any)
	local liquids = self.liquids
	local start = room(out, 2 + 6 * #liquids)
	local buf, at = out.buf, start + 2
	for i, amount in liquids do
		-- That is never NaN here, of which a stream writes only one.
		if amount > 0 then
			-- liquid ID, liquid amount
			buffer.writeu16(buf, at, bit32.byteswap(i - 1) // 65536)
			buffer.writef32(buf, at + 2, amount)
			buffer.writeu32(buf, at + 2, bit32.byteswap(buffer.readu32(buf, at + 2)))
			at += 6
		end
	end
	buffer.writeu16(buf, start, bit32.byteswap((at - start) // 6) // 65536)
	out.count = at
end

function LiquidModule.read(self: LiquidModule, read: any, legacy: boolean?)
	if self.watch or self.watchLess then
		Idle.stirLiquids(self)
	end
	local useLegacy = if legacy == nil then false else legacy
	for i = 1, #self.liquids do
		self.liquids[i] = 0
	end
	local count = if useLegacy then read:ub() else read:s()

	for _ = 1, count do
		local liq = Vars.content:liquid(if useLegacy then read:ub() else read:s())
		local amount = read:f()
		if liq ~= nil then
			local liquidid = liq.id
			self.liquids[liquidid + 1] = amount
			if amount > self.liquids[self.currentField.id + 1] then
				self.currentField = liq
			end
		end
	end
end

function LiquidModule.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidModule then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidModule
