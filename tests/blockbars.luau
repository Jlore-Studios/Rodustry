--!strict
-- Rodustry: original file (GPL-3.0).
-- For tests/payloadreplay.luau: the operations of tools/extract/VectorsPayloads.java's blockBars, which show the bars of
-- a building's block and the cursor over it. prepare makes the texts they use.
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core")
local Fonts = require("../src/core/ui/Fonts")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local LaunchPad = require("../src/core/world/blocks/campaign/LaunchPad")
local Locale = require("../src/core/java/Locale")
local blockmenus = require("./blockmenus")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local Team = require("../src/core/game/Team")
local TextFormatter = require("../src/core/arc/util/TextFormatter")
local UI = require("../src/core/core/UI")
local Vars = require("../src/core/Vars")

local vars: any = Vars

local blockbars = {}

-- The unit types whose useUnitCap an operation changed, and what it was.
local counted: { [any]: boolean } = {}

-- The content is there, and a spec that calls it keeps Core, Fonts and UI.
function blockbars.prepare()
	blockmenus.prepare()
	local core: any = Core
	core.bundle = I18NBundle.createEmptyBundle()
	core.bundle.formatter = TextFormatter.new(Locale.ROOT, true)
	for key, text in
		{
			["bar.progress"] = "{0}% built",
			["bar.items"] = "{0} items",
			["bar.loadprogress"] = "loading {0}",
			["bar.unitcap"] = "{0} {1} of {2}",
			["bar.powerbuffer"] = "{0} of {1}",
			["bar.launchcooldown"] = "launch",
			["bar.cooldown"] = "cooldown",
		}
	do
		core.bundle:getProperties():put(key, text)
	end
	UI.thousands, UI.millions, UI.billions = "k", "m", "b"
	Fonts.stringIcons = {}
	for _, unit in Vars.content:units() do
		if unit.name ~= "nova" then
			Fonts.stringIcons[unit.name] = `<{unit.name}>`
		end
	end
end

-- Takes what the operations left away again.
function blockbars.clear()
	for unit, value in counted do
		unit.useUnitCap = value
	end
	table.clear(counted)
	blockmenus.clear()
end

-- Float.floatToIntBits, which gives every NaN the same bits.
local function bits(value: number): number
	return if value ~= value then 2143289344 else Num.floatToIntBits(value) % 4294967296
end

type Same = (what: string, ours: any, java: any) -> ()
type At = (x: number, y: number) -> any

blockbars.ops = {
	bars = function(op: any, same: Same, buildAt: At)
		local b = buildAt(op.x, op.y)
		local pad = Obj.instanceOf(b.block, LaunchPad)
		local shown: { any } = {}
		for _, key in b.block.barMap:orderedKeys() do
			if
				key == "health"
				or key == "power"
				or string.sub(key, 1, 6) == "liquid"
				or (key == "items" and not pad)
			then
				table.insert(shown, key)
				continue
			end
			local bar = b.block.barMap:get(key)(b)
			local first = bar.value
			bar:act(0)
			table.insert(
				shown,
				{
					key,
					bits(first),
					bar.nameText,
					bar.color:rgba() % 4294967296,
					bar.blinkColor:rgba() % 4294967296,
					bits(Num.f32(bar.fraction())),
				} :: { any }
			)
		end
		same(`{b.block.name}'s bars`, shown, op.out)
	end,
	need = function(op: any, same: Same, buildAt: At)
		local b = buildAt(op.x, op.y)
		local into: any = Table.new()
		b.block.consumers[1]:build(b, into)
		into:pack()
		same("what it needs", blockmenus.tree(into), op.out)
	end,
	put = function(op: any, _same: Same, buildAt: At)
		local b = buildAt(op.x, op.y)
		local name = if type(b[op.name]) == "number" then op.name else op.name .. "Field"
		assert(type(b[name]) == "number", name)
		b[name] = Num.intBitsToFloat(op.value)
	end,
	charge = function(op: any, _same: Same, buildAt: At)
		for _, battery in buildAt(op.x, op.y).power.graph.batteries do
			battery.power.status = Num.intBitsToFloat(op.status)
		end
	end,
	counted = function(op: any)
		local unit: any = Vars.content:getByName(ContentType.unit, op.type)
		if counted[unit] == nil then
			counted[unit] = unit.useUnitCap
		end
		unit.useUnitCap = op.value
	end,
	pointer = function(op: any, same: Same, buildAt: At)
		local player = vars.player
		vars.player = { team = Team.get(op.team) }
		local ok, cursor = pcall(function()
			return buildAt(op.x, op.y):getCursor().name
		end)
		vars.player = player
		if not ok then
			error(cursor, 0)
		end
		same("the cursor", cursor, op.out)
	end,
} :: { [string]: (any, Same, At) -> () }

return blockbars
