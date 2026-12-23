--!strict
-- Rodustry: original file (GPL-3.0).
-- What the payloads lane's second reading of the defense blocks found, against payloads-reading.json
-- (tools/extract/VectorsPayloadsReading.java, which says what its cases and steps are).
local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local screens = require("../../../../screens")
local Blocks: any = require("../../../../../src/core/content/Blocks")
local BuildTurret: any = require("../../../../../src/core/world/blocks/defense/BuildTurret")
local BulletType: any = require("../../../../../src/core/entities/bullet/BulletType")
local ConsumeItemFilter: any = require("../../../../../src/core/world/consumers/ConsumeItemFilter")
local ConsumePayloadFilter: any = require("../../../../../src/core/world/consumers/ConsumePayloadFilter")
local ContentLoader: any = require("../../../../../src/core/core/ContentLoader")
local Core: any = require("../../../../../src/core/arc/Core")
local GameState: any = require("../../../../../src/core/core/GameState")
local ItemModule: any = require("../../../../../src/core/world/modules/ItemModule")
local ItemTurret: any = require("../../../../../src/core/world/blocks/defense/turrets/ItemTurret")
local Items: any = require("../../../../../src/core/content/Items")
local PayloadAmmoTurret: any = require("../../../../../src/core/world/blocks/defense/turrets/PayloadAmmoTurret")
local Team: any = require("../../../../../src/core/game/Team")
local UnitTypes: any = require("../../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/payloads-reading.json"))

-- A block that the content other specs share never hears of.
local function made(class: any, name: string): any
	local content = Vars.content
	Vars.content = ContentLoader.new()
	local ok, block = pcall(class.new, name)
	Vars.content = content
	if not ok then
		error(block, 0)
	end
	return block
end

local function building(block: any): any
	local build = setmetatable({}, block.buildClass)
	block.buildClass.construct(build, block)
	build.block, build.team, build.items = block, Team.sharded, ItemModule.new()
	return build
end

local function filter(block: any, class: any): any
	for _, consumer in block.consumers do
		if class.instanceOf(consumer) then
			return consumer
		end
	end
	error(block.name)
end

local function duo(): (any, any)
	local turret = made(ItemTurret, "reading-duo")
	turret.ammoTypes = Blocks.duo.ammoTypes
	turret:init()
	return building(turret), filter(turret, ConsumeItemFilter)
end

local function loader(): (any, any)
	local turret = made(PayloadAmmoTurret, "reading-loader")
	turret:ammo({ Blocks.router, BulletType.new(), Blocks.duo, BulletType.new(), UnitTypes.dagger, BulletType.new() })
	turret:init()
	return building(turret), filter(turret, ConsumePayloadFilter)
end

local function hosted(run: () -> ())
	screens.hosted(java, function()
		Vars.state = GameState.new()
		local had: { [any]: { any } } = {}
		for _, list in { Vars.content:blocks(), Vars.content:units() } do
			for _, content in list do
				had[content] = { content.uiIcon, content.localizedName }
				content.uiIcon = Core.atlas:find("made-" .. content.name)
				content.localizedName = content.name
			end
		end
		local hidden = Items.graphite.hidden
		local ok, why = pcall(run)
		Items.graphite.hidden = hidden
		for content, was in had do
			content.uiIcon, content.localizedName = was[1], was[2]
		end
		if not ok then
			error(why, 0)
		end
	end, {})
end

-- VectorsPayloadsReading.shown.
local function shown(steps: any, consumer: any, build: any, feed: (number) -> (), spent: () -> ())
	local told = {}
	local function tell()
		table.insert(told, string.format("%.1f", consumer:efficiency(build)))
	end
	screens.play(steps, function(root)
		consumer:build(build, root)
		root:add("after")
	end, {
		ammo = function(v)
			feed(v)
			tell()
		end,
		held = function(v)
			build.items:set(Vars.content:item(v), 5)
			tell()
		end,
		spent = function()
			spent()
			tell()
		end,
	}, told)
end

return keep({ Core, Vars }, {
	["an item turret marks the item it fires next, and shows a hidden one"] = function()
		hosted(function()
			local build, consumer = duo()
			Items.graphite.hidden = true
			shown(java.cases.items, consumer, build, function(v)
				build:handleItem(nil, Vars.content:item(v))
			end, function()
				build.ammo:clear()
				build.totalAmmo = 0
			end)
		end)
	end,

	["a payload turret shows its blocks and its units, and marks what it fires next"] = function()
		hosted(function()
			local build, consumer = loader()
			shown(java.cases.payloads, consumer, build, function(v)
				build.payloads:add(if v < 1000 then Vars.content:block(v) else Vars.content:unit(v - 1000))
			end, function()
				build.payloads:clear()
			end)
		end)
	end,

	["neither consumer counts another turret's ammo"] = function()
		hosted(function()
			local fed, items = duo()
			local loaded, payloads = loader()
			fed:handleItem(nil, Items.copper)
			loaded.payloads:add(Blocks.router)
			assert.equal({ items:efficiency(loaded), payloads:efficiency(fed) }, java.others)
			-- one that keeps payloads too
			fed.payloads = loaded.payloads
			assert.equal(payloads:efficiency(fed), 0)
			assert.equal({ items:efficiency(fed), payloads:efficiency(loaded) }, { 1, 1 })
		end)
	end,

	["a build tower that a player controls may look for targets"] = function()
		hosted(function()
			local tower = made(BuildTurret, "reading-tower")
			tower.unitType = UnitTypes.block
			assert.equal(building(tower):shouldAutoTarget(), java.autoTarget)
		end)
	end,
})
