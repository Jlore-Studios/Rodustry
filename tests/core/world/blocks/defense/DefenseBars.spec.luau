--!strict
-- Rodustry: original file (GPL-3.0).
-- What the turrets, the projectors and the target dummy show of themselves against
-- data/upstream/vectors/defense-bars.json (tools/extract/VectorsDefenseBars.java): their bars, and the dummy's settings.
-- Each case's whole tree and drawing after every step.
local fs = require("@lune/fs")
local entities = require("../../../../entities")
local json = require("../../../../../tools/json")
local screens = require("../../../../screens")
local Bar = require("../../../../../src/core/ui/Bar")
local Blocks = require("../../../../../src/core/content/Blocks")
local CheckBox = require("../../../../../src/core/arc/scene/ui/CheckBox")
local Color = require("../../../../../src/core/arc/graphics/Color")
local Core = require("../../../../../src/core/arc/Core")
local ForceProjector = require("../../../../../src/core/world/blocks/defense/ForceProjector")
local Fonts = require("../../../../../src/core/ui/Fonts")
local I18NBundle = require("../../../../../src/core/arc/util/I18NBundle")
local ItemTurret = require("../../../../../src/core/world/blocks/defense/turrets/ItemTurret")
local Num = require("../../../../../src/core/java/Num")
local Obj = require("../../../../../src/core/java/Obj")
local ObjectMap = require("../../../../../src/core/arc/struct/ObjectMap")
local OverdriveProjector = require("../../../../../src/core/world/blocks/defense/OverdriveProjector")
local PayloadAmmoTurret = require("../../../../../src/core/world/blocks/defense/turrets/PayloadAmmoTurret")
local Stat = require("../../../../../src/core/world/meta/Stat")
local StatCat = require("../../../../../src/core/world/meta/StatCat")
local Stats = require("../../../../../src/core/world/meta/Stats")
local Table = require("../../../../../src/core/arc/scene/ui/layout/Table")
local TargetDummy = require("../../../../../src/core/world/blocks/defense/TargetDummy")
local Team = require("../../../../../src/core/game/Team")
local TextField = require("../../../../../src/core/arc/scene/ui/TextField")
local Vars = require("../../../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/defense-bars.json"))
local f32 = Num.f32

local function hosted(run: () -> ())
	local core = Core :: any
	local bundle = core.bundle
	entities.content()
	local ok, e = pcall(screens.hosted, vectors, function()
		core.bundle = I18NBundle.createEmptyBundle()
		local map = ObjectMap.new()
		for key, text in vectors.texts do
			map:put(key, text)
		end
		core.bundle:setProperties(map)
		for _, font in { (Fonts :: any).def, (Fonts :: any).outline } do
			local data = font:getData()
			for _, ch in utf8.codes("0123456789.-e") do
				data:setGlyph(ch, data:getGlyph(string.byte(if ch % 2 == 0 then "b" else "a")))
			end
		end
		run()
	end)
	core.bundle = bundle
	if not ok then
		error(e, 0)
	end
end

local function made(block: any): any
	local build = block:newBuilding()
	build.block = block
	build.team = Team.sharded
	return build
end

local function bar(block: any, name: string, build: any): any
	block:setBars()
	local root = Table.new()
	root:add(block.barMap:get(name)(build)):size(200, 18)
	return root
end

-- The nth element of a class in the scene, from 0.
local function nth(class: any, n: number): any
	local found: { any } = {}
	Core.scene.root:forEach(function(e)
		if Obj.instanceOf(e, class) then
			table.insert(found, e)
		end
	end)
	return found[n + 1]
end

return {
	["the turrets' bars draw what Java's do"] = function()
		hosted(function()
			local items: any = ItemTurret.new("bars-items")
			items.activationTime = 400
			items.maxAmmo = 37
			items.heatRequirement = 7
			items.maxHeatEfficiency = f32(1.7)
			local build = made(items)
			local payloads: any = PayloadAmmoTurret.new("bars-payloads")
			payloads.maxAmmo = 23
			local other = made(payloads)
			payloads:setBars()
			payloads:removeBar("health")
			payloads:removeBar("items")
			payloads:addBar("other", function(_build)
				return Bar.new("abc", Color.sky, function()
					return 0.5
				end)
			end)
			screens.play(vectors.cases.turrets, function(root)
				for _, name in { "activationtimer", "heat", "ammo" } do
					root:add(bar(items, name, build)):pad(4):row()
				end
				root:tableCons(function(bars)
					bars:defaults():height(18)
					other:displayBars(bars)
					bars:add("ab")
				end):width(300)
			end, {
				activation = function(v)
					build.activationTimer = v
				end,
				heat = function(v)
					build.heatReq = v
				end,
				ammo = function(v)
					build.totalAmmo = v
				end,
				payload = function(v)
					other.totalAmmo = v
				end,
			})
		end)
	end,

	["the projectors' bars draw what Java's do"] = function()
		hosted(function()
			local force: any = ForceProjector.new("bars-force")
			force.shieldHealth = 610
			local shield = made(force)
			local over: any, plain: any = OverdriveProjector.new("bars-over"), OverdriveProjector.new("bars-plain")
			over.speedBoost = f32(1.7)
			plain.speedBoost = f32(2.3)
			plain.hasBoost = false
			local fast = { made(over), made(plain) }
			screens.play(vectors.cases.projectors, function(root)
				root:add(bar(force, "shield", shield)):pad(4):row()
				root:add(bar(over, "boost", fast[1])):pad(4):row()
				root:add(bar(plain, "boost", fast[2])):pad(4):row()
			end, {
				buildup = function(v)
					shield.buildup = v
				end,
				broken = function(v)
					shield.broken = v > 0
				end,
				phase = function(v)
					shield.phaseHeat, fast[1].phaseHeat, fast[2].phaseHeat = v, v, v
				end,
				efficiency = function(v)
					fast[1].efficiency, fast[2].efficiency = v, v
				end,
			})
		end)
	end,

	["what cools the force projector is listed as Java's is"] = function()
		hosted(function()
			local had = {}
			for _, liquid in Vars.content:liquids() do
				had[liquid] = { liquid.uiIcon, liquid.localizedName }
				liquid.uiIcon = (Core.atlas :: any):find("liquid-" .. liquid.name)
				liquid.localizedName = liquid.name
			end
			local force = (Blocks :: any).forceProjector
			local before = table.clone(force)
			force.stats = Stats.new()
			local ok, e = pcall(function()
				force:init()
				force:setStats()
				local boosters = force.stats:toMap():get(StatCat.optional):get(Stat.booster)
				screens.play(vectors.cases.coolants, function(root)
					boosters:peek()(root)
				end, {})
			end)
			for key in table.clone(force) do
				force[key] = before[key]
			end
			for liquid, was in had do
				liquid.uiIcon, liquid.localizedName = was[1], was[2]
			end
			if not ok then
				error(e, 0)
			end
		end)
	end,

	["the target dummy's bar and its settings are Java's"] = function()
		hosted(function()
			local told: { string } = {}
			local block: any = TargetDummy.new("bars-dummy")
			local build = made(block)
			function build.configure(_self: any, value: any)
				table.insert(told, `[{table.concat(value, ", ")}] `)
			end
			build.unitTeam = Team.crux
			build.unitArmor = f32(7.9)
			build.resetTime = 143
			build.dummySize = 13
			local typed =
				{ "", "0", "12", "99999", "100000", "1.5", "0.05", "0.1", "30", "30.01", "abc", "-3", "1e3", "." }
			local ops: { [string]: (number) -> () } = {
				hits = function(v)
					build.time = v
					build.total = f32(v * f32(17.3))
				end,
				reset = function(v)
					build.reset = v
				end,
				check = function(v)
					nth(CheckBox, v):fireClick()
				end,
			}
			for i = 0, 2 do
				ops[`type{i}`] = function(v)
					local field = nth(TextField, i)
					field:setProgrammaticChangeEvents(true)
					field:setText(typed[v + 1])
					table.insert(told, `{field:isValid()} `)
				end
			end
			screens.play(vectors.cases.dummy, function(root)
				root:add(bar(block, "dps", build)):pad(4):row()
				root:tableCons(function(t)
					build:buildConfiguration(t)
				end)
			end, ops, told)
		end)
	end,
}
