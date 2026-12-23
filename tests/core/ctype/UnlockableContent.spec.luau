--!strict
-- Rodustry: original file (GPL-3.0).
-- UnlockableContent's unlocks (src/core/ctype/UnlockableContent.luau): what each saves to the settings, when it tells
-- the game, and what a game whose host made no settings does. What counts as unlocked, here and for the host, in a campaign
-- or out of it, is held to Java's by data/upstream/vectors/liquids-control.json (tools/extract/VectorsLiquidsControl.java).

local Core = require("../../../src/core/arc/Core")
local DataPatcher = require("../../../src/core/mod/DataPatcher") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Item = require("../../../src/core/type/Item")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Settings = require("../../../src/core/arc/Settings")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")

-- Runs a test with settings of its own and an empty content list, and with the unlocked content's names.
local function withSettings(test: (told: { string }) -> ()): () -> ()
	return function()
		Vars.init()
		local before = Core.settings
		Core.settings = Settings.new()
		local told = {}
		local function listener(e: any)
			table.insert(told, e.content.name)
		end
		Events.on(EventType.UnlockEvent, listener)
		local ok, err = pcall(test, told)
		Events.remove(EventType.UnlockEvent, listener)
		Core.settings = before
		if not ok then
			error(err, 0)
		end
	end
end

return keep({ Core, Vars }, {
	["a mod's content is described with the mod's name"] = withSettings(function()
		local bundle: any = I18NBundle.createEmptyBundle()
		bundle:setProperties(ObjectMap.of("mod.display", "from {0}"))
		Core.bundle = bundle
		local item: any = Item.new("thing")
		item.description = "a thing"
		assert.equal(item:displayDescription(), "a thing")
		item.minfo.mod = { meta = { displayName = "some mod" } }
		assert.equal(item:displayDescription(), "a thing\nfrom some mod")
		item.minfo.mod = DataPatcher.dpMod
		assert.equal(item:displayDescription(), "a thing")
	end),

	["what is unlocked is what Java says, on a client as well"] = withSettings(function()
		local cases = json.decode(require("@lune/fs").readFile("data/upstream/vectors/liquids-control.json")).unlocks
		assert.equal(#cases, 48)
		local item: any = Item.new("thing")
		for i, case in cases do
			local role = case[1]
			Vars.net = if role == 0
				then nil
				else {
					client = function(): boolean
						return role == 2
					end,
				}
			local rules = Vars.state.rules
			rules.researched:clear()
			item.unlocked, item.alwaysUnlocked = case[2], case[4]
			if case[3] then
				rules.researched:add(item)
			end
			rules.sector = if case[5] then {} else nil
			local got = { item:isUnlocked(), item:unlockedHost(), item:unlockedNow(), item:unlockedNowHost() }
			assert.equal(got, { case[6], case[7], case[8], case[9] }, `case {i}`)
		end
	end),

	["unlock saves, tells the content and then the game, once"] = withSettings(function(told)
		local item = Item.new("thing")
		assert.equal(item:isUnlocked(), false)
		function item.onUnlock(self: any)
			assert.equal(self.unlocked, true)
			assert.equal(Core.settings:getBool("thing-unlocked", false), true)
			table.insert(told, "itself")
		end
		item:unlock()
		item:unlock()
		assert.equal(item:isUnlocked(), true)
		assert.equal(table.concat(told, " "), "itself thing")
	end),

	["content that is always unlocked isn't unlocked again"] = withSettings(function(told)
		local item = Item.new("thing")
		item.alwaysUnlocked = true
		item:unlock()
		item:quietUnlock()
		assert.equal(item.unlocked, false)
		assert.equal(Core.settings:has("thing-unlocked"), false)
		assert.equal(#told, 0)
	end),

	["quietUnlock saves and tells nobody, and clearUnlock locks it again"] = withSettings(function(told)
		local item = Item.new("thing")
		item:clearUnlock()
		assert.equal(Core.settings:has("thing-unlocked"), false, "it was locked")
		item:quietUnlock()
		assert.equal(item:isUnlocked(), true)
		assert.equal(Core.settings:getBool("thing-unlocked", false), true)
		item:clearUnlock()
		assert.equal(item:isUnlocked(), false)
		assert.equal(Core.settings:getBool("thing-unlocked", true), false)
		assert.equal(#told, 0)
	end),

	["content starts as the settings say it was left"] = withSettings(function()
		Core.settings:put("thing-unlocked", true)
		assert.equal(Item.new("thing"):isUnlocked(), true)
		assert.equal(Item.new("other"):isUnlocked(), false)
	end),

	-- As Java's does (ContentMethods.spec): the field is set before the settings are asked to save it.
	["without settings, an unlock errors where it would save"] = function()
		Vars.init()
		local before = Core.settings
		Core.settings = nil
		local item = Item.new("thing")
		local ok, err = pcall(item.unlock, item)
		Core.settings = before
		assert.equal(ok, false)
		assert.truthy(string.find(tostring(err), "attempt to index nil", 1, true) ~= nil)
		assert.equal(item:isUnlocked(), true)
	end,
})
