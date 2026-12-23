--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemSeq and UnlockableContent against Java's, by data/upstream/vectors/content-methods.json
-- (tools/extract/VectorsPowerContent.java, which says what each row has).
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")

local Block = require("../../../src/core/world/Block")
local Core: any = require("../../../src/core/arc/Core")
local DataPatcher = require("../../../src/core/mod/DataPatcher")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Fi = require("../../../src/core/arc/files/Fi")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Item = require("../../../src/core/type/Item")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local Items: any = require("../../../src/core/content/Items")
local ItemSeq: any = require("../../../src/core/type/ItemSeq")
local ItemStack: any = require("../../../src/core/type/ItemStack")
local JsonIO: any = require("../../../src/core/io/JsonIO")
local Liquid = require("../../../src/core/type/Liquid")
local Mods: any = require("../../../src/core/mod/Mods")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Planets: any = require("../../../src/core/content/Planets")
local Settings = require("../../../src/core/arc/Settings")
local StatusEffect = require("../../../src/core/type/StatusEffect")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local Vars: any = require("../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/content-methods.json"))

local classes: { [string]: any } = { item = Item, liquid = Liquid, status = StatusEffect, block = Block }

-- Runs a test with the content, settings of its own, and the bundle and the atlas put back after it.
local function game(test: () -> ()): () -> ()
	return function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local settings, bundle, atlas = Core.settings, Core.bundle, Core.atlas
		Core.settings = Settings.new()
		local ok, e = pcall(test)
		Core.settings, Core.bundle, Core.atlas = settings, bundle, atlas
		Vars.init()
		if not ok then
			error(e, 0)
		end
	end
end

-- The recorder writes null as false.
local function value(x: any): any
	return if x == false then nil else x
end

local function bundle(texts: { [string]: string })
	local map = ObjectMap.new()
	for key, text in texts do
		map:put(key, text)
	end
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.bundle:setProperties(map)
end

local function planets(set: any): { string }
	local names = {}
	for _, planet in set:toSeq() do
		table.insert(names, planet.name)
	end
	table.sort(names)
	return names
end

return keep({ Core, Vars }, {
	["an ItemSeq does what Java's does, its counts wrapping as ints"] = game(function()
		local all: { any } = { ItemSeq.new(), ItemSeq.new(), ItemSeq.new(), ItemSeq.new() }
		for n, row in java.seqs do
			local op, at, name, amount, other = row[1], row[2] + 1, row[3], row[4], row[5] + 1
			if (n - 1) % 50 == 0 then
				for _, seq in all do
					seq:clear()
				end
			end
			local seq, by, item = all[at], all[other], Vars.content:item(name)
			local told: { string } = {}
			local function tell(of: any, count: number)
				table.insert(told, of.name)
				table.insert(told, tostring(count))
			end
			if op == "add" then
				seq:add(item, amount)
			elseif op == "addOne" then
				seq:add(item)
			elseif op == "addStack" then
				seq:add(ItemStack.new(item, amount))
			elseif op == "addStacks" then
				seq:add(ItemStack.with(item, amount, Items.lead, 3, item, 2))
			elseif op == "addSeq" then
				if by ~= seq then
					seq:add(by)
				end
			elseif op == "addModule" then
				local module: any = ItemModule.new()
				module:set(item, amount)
				module:set(Items.scrap, 7)
				seq:add(module)
			elseif op == "remove" then
				seq:remove(item, amount)
			elseif op == "removeOne" then
				seq:remove(item)
			elseif op == "removeStack" then
				seq:remove(ItemStack.new(item, amount))
			elseif op == "set" then
				seq:set(item, amount)
			elseif op == "min" then
				seq:min(amount)
			elseif op == "clear" then
				seq:clear()
			elseif op == "checkNegative" then
				seq:checkNegative()
			elseif op == "copy" then
				all[at] = by:copy()
			elseif op == "stacks" then
				all[at] = ItemSeq.new(by:toSeq())
			elseif op == "read" then
				all[at] = JsonIO.read(ItemSeq, JsonIO.write(by))
			elseif op == "has" then
				told = { tostring(seq:has(item)) }
			elseif op == "hasAmount" then
				told = { tostring(seq:has(item, amount)) }
			elseif op == "hasSeq" then
				told = { tostring(seq:has(by)) }
			elseif op == "get" then
				told = { tostring(seq:get(item)) }
			elseif op == "each" then
				seq:each(tell)
			elseif op == "iterator" then
				for _, stack in seq do
					tell(stack.item, stack.amount)
				end
			elseif op == "array" then
				for _, stack in seq:toArray() do
					tell(stack.item, stack.amount)
				end
			elseif op == "print" then
				told = { seq:toString() }
			else
				error(op)
			end
			local got = { table.concat(told, " "), all[at]:toString(), all[at].total }
			assert.equal(got, { row[6], row[7], row[8] }, `op {n}, {op}`)
		end
	end),

	["a content's icons are the regions Java finds"] = game(function()
		for i, row in java.icons do
			local of = classes[row[1]].new(`content-icon-{i - 1}`)
			of.fullOverride = value(row[2])
			local atlas = TextureAtlas.new()
			Core.atlas = atlas
			atlas:addRegion("error", Texture.new("error", 4, 4), 0, 0, 4, 4)
			for _, name in row[3] do
				atlas:addRegion(name, Texture.new(name, 4, 4), 0, 0, 4, 4)
			end
			atlas:setErrorRegion("error")
			of:loadIcon()
			assert.equal({ of.fullIcon.name, of.uiIcon.name }, { row[4], row[5] }, `icon {i}`)
		end
	end),

	["a content is named by the bundle, and unlocked by the settings"] = game(function()
		for i, row in java.names do
			local name = `content-name-{i - 1}`
			local texts = {}
			for _, key in row[2] do
				texts[`{row[1]}.{name}.{key}`] = `{key} of it`
			end
			bundle(texts)
			if row[3] then
				Core.settings:put(name .. "-unlocked", true)
			end
			local of = classes[row[1]].new(name)
			local got =
				{ of.localizedName, of.description or false, of.details or false, of.credit or false, of.unlocked }
			assert.equal(got, { row[4], row[5], row[6], row[7], row[8] }, name)
		end
	end),

	["a mod's content names the mod in its description"] = game(function()
		bundle({ ["mod.display"] = "from {0}!" })
		for i, row in java.described do
			local of = Item.new(`content-described-{i}`) :: any
			of.description = value(row[2])
			if row[1] == "patch" then
				of.minfo.mod = DataPatcher.dpMod
			elseif row[1] then
				local meta = Mods.ModMeta.new()
				meta.name, meta.displayName = "a-mod", row[1]
				of.minfo.mod = Mods.LoadedMod.new(Fi.new("a"), Fi.new(""), nil, nil, meta)
			end
			assert.equal(of:displayDescription(), value(row[3]), `description {i}`)
		end
	end),

	["postInit gives a content its category, its tag and its planets' tabs"] = game(function()
		for i, row in java.tabs do
			local of = classes[row[1]].new(`content-tabs-{i - 1}`)
			of.databaseCategory, of.databaseTag = value(row[2]), value(row[3])
			for _, name in row[4] do
				of.shownPlanets:add(Planets[name])
			end
			for _, name in row[5] do
				of.databaseTabs:add(Planets[name])
			end
			of:postInit()
			local on = {}
			for _, name in { "sun", "serpulo", "erekir", "tantros" } do
				table.insert(on, of:isOnPlanet(Planets[name]))
			end
			table.insert(on, of:isOnPlanet(nil))
			local got = { of.databaseCategory, of.databaseTag, planets(of.databaseTabs), on } :: { any }
			assert.equal(got, { row[6], row[7], row[8], row[9] }, `tabs {i}`)
		end
	end),

	["a content's plain answers are Java's"] = game(function()
		for i, row in java.plain do
			local name = `content-plain-{i - 1}`
			if row[3] then
				Core.settings:put(name .. "-unlocked", true)
			end
			local class = classes[row[1]]
			local of = class.new(name)
			if row[2] then
				function of.isHidden(_self: any): boolean
					return true
				end
			end
			of.alwaysUnlocked = row[4]
			local got: { any } = {
				of:isBanned(),
				of:isHidden(),
				of:showUnlock(),
				of:logicVisible(),
				of:locked(),
				of.inlineDescription,
				of.hideDetails,
				of.hideDatabase,
				of.generateIcons,
				of.allDatabaseTabs,
				of.selectionSize,
				#of:researchRequirements(),
			}
			assert.equal(got, table.move(row, 5, #row, 1, {}), name)
		end
	end),

	["an unlock is told and saved as Java's is, or throws without settings"] = game(function()
		local told: { string } = {}
		local function listener(e: any)
			table.insert(told, `event {e.content.unlocked}`)
		end
		Events.on(EventType.UnlockEvent, listener)
		local settings = Core.settings
		local ok, why = pcall(function()
			for i, row in java.unlocks do
				local op = row[1]
				local of = Item.new(`content-unlock-{i}`) :: any
				of.unlocked, of.alwaysUnlocked = row[2], row[3]
				function of.onUnlock(self: any)
					table.insert(told, `itself {self.unlocked}`)
				end
				told = {}
				Core.settings = if row[4] then settings else nil
				local done = pcall(of[op], of)
				Core.settings = settings
				local saved = of.name .. "-unlocked"
				if settings:has(saved) then
					table.insert(told, `saved {settings:getBool(saved)}`)
				end
				local got = { table.concat(told, ", "), not done, of.unlocked } :: { any }
				assert.equal(got, { row[5], row[6], row[7] }, `{op} {i}`)
			end
		end)
		Core.settings = settings
		Events.remove(EventType.UnlockEvent, listener)
		if not ok then
			error(why, 0)
		end
	end),
})
