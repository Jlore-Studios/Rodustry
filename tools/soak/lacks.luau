--!strict
-- Rodustry: original file (GPL-3.0).
-- Each kind of block that consumes something, fed until it has come to rest, then without one of the things that it needs, saved, loaded, and given that
-- again, with enemies who come at last. It plays this once with buildings that rest and once with none that do, and prints which end up otherwise: a
-- building that didn't hear that it could go on stands still for good. Run it from the repository's root:
--
--   lune run tools/soak/lacks [1|2|3|off|full] [save|nosave] [dagger]
--
-- 1, 2 and 3 are which of its consumers goes without. With `off` it is switched off meanwhile, and with `full` it can't get rid of what it makes.
local process = require("@lune/process")
local Api = require("../../src/api")
local Idle: any = require("../../src/core/entities/Idle")
local LAccess: any = require("../../src/core/logic/LAccess")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")

-- Each stands by itself, so many beside each other.
local CELL, WIDE = 12, 22
-- What differs by how it is worked out, and means nothing: when a drill's ore and a bridge's links were last looked up.
local PRIVATE = { countedIn = true, linksAt = true }

local what, saved, enemy = process.args[1] or "1", process.args[2] ~= "nosave", process.args[3] or "dagger"
local which = tonumber(what)

local function namesOf(): { string }
	local world = Api.createWorld({ mode = "sandbox", seed = 1, map = { width = 20, height = 20 } :: any })
	local names = {}
	for _, block in Vars.content:blocks() do
		if
			block:isPlaceable()
			and block:hasBuilding()
			and #block.consumers >= (which or 1)
			and string.find(block.name, "^core") == nil
		then
			table.insert(names, block.name)
		end
	end
	world:close()
	return names
end

-- Whether a consumer goes by an item or a liquid.
local function takes(cons: any, content: any): boolean
	for _, list in { cons.items or {}, cons.liquids or {} } :: { any } do
		if type(list) == "table" then
			for _, stack in list do
				if type(stack) == "table" and (stack.item == content or stack.liquid == content) then
					return true
				end
			end
		end
	end
	return cons.liquid == content or (cons.filter ~= nil and cons.filter(content))
end

local function play(names: { string }, resting: boolean): { [string]: { string } }
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 5, y = 5, team = "sharded" } }
	local function spot(i: number): (number, number)
		return 24 + (i - 1) % WIDE * CELL, 10 + (i - 1) // WIDE * CELL
	end
	for i, name in names do
		local x, y = spot(i)
		table.insert(blocks, { block = name, x = x, y = y, team = "sharded" })
	end
	local world = Api.createWorld({
		map = { width = 24 + WIDE * CELL, height = 10 + (#names // WIDE + 1) * CELL, blocks = blocks } :: any,
		mode = "survival",
		seed = 1,
		rules = { waves = false, waveTimer = false } :: any,
	})
	local function each(act: (build: any, i: number) -> ())
		for i, name in names do
			local build = Vars.world:build(spot(i))
			if build ~= nil and build.block.name == name then
				act(build, i)
			end
		end
	end
	-- A source of power beside each that needs some.
	local function source(build: any): any
		return Vars.world:tile(build.tile.x + build.block.size // 2 + 1, build.tile.y)
	end
	each(function(build)
		if build.block.consPower ~= nil then
			source(build):setNet(Vars.content:block("power-source"), build.team, 0)
		end
	end)

	local function without(build: any, content: any, lacking: boolean): boolean
		return lacking and which ~= nil and takes(build.block.consumers[which], content)
	end
	local function give(lacking: boolean)
		each(function(build)
			local block = build.block
			for _, item in Vars.content:items() do
				if without(build, item, lacking) then
					continue
				elseif build.totalAmmo ~= nil then
					if build:acceptItem(build, item) then
						build:handleItem(build, item)
					end
				elseif build.items ~= nil and block:consumesItem(item) then
					local most = build:getMaximumAccepted(item)
					if build.items:get(item) < most then
						build.items:set(item, most)
					end
				end
			end
			for _, liquid in Vars.content:liquids() do
				if build.liquids == nil or not block:consumesLiquid(liquid) or without(build, liquid, lacking) then
					continue
				elseif liquid.name ~= "water" and block:consumesLiquid(Vars.content:liquid("water")) then
					-- One kind of coolant is enough. What it needs besides water isn't one.
					local cools = false
					for _, cons in block.consumers do
						cools = cools or (cons.filter ~= nil and cons.filter(liquid))
					end
					if cools then
						continue
					end
				end
				if build.liquids:get(liquid) < block.liquidCapacity * 0.9 then
					build.liquids:set(liquid, block.liquidCapacity)
				end
			end
		end)
	end
	local function take(lacking: boolean)
		each(function(build)
			local block = build.block
			local cons = if which ~= nil then block.consumers[which] else nil
			if what == "off" then
				build:control(LAccess.enabled, if lacking then 0 else 1, 0, 0, 0)
			elseif what == "full" then
				for _, stack in block.outputItems or {} do
					build.items:set(stack.item, if lacking then block.itemCapacity else 0)
				end
				for _, stack in block.outputLiquids or {} do
					build.liquids:set(stack.liquid, if lacking then block.liquidCapacity else 0)
				end
			elseif cons == block.consPower then
				source(build).build:control(LAccess.enabled, if lacking then 0 else 1, 0, 0, 0)
			elseif lacking then
				for _, item in Vars.content:items() do
					if build.items ~= nil and takes(cons, item) then
						build.items:set(item, 0)
					end
				end
				for _, liquid in Vars.content:liquids() do
					if build.liquids ~= nil and takes(cons, liquid) then
						build.liquids:set(liquid, 0)
					end
				end
			end
		end)
	end

	local looks: { [string]: { string } } = {}
	local function look(when: string)
		each(function(build, i)
			Idle.settled(build)
			local fields = {}
			for key, value in pairs(build :: any) do
				if (type(value) == "number" or type(value) == "boolean") and not PRIVATE[key] then
					table.insert(fields, `{key} {value}`)
				end
			end
			table.sort(fields)
			if build.items ~= nil then
				table.insert(fields, `items {build.items:total()}`)
			end
			if build.liquids ~= nil then
				for _, liquid in Vars.content:liquids() do
					table.insert(fields, `{liquid.name} {build.liquids:get(liquid)}`)
				end
			end
			looks[`{when}: {names[i]}`] = fields
		end)
	end

	for _ = 1, 20 do
		give(false)
		world:step(20)
	end
	look("1, fed")
	local function starve()
		for _ = 1, 8 do
			take(true)
			give(true)
			world:step(20)
		end
	end
	starve()
	look("2, without")
	if saved then
		local save = world:save()
		world:close()
		world = Api.loadWorld(save)
		starve()
	end
	world:step(200)
	look("3, still without")
	take(false)
	give(false)
	world:step(100)
	look("4, with it again")
	for i = 1, #names, 3 do
		local x, y = spot(i)
		local unit = Vars.content:unit(enemy):spawn(Team.crux, x * 8 + 50, y * 8 + 50)
		unit.health = 1e7
		unit:apply(StatusEffects.unmoving, 1e9)
		unit:apply(StatusEffects.disarmed, 1e9)
	end
	for i = 5, 8 do
		world:step(60)
		look(`{i}, with enemies`)
	end
	world:close()
	return looks
end

local names = namesOf()
local plain, rested = play(names, false), play(names, true)
local keys = {}
for key in plain do
	table.insert(keys, key)
end
table.sort(keys)
local told: { [string]: boolean } = {}
for _, key in keys do
	local name = string.match(key, "(%S+)$") :: string
	if told[name] then
		continue
	end
	local out = {}
	for i, field in plain[key] do
		local other = (rested[key] or {})[i]
		if other ~= field then
			table.insert(out, `{field} ({other})`)
		end
	end
	if #out > 0 then
		told[name] = true
		print(`{key}: awake {table.concat(out, ", ")} (at rest)`)
	end
end
print(`{#names} kinds, {if next(told) == nil then "all the same" else "not all the same"}`)
if next(told) ~= nil then
	process.exit(1)
end
