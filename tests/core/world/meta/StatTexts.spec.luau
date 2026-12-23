--!strict
-- Rodustry: original file (GPL-3.0).
-- The text of stats against Java's: every Stat's, StatCat's and StatUnit's name, Stats.statInfo's tooltips, the
-- StatValues that are plain text, and StatValues.statusText. tools/extract/VectorsPower.java (statTexts) writes
-- data/upstream/vectors/stattexts.json with a bundle that answers "???key???", so a text shows the key it came from.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local statshape = require("../../../statshape")

local Core = require("../../../../src/core/arc/Core")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local ContentType = require("../../../../src/core/ctype/ContentType")
local Num = require("../../../../src/core/java/Num")
local Stat = require("../../../../src/core/world/meta/Stat")
local StatCat = require("../../../../src/core/world/meta/StatCat")
local StatUnit = require("../../../../src/core/world/meta/StatUnit")
local StatValues = require("../../../../src/core/world/meta/StatValues")
local Stats = require("../../../../src/core/world/meta/Stats")
local Vars = require("../../../../src/core/Vars")

-- What null decodes to, since a hole would shorten its array.
local NULL = table.freeze({})
local java: any = json.decode(fs.readFile("data/upstream/vectors/stattexts.json"), { null = NULL })

-- Runs fn with an empty bundle, handing it the bundle's texts, then puts the old one back.
local function withBundle(fn: (any) -> ())
	local old = Core.bundle
	Core.bundle = I18NBundle.createEmptyBundle()
	local ok, err = pcall(fn, Core.bundle:getProperties())
	Core.bundle = old
	if not ok then
		error(err, 0)
	end
end

local function given(v: any): any
	return if v == NULL then nil else v
end

local shown = statshape.shown

-- What shown gives, on a line.
local function line(texts: { { any } }): string
	local out = {}
	for _, text in texts do
		table.insert(out, `{text[1]} ({if text[2] then "left" else "plain"}, {text[3] or "no tip"})`)
	end
	return table.concat(out, ", ")
end

-- An error without where it was raised.
local function message(err: any): string
	return (string.gsub(string.gsub(tostring(err), "\n.*", ""), "^.-:%d+: ", ""))
end

-- What the port still lacks, each in a file of the lane named: a content (or "*"), and the start of its problem. Any
-- other difference fails, and one that lands is compared from then on, so its line here can go whenever a lane sees it.
local WAITS: { { string } } = {
	-- world: Block.setStats' "none. unable to clog" line, for a block that holds items without a capacity.
	{ "block", "*", "Block: not yet ported (Core.bundle)" },
	-- distribution
	{ "block", "junction", "itemCapacity: Junction: not yet ported (UI)" },
	{ "block", "mass-driver", "reload: MassDriver: not yet ported (UI)" },
	-- defense: a shock mine's damage, and the unit type a build turret makes.
	{ "block", "shock-mine", "damage: ShockMine: not yet ported (UI)" },
	{ "unit", "turret-unit-build-tower", "missing" },
	-- payloads: the coolant booster of a repair turret and a reconstructor's upgrades.
	{ "block", "repair-turret", "RepairTurret: not yet ported (Core.bundle)" },
	{ "block", "*", "output: Reconstructor: not yet ported (UI)" },
	-- production: Pump.setStats rounds its product once where Java rounds each step.
	{ "block", "impulse-pump", "output shows" },
	-- units: a leg splash's text, UnitType.getRequirements, which finds no factory yet, and what UnitType reads of its
	-- sample's class (a Payloadc's capacity, a WaterMovec's immunity to wet).
	{ "unit", "*", "legSplashDamage: UnitType: not yet ported (UI)" },
	{ "unit", "*", "no buildCost" },
	{ "unit", "*", "no payloadCapacity" },
	{ "unit", "*", "no immunities" },
}

local function waits(kind: string, name: string, what: string): boolean
	for _, wait in WAITS do
		if wait[1] == kind and (wait[2] == "*" or wait[2] == name) and string.sub(what, 1, #wait[3]) == wait[3] then
			return true
		end
	end
	return false
end

return {
	["every stat, category and unit asks for Java's text"] = function()
		withBundle(function()
			for name, class in { Stat = Stat, StatCat = StatCat, StatUnit = StatUnit } :: { [string]: any } do
				assert.truthy(#java[name] > 5, name)
				for _, entry in java[name] do
					assert.equal(class[entry[1]]:localized(), entry[2], `{name}.{entry[1]}`)
				end
			end
		end)
	end,

	["statInfo gives a tooltip to a stat with an info text"] = function()
		withBundle(function(texts)
			assert.equal(#java.statInfo, Stat.all.size)
			for i, entry in java.statInfo do
				local stat: any = Stat.all:get(i - 1)
				assert.equal(stat.name, entry[1])
				if (i - 1) % 2 == 0 then
					texts:put(`stat.{string.lower(stat.name)}.info`, "text")
				end
				local tip: string? = nil
				Stats.new():statInfo({
					tooltip = function(_self: any, text: string)
						tip = text
					end,
				}, stat)
				assert.equal(tip, given(entry[2]), stat.name)
			end
			-- Neither does anything without a cell or a stat.
			Stats.new():statInfo(nil, Stat.health)
			Stats.new():statInfo({}, nil)
		end)
	end,

	["the values that are plain text show Java's"] = function()
		withBundle(function()
			for i, entry in java.values do
				local kind = entry[1]
				local value
				if kind == "string" then
					value = StatValues.string("@x@", { 3, 4 })
				elseif kind == "bool" then
					value = StatValues.bool(entry[2])
				else
					local unit = given(entry[3])
					value = (StatValues :: any)[kind](
						Num.intBitsToFloat(entry[2]),
						if unit then (StatUnit :: any)[unit] else nil,
						given(entry[4])
					)
				end
				assert.equal(shown(value), entry[#entry], `value {i}, {kind}`)
			end
		end)
	end,

	["every content's stats are Java's, and so is their text"] = function()
		local headless = Vars.headless
		Vars.headless = true
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local wrong: { string } = {}
		local compared = 0
		withBundle(function(texts)
			for _, format in java.formats do
				texts:put(format[1], format[2])
			end
			for _, entry in java.content do
				local kind, name = entry[1], entry[2]
				local function problem(what: string)
					if not waits(kind, name, what) then
						table.insert(wrong, `{kind} {name}: {what}`)
					end
				end
				local content: any = Vars.content:getByName((ContentType :: any)[kind], name)
				if content == nil then
					problem("missing")
					continue
				end
				content.stats = Stats.new()
				local whole, err = pcall(content.setStats, content)
				if not whole then
					problem(message(err))
				end
				if content.stats.timePeriod ~= Num.intBitsToFloat(entry[3]) then
					problem(`timePeriod {content.stats.timePeriod}`)
				end
				-- Java's stats in order. The port may lack one only where it waits for it, or past an error.
				local at = 1
				for _, cat in content.stats:toMap():entries() do
					for _, stat in cat.value:entries() do
						while entry[4][at] ~= nil and entry[4][at][2] ~= stat.key.name do
							if whole then
								problem(`no {entry[4][at][2]}`)
							end
							at += 1
						end
						local want = entry[4][at]
						at += 1
						if want == nil or want[1] ~= cat.key.name or (whole and stat.value.size ~= #want[3]) then
							problem(`{cat.key.name} {stat.key.name}, {stat.value.size} values`)
							continue
						end
						for j, text in want[3] do
							if text == NULL or j > stat.value.size then
								continue
							end
							local ok, got = pcall(shown, stat.value:get(j - 1))
							if not ok then
								problem(`{stat.key.name}: {message(got)}`)
							elseif not pcall(assert.equal, got, text) then
								problem(`{stat.key.name} shows {line(got)}, Java's {line(text)}`)
							end
							compared += 1
						end
					end
				end
				while whole and entry[4][at] ~= nil do
					problem(`no {entry[4][at][2]}`)
					at += 1
				end
			end
		end)
		Vars.headless = headless
		assert.none(wrong, "contents whose stats aren't Java's")
		assert.truthy(compared > 2400, `{compared} texts compared`)
	end,

	["the reactors' figures are Java's at other numbers"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		withBundle(function(texts)
			for _, format in java.formats do
				texts:put(format[1], format[2])
			end
			local function only(block: any, stat: any): any
				block.stats = Stats.new()
				block:setStats()
				for _, cat in block.stats:toMap():entries() do
					for _, entry in cat.value:entries() do
						if entry.key == stat then
							return entry.value:first()
						end
					end
				end
				return nil
			end
			for i, entry in java.reactors.nuclear do
				local block: any = Vars.content:block("thorium-reactor")
				block.itemDuration = Num.intBitsToFloat(entry[1])
				block.heating = Num.intBitsToFloat(entry[2])
				block.itemCapacity = entry[3]
				block.heatConsumeRate = Num.intBitsToFloat(entry[4])
				assert.equal(shown(only(block, Stat.meltdownTime)), entry[5], `meltdown {i}`)
			end
			for i, entry in java.reactors.impact do
				local block: any = Vars.content:block("impact-reactor")
				if block.consPower == nil then
					block:init()
				end
				block.warmupSpeed = Num.intBitsToFloat(entry[1])
				block.consPower.usage = Num.intBitsToFloat(entry[2])
				block.powerProduction = Num.intBitsToFloat(entry[3])
				assert.equal(shown(only(block, Stat.warmupTime)), entry[4], `warmup {i}`)
			end
		end)
	end,

	["statusText is Java's for every status effect"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		withBundle(function(texts)
			texts:put("stat.chance", "<{0}>")
			for _, entry in java.statusText do
				local status = Vars.content:statusEffect(entry[1])
				local text = StatValues.statusText(status, Num.intBitsToFloat(entry[2]), Num.intBitsToFloat(entry[3]))
				assert.equal(text, entry[4], entry[1])
			end
			-- An emoji, which a headless Java has none of, comes before the name with a space.
			local marked = setmetatable({
				hasEmoji = function(): boolean
					return true
				end,
				emoji = function(): string
					return "E"
				end,
			}, { __index = Vars.content:statusEffect("wet") })
			assert.equal(
				StatValues.statusText(marked, 60, 1),
				"E [stat]wet[lightgray] ~ [stat]1[lightgray] ???unit.seconds???"
			)
		end)
	end,
}
