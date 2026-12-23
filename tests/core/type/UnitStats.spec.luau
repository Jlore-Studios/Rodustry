--!strict
-- Rodustry: original file (GPL-3.0).
-- What the abilities', the weapons' and the unit types' stats tell the table they are shown in, held to upstream's:
-- tools/extract/VectorsUnitsStats.java says what the vectors hold.
local fs = require("@lune/fs")

local assert = require("../../assert")
local json = require("../../../tools/json")

local Ability = require("../../../src/core/entities/abilities/Ability")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local ContentType = require("../../../src/core/ctype/ContentType") :: any
local Core = require("../../../src/core/arc/Core") :: any
local EnergyFieldAbility = require("../../../src/core/entities/abilities/EnergyFieldAbility")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Locale = require("../../../src/core/java/Locale") :: any
local Num = require("../../../src/core/java/Num")
local Settings = require("../../../src/core/arc/Settings")
local Stat = require("../../../src/core/world/meta/Stat")
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local StatValues = require("../../../src/core/world/meta/StatValues") :: any
local TextFormatter = require("../../../src/core/arc/util/TextFormatter")
local Vars = require("../../../src/core/Vars") :: any
local Weapon = require("../../../src/core/type/Weapon")

local vectors = json.decode(fs.readFile("data/upstream/vectors/units-stats.json"))

-- What Java's anonymous contents with an emoji are.
local EMOJI = { liquid = "<L>", status = "<S>", unit = "<U>" }

local function emojiContent(kind: string): any
	return {
		localizedName = "emoji-" .. kind,
		hasEmoji = function()
			return true
		end,
		emoji = function()
			return EMOJI[kind]
		end,
	}
end

local function value(v: any): any
	if v.f ~= nil then
		return Num.intBitsToFloat(v.f)
	elseif v.i ~= nil then
		return v.i
	elseif v.n ~= nil and string.sub(v.n[2], 1, 6) == "emoji-" then
		-- Java's is content too
		return emojiContent(v.n[1])
	elseif v.n ~= nil then
		local found = Vars.content:getByName(ContentType[v.n[1]], v.n[2])
		assert.truthy(found ~= nil, v.n[2])
		return found
	elseif v.e ~= nil then
		return emojiContent(v.e)
	end
	return v.b
end

local function set(object: any, fields: any)
	for name, v in fields do
		assert.truthy(object[name] ~= nil or v.n ~= nil or v.e ~= nil, `{name} is a field`)
		object[name] = value(v)
	end
end

-- The table, which writes down what it is told as Java's does.
local function told(show: (any) -> ()): { string }
	local log: { string } = {}
	local cell: any = {}
	function cell.wrap(self: any): any
		table.insert(log, "wrap")
		return self
	end
	function cell.width(self: any, width: number): any
		table.insert(log, `width {width}`)
		return self
	end
	function cell.with(self: any, c: any): any
		assert.equal(type(c), "function")
		table.insert(log, "with")
		return self
	end
	show({
		log = log,
		add = function(_self: any, text: string): any
			table.insert(log, "+" .. text)
			return cell
		end,
		row = function(self: any): any
			table.insert(log, "row")
			return self
		end,
	})
	return log
end

-- What a type's leg splash tells, if it has the stat.
local function splashOf(type_: any): { string }?
	type_:checkStats()
	for _, category in type_.stats:toMap():values() do
		local values = category:get(Stat.legSplashDamage)
		if values ~= nil then
			return told(function(t)
				local show = values:first()
				if type(show) == "function" then
					show(t)
				else
					show:display(t)
				end
			end)
		end
	end
	return nil
end

local bundles: { any } = {}
for i, texts in vectors.bundles do
	-- with the formatter of a bundle that is read from a file, as Java's are
	local bundle: any = I18NBundle.createEmptyBundle()
	bundle.formatter = TextFormatter.new(Locale.ENGLISH, true)
	for key, text in texts do
		bundle.properties:put(key, text)
	end
	bundles[i] = bundle
end

-- With upstream's content, which the tests share, and the ammo's stats, which are StatValues', written down as Java's are.
local shared: any = nil
local function withStats(test: (ammo: { any }) -> ()): () -> ()
	return function()
		local content, bundle, ammo = Vars.content, Core.bundle, StatValues.ammo
		local asked: { any } = {}
		StatValues.ammo = function(map: any): (any) -> ()
			table.insert(asked, map)
			return function(table_: any)
				table.insert(table_.log, "ammo")
			end
		end
		local ok, err = pcall(function()
			if shared == nil then
				Vars.content = ContentLoader.new()
				Vars.content:createBaseContent()
				Vars.content:init()
				shared = Vars.content
			end
			Vars.content = shared
			test(asked)
		end)
		Vars.content, Core.bundle, StatValues.ammo = content, bundle, ammo
		if not ok then
			error(err, 0)
		end
	end
end

return {
	["every kind of ability tells its stats, its name and its bundle's key as Java's does"] = withStats(function()
		local kinds = {}
		for i, case in vectors.abilities do
			Core.bundle = bundles[case.bundle + 1]
			local class = (require :: any)(`../../../src/core/entities/abilities/{case.kind}`)
			local ability = class.new()
			set(ability, case.fields)
			local what = `{case.kind}, case {i}`
			assert.equal(ability:getBundle(), case.key, what)
			assert.equal(ability:localized(), case.name, what)
			assert.equal(
				told(function(t)
					ability:addStats(t)
				end),
				case.told,
				what
			)
			kinds[case.kind] = true
		end
		local count = 0
		for _ in kinds do
			count += 1
		end
		assert.equal(count, 16)
	end),

	["weapons of random fields tell their stats as Java's do"] = withStats(function(asked)
		local dagger = Vars.content:unit("dagger")
		for i, case in vectors.weapons do
			Core.bundle = bundles[case.bundle + 1]
			local class: any = if case.kind == "Weapon"
				then Weapon
				else (require :: any)(`../../../src/core/type/weapons/{case.kind}`)
			local weapon = class.new()
			weapon.bullet = BulletType.new()
			set(weapon, case.fields)
			weapon.alwaysContinuous = case.continuous
			set(weapon.shoot, case.shoot)
			set(weapon.bullet, case.bullet)
			table.clear(asked)
			assert.equal(
				told(function(t)
					weapon:addStats(dagger, t)
				end),
				case.told,
				`{case.kind}, case {i}`
			)
			if case.kind ~= "RepairBeamWeapon" then
				assert.equal(#asked, 1)
				assert.equal(asked[1].size, 1)
				assert.truthy(asked[1]:get(dagger) == weapon.bullet)
			end
		end
	end),

	["every unit type's abilities, weapons and leg splash tell their stats as Java's do"] = withStats(function()
		local splashes = 0
		assert.equal(#vectors.types, 70)
		for _, case in vectors.types do
			Core.bundle = bundles[case.bundle + 1]
			local type_ = Vars.content:unit(case.type)
			assert.equal(type_.abilities.size, #case.abilities, case.type)
			for i, want in case.abilities do
				local ability = type_.abilities:get(i - 1)
				assert.equal(ability:localized(), want.name, case.type)
				assert.equal(
					told(function(t)
						ability:addStats(t)
					end),
					want.told,
					`{case.type}, ability {i}`
				)
			end
			assert.equal(type_.weapons.size, #case.weapons, case.type)
			for i, want in case.weapons do
				assert.equal(
					told(function(t)
						type_.weapons:get(i - 1):addStats(type_, t)
					end),
					want,
					`{case.type}, weapon {i}`
				)
			end
			local splash = splashOf(type_)
			if splash ~= nil then
				splashes += 1
			end
			assert.equal(splash, case.splash, case.type)
		end
		assert.truthy(splashes > 0)

		-- The content's own splashes are round numbers: these aren't.
		local toxopid = Vars.content:unit("toxopid")
		local damage, range = toxopid.legSplashDamage, toxopid.legSplashRange
		for i, case in vectors.splashes do
			Core.bundle = bundles[case.bundle + 1]
			set(toxopid, case.fields)
			assert.equal(splashOf(toxopid), case.told, `splash {i}`)
		end
		toxopid.legSplashDamage, toxopid.legSplashRange = damage, range
	end),

	["a unit type's stats list the blocks Java's say it can mine"] = withStats(function()
		local mono = Vars.content:unit("mono")
		local tier, floor, walls, settings = mono.mineTier, mono.mineFloor, mono.mineWalls, Core.settings
		local drillables = StatValues.drillables
		local asked: any = nil
		StatValues.drillables = function(...: any): any
			asked = { ... }
			return drillables(...)
		end
		Core.settings = Settings.new()
		local wrong = {}
		for i, case in vectors.mining do
			mono.mineTier, mono.mineFloor, mono.mineWalls = case.tier, case.floor, case.walls
			Core.settings:put("doubletapmine", case.doubletap)
			asked = nil
			mono:checkStats()
			local blocks: { string }? = nil
			if asked ~= nil then
				local names = {}
				for _, block in Vars.content:blocks() do
					if asked[5](block) then
						table.insert(names, block.name)
					end
				end
				blocks = names
				if asked[1] ~= mono.mineSpeed or asked[2] ~= 1 or asked[3] ~= 1 or asked[4] ~= nil then
					table.insert(wrong, `{i}: the numbers`)
				end
			end
			if table.concat(blocks or { "none" }, " ") ~= table.concat(case.blocks or { "none" }, " ") then
				table.insert(wrong, tostring(i))
			end
		end
		mono.mineTier, mono.mineFloor, mono.mineWalls = tier, floor, walls
		Core.settings, StatValues.drillables = settings, drillables
		mono:checkStats()
		assert.equal(wrong, {})
		assert.equal(#vectors.mining, 48)
	end),

	["a status shows its tooltip, and an ability's panel waits for the styles"] = withStats(function()
		Core.bundle = bundles[1]
		local field = EnergyFieldAbility.new()
		field.status = StatusEffects.burning
		local shown: { any } = {}
		local withTooltip = StatValues.withTooltip
		StatValues.withTooltip = function(element: any, content: any)
			table.insert(shown, { element, content })
		end
		local cell: any = {}
		function cell.wrap(self: any): any
			return self
		end
		cell.width = cell.wrap
		function cell.with(self: any, c: (any) -> ()): any
			c("the label")
			return self
		end
		field:addStats({
			add = function(): any
				return cell
			end,
			row = function() end,
		})
		StatValues.withTooltip = withTooltip
		assert.equal(#shown, 1)
		assert.equal(shown[1][1], "the label")
		assert.truthy(shown[1][2] == StatusEffects.burning)
		assert.errors(function()
			Ability.new():displayTable(nil)
		end, "Ability: not yet ported (Styles)")
	end),
}
