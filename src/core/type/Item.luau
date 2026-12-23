--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/type/Item.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: a generated frame is asked of the packer and the atlas as upstream does.

-- An item: a resource that conveyors carry, drills mine and blocks cost.
--
-- isOnPlanet is UnlockableContent's, which waits for Planets.
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local LAccess = require("../logic/LAccess")
local MultiPacker = require("../graphics/MultiPacker")
local Num = require("../java/Num")
local Pixmaps = require("../arc/graphics/Pixmaps")
local Senseable = require("../logic/Senseable")
local Stat = require("../world/meta/Stat")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local Time = require("../arc/util/Time")
local UnlockableContent = require("../ctype/UnlockableContent")

local f32 = Num.f32

local Item = setmetatable({}, UnlockableContent)
Item.__index = Item

export type Item = any

-- Item(name, color), and Item(name), whose color is a new black.
function Item.construct(self: Item, name: string, color: any?)
	UnlockableContent.construct(self, name)
	-- how explosive this item is.
	self.explosiveness = 0
	-- flammability above 0.3 makes this eligible for item burners.
	self.flammability = 0
	-- how radioactive this item is.
	self.radioactivity = 0
	-- how electrically potent this item is.
	self.charge = 0
	-- drill hardness of the item
	self.hardness = 0
	-- base material cost of this item, used for calculating place times; 1 cost = 1 tick added to build time
	self.cost = 1
	-- When this item is present in the build cost, a block's default health is multiplied by 1 + scaling, where
	-- 'scaling' is summed together for all item requirement types.
	self.healthScaling = 0
	-- if true, this item is of the lowest priority to drills.
	self.lowPriority = false
	-- If >0, this item is animated.
	self.frames = 0
	-- Number of generated transition frames between each frame
	self.transitionFrames = 0
	-- Ticks in-between animation frames.
	self.frameTime = 5
	-- If true, this material is used by buildings. If false, this material will be incinerated in certain cores.
	self.buildable = true
	self.hidden = false

	-- The constructor's body. (Java's color field has no initializer.)
	self.color = if color ~= nil then color else Color.new(Color.black)
end

function Item.new(name: string, color: any?): Item
	local self = setmetatable({}, Item)
	Item.construct(self, name, color)
	return self
end

function Item.isOnPlanet(self: Item, planet: any): boolean
	-- hidden items should not appear on any planet's resource selection screen
	return UnlockableContent.isOnPlanet(self, planet) and not self.hidden
end

function Item.isHidden(self: Item): boolean
	return self.hidden
end

function Item.loadIcon(self: Item)
	UnlockableContent.loadIcon(self)

	--animation code ""borrowed"" from Project Unity - original implementation by GlennFolker and sk7725
	if self.frames > 0 then
		local steps = self.transitionFrames + 1
		local count = self.frames * steps
		local regions: { any } = {}

		if self.transitionFrames <= 0 then
			for i = 1, self.frames do
				regions[i] = Core.atlas:find(self.name .. i)
			end
		else
			for i = 0, self.frames - 1 do
				regions[i * steps + 1] = Core.atlas:find(self.name .. (i + 1))
				for j = 1, self.transitionFrames do
					local index = i * steps + j
					regions[index + 1] = Core.atlas:find(self.name .. "-t" .. index)
				end
			end
		end

		self.fullIcon = TextureRegion.new(self.fullIcon)
		self.uiIcon = TextureRegion.new(self.uiIcon)

		Events.run(EventType.Trigger.update, function()
			local frame = Num.imod(Num.toInt(f32(Time.globalTime / self.frameTime)), count)
			self.fullIcon:set(regions[frame + 1])
			self.uiIcon:set(regions[frame + 1])
		end)
	end
end

function Item.setStats(self: Item)
	self.stats:addPercent(Stat.explosiveness, self.explosiveness)
	self.stats:addPercent(Stat.flammability, self.flammability)
	self.stats:addPercent(Stat.radioactivity, self.radioactivity)
	self.stats:addPercent(Stat.charge, self.charge)
end

function Item.toString(self: Item): string
	return self.localizedName
end

function Item.getContentType(_self: Item): any
	return ContentType.item
end

function Item.createIcons(self: Item, packer: any)
	UnlockableContent.createIcons(self, packer)

	-- create transitions
	if self.frames > 0 and self.transitionFrames > 0 then
		local pixmaps: { any } = {}

		for i = 1, self.frames do
			pixmaps[i] = packer:get(self.name .. i)
		end

		for i = 0, self.frames - 1 do
			for j = 1, self.transitionFrames do
				local f = Num.f32(j / (self.transitionFrames + 1))
				local index = i * (self.transitionFrames + 1) + j

				local res = Pixmaps.blend(pixmaps[i + 1], pixmaps[(i + 1) % self.frames + 1], f)
				packer:add(MultiPacker.PageType.main, `{self.name}-t{index}`, res)
				res:dispose()
			end
		end
	end
end

function Item.sense(self: Item, sensor: any): number
	if sensor == LAccess.color then
		return self.color:toDoubleBits()
	elseif sensor == LAccess.id then
		return self:getLogicId()
	end
	return 0 / 0
end

function Item.senseObject(self: Item, sensor: any): any
	if sensor == LAccess.name then
		return self.name
	end
	return Senseable.noSensed
end

Item.senseContent = Senseable.senseContent

-- Allocates a new array containing all items that generate ores.
function Item.getAllOres(): any
	-- Both load the content, which needs this class.
	local content = (require :: any)("../Vars").content
	local OreBlock = (require :: any)("../world/blocks/environment/OreBlock")
	return content
		:blocks()
		:select(function(b: any): boolean
			return OreBlock.instanceOf(b)
		end)
		:map(function(b: any): any
			return b.itemDrop
		end)
end

function Item.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Item then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Item
